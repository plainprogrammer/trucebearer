# Turns a captured scene (guide/raw/<scene>/timeline.json and its stills) into a phone-framed MP4 with tap rings, captions and crossfades.
# Usage: ruby compose.rb <raw scene dir> <out dir>      (needs ImageMagick 7 `magick` and ffmpeg)
require "json"
require "fileutils"
require "open3"

RAW, OUT = ARGV.map { |a| File.expand_path(a) }
abort "usage: compose.rb RAW_SCENE_DIR OUT_DIR" unless RAW && OUT
timeline = JSON.parse(File.read(File.join(RAW, "timeline.json")))
scene = timeline["scene"]
work = File.join(OUT, ".work", scene)
FileUtils.rm_rf(work)
FileUtils.mkdir_p(work)

FONT = "/System/Library/Fonts/SFNS.ttf"
CANVAS_W, CANVAS_H = 720, 1440
BG = "#dde8ee"       # --color-ice-pale
BEZEL = "#22262b"    # --color-text
INK = "#22262b"
TAP = "#a8480a"      # --color-focus
FPS = 30
FADE = 0.35
CAPTION_TOP = 1262

def run(*cmd)
  out, status = Open3.capture2e(*cmd.map(&:to_s))
  raise "#{cmd.first} failed:\n#{out}" unless status.success?
end

# A phone of the given screen width, placed with its top-left at (x, y). Returns [x, y, scale] of the screen area.
def phone_layout(count)
  if count == 1
    sw = 540
    [ [ (CANVAS_W - sw) / 2, 56, sw ] ]
  else
    sw = 318
    gap = 28
    total = sw * 2 + gap
    x0 = (CANVAS_W - total) / 2
    [ [ x0, 300, sw ], [ x0 + sw + gap, 300, sw ] ]
  end
end

# Base frame: background, phone(s) with the still(s), and the caption.
def base_frame(step, out, work, index)
  layout = phone_layout(step["frames"].size)
  args = [ "magick", "-size", "#{CANVAS_W}x#{CANVAS_H}", "xc:#{BG}" ]
  layout.zip(step["frames"]).each_with_index do |((x, y, sw), frame), i|
    scale = sw / 780.0
    sh = (1688 * scale).round
    radius = (sw * 0.085).round
    bezel = (sw * 0.03).round
    screen = File.join(work, "s#{index}-#{i}.png")
    # Screen with rounded corners.
    run("magick", File.join(RAW, frame), "-resize", "#{sw}x#{sh}!",
        "(", "-size", "#{sw}x#{sh}", "xc:none", "-fill", "white", "-draw", "roundrectangle 0,0,#{sw - 1},#{sh - 1},#{radius},#{radius}", ")",
        "-compose", "DstIn", "-composite", screen)
    args += [ "-fill", BEZEL, "-draw", "roundrectangle #{x - bezel},#{y - bezel},#{x + sw + bezel},#{y + sh + bezel},#{radius + bezel},#{radius + bezel}" ]
    args += [ screen, "-geometry", "+#{x}+#{y}", "-composite" ]
  end
  caption = File.join(work, "c#{index}.png")
  run("magick", "-background", "none", "-fill", INK, "-font", FONT, "-pointsize", "36", "-size", "640x150", "-gravity", "center",
      "caption:#{step['caption']}", caption)
  args += [ caption, "-geometry", "+40+#{CAPTION_TOP}", "-composite", out ]
  run(*args)
  layout
end

def tap_center(step, layout)
  rect = step["tap"]
  x, y, sw = layout.first
  s = sw / 780.0
  [ x + (rect["x"] + rect["w"] / 2.0) * s, y + (rect["y"] + rect["h"] / 2.0) * s ]
end

segments = []
timeline["steps"].each_with_index do |step, i|
  base = File.join(work, "b#{i}.png")
  layout = base_frame(step, base, work, i)
  list = [ [ base, step["hold"] ] ]
  if step["tap"]
    cx, cy = tap_center(step, layout)
    frames = 16
    frames.times do |f|
      t = f / (frames - 1.0)
      ring = 16 + 34 * t
      ring_alpha = (0.9 * (1 - t)).round(2)
      dot = File.join(work, "t#{i}-#{f}.png")
      run("magick", base,
          "-fill", "rgba(168,72,10,0.45)", "-stroke", "none", "-draw", "circle #{cx},#{cy} #{cx + 15},#{cy}",
          "-fill", "none", "-stroke", "rgba(168,72,10,#{ring_alpha})", "-strokewidth", "5", "-draw", "circle #{cx},#{cy} #{cx + ring},#{cy}",
          dot)
      list << [ dot, f == frames - 1 ? 0.3 : 1.0 / FPS ]
    end
  end
  concat = File.join(work, "l#{i}.txt")
  File.write(concat, list.map { |f, d| "file '#{f}'\nduration #{d}\n" }.join + "file '#{list.last[0]}'\n")
  seg = File.join(work, "seg#{i}.mp4")
  run("ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", concat, "-vf", "fps=#{FPS},format=yuv420p",
      "-c:v", "libx264", "-crf", "18", "-preset", "veryfast", seg)
  segments << [ seg, list.sum { |_, d| d } ]
end

FileUtils.mkdir_p(OUT)
out = File.join(OUT, "#{scene}.mp4")
poster = File.join(OUT, "#{scene}.jpg")
if segments.size == 1
  run("ffmpeg", "-y", "-loglevel", "error", "-i", segments[0][0], "-c:v", "libx264", "-crf", "22", "-preset", "slow", "-g", "30", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out)
else
  inputs = segments.flat_map { |s, _| [ "-i", s ] }
  filters = []
  offset = 0.0
  label = "[0:v]"
  segments.each_with_index do |(_, dur), i|
    next if i.zero?
    offset += segments[i - 1][1] - FADE
    nxt = "[x#{i}]"
    filters << "#{label}[#{i}:v]xfade=transition=fade:duration=#{FADE}:offset=#{offset.round(3)}#{nxt}"
    label = nxt
  end
  run("ffmpeg", "-y", "-loglevel", "error", *inputs, "-filter_complex", filters.join(";"), "-map", label,
      "-c:v", "libx264", "-crf", "22", "-preset", "slow", "-g", "30", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out)
end
run("magick", File.join(work, "b#{timeline['steps'].size - 1}.png"), "-resize", "360x", "-quality", "82", poster)
puts "#{out} (#{(File.size(out) / 1024.0).round} KB)"
