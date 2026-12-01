# Pull request media (Issue #162): phone-width screenshots and short GIF/MP4 clips of an interaction, captured from system specs.
#
# Capture is off unless MEDIA=1. When it is off every call below does nothing, and examples tagged `media: true` are not run at all,
# so a normal run and CI never start a browser for media or call ffmpeg. bin/pr-media switches it on and publishes the files.
#
# In a system spec, inside `with_viewport(360)`:
#
#   media.screenshot("home")      # tmp/pr-media/home.png
#   media.frame("sign-in")        # one frame, taken at an explicit step
#   ...                           # more steps, more frames
#   media.finish("sign-in")       # tmp/pr-media/sign-in.gif and sign-in.mp4
#
# ffmpeg is a developer-machine tool, not a gem or an image dependency. Without it the screenshots still work and the GIF and MP4
# step is skipped with a warning. Keep a clip to a handful of frames: a GIF should stay a few seconds long and under about 2 MB.
require "fileutils"
require "open3"

module Media
  class Error < StandardError; end

  OUTPUT = File.join("tmp", "pr-media")
  FRAMES = ".frames" # inside OUTPUT; a dot folder, so publishing never sends frames
  NAME = /\A[a-z0-9][a-z0-9_-]*\z/
  GIF_WIDTH = 360
  FRAMES_PER_SECOND = 2

  def self.enabled?(env = ENV) = env["MEDIA"] == "1"

  # Chrome flags for a capture run: no scrollbar in the pictures. Empty when capture is off, so nothing changes for a normal run.
  def self.chrome_arguments(env = ENV) = enabled?(env) ? [ "--hide-scrollbars" ] : []

  # Assembles frames into a GIF and an MP4 with ffmpeg alone. The runner takes an argument array and raises Media::Error on failure;
  # specs pass their own so no process is started.
  class Ffmpeg
    def self.find(name, path: ENV.fetch("PATH", ""))
      path.split(File::PATH_SEPARATOR).map { |dir| File.join(dir, name) }.find { |file| File.file?(file) && File.executable?(file) }
    end

    def initialize(executable: self.class.find("ffmpeg"), runner: method(:run))
      @executable = executable
      @runner = runner
    end

    def available? = !@executable.nil?

    # frames: a printf pattern such as ".../%04d.png". One shared palette per GIF keeps the colors steady and the file small.
    def gif(frames, out)
      filter = "scale='min(#{GIF_WIDTH},iw)':-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=5"
      @runner.call([ @executable, "-y", "-loglevel", "error", "-framerate", FRAMES_PER_SECOND.to_s, "-i", frames, "-filter_complex", filter, "-loop", "0", out ])
    end

    # yuv420p with even dimensions is what browsers and phones play.
    def mp4(frames, out)
      @runner.call([ @executable, "-y", "-loglevel", "error", "-framerate", FRAMES_PER_SECOND.to_s, "-i", frames,
                     "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2", "-r", "30", "-c:v", "libx264", "-pix_fmt", "yuv420p",
                     "-movflags", "+faststart", out ])
    end

    private

    def run(argv)
      output, status = Open3.capture2e(*argv)
      raise Error, "ffmpeg failed: #{output.strip}" unless status.success?
    end
  end

  # One per example. `shooter` takes a path and saves a screenshot there (the page is looked up when it is called, so a spec that
  # switches sessions shoots the current one).
  class Capture
    def initialize(root:, enabled:, shooter:, ffmpeg: Ffmpeg.new, warn: Kernel.method(:warn))
      @out = File.join(root, OUTPUT)
      @enabled = enabled
      @shooter = shooter
      @ffmpeg = ffmpeg
      @warn = warn
      @counts = Hash.new(0)
    end

    def screenshot(name)
      return unless @enabled

      FileUtils.mkdir_p(@out)
      File.join(@out, "#{check(name)}.png").tap { |path| @shooter.call(path) }
    end

    def frame(name)
      return unless @enabled

      dir = frames_dir(check(name))
      FileUtils.mkdir_p(dir)
      File.join(dir, format("%04d.png", @counts[name] += 1)).tap { |path| @shooter.call(path) }
    end

    # Builds <name>.gif and <name>.mp4 from the frames taken so far, then removes the frames.
    def finish(name)
      return unless @enabled

      dir = frames_dir(check(name))
      raise ArgumentError, "no frames were taken for #{name.inspect}; call media.frame first" unless @counts[name].positive?

      if @ffmpeg.available?
        pattern = File.join(dir, "%04d.png")
        @ffmpeg.gif(pattern, File.join(@out, "#{name}.gif"))
        @ffmpeg.mp4(pattern, File.join(@out, "#{name}.mp4"))
      else
        @warn.call("Media: ffmpeg was not found on PATH, so the GIF and MP4 for #{name.inspect} were skipped (screenshots are unaffected). " \
                   "Install it (for example brew install ffmpeg) to build them.")
      end
      nil
    ensure
      if @enabled
        FileUtils.rm_rf(dir) if dir
        @counts.delete(name)
        FileUtils.rmdir(File.join(@out, FRAMES)) if File.directory?(File.join(@out, FRAMES)) && Dir.empty?(File.join(@out, FRAMES))
      end
    end

    private

    def frames_dir(name) = File.join(@out, FRAMES, name)

    def check(name)
      return name if name.is_a?(String) && NAME.match?(name)

      raise ArgumentError, "media name #{name.inspect} must be lowercase letters, digits, - or _ (it becomes a file name and a URL)"
    end
  end

  # Gives system specs `media`, a Capture that shoots whichever Capybara session is current.
  module ExampleHelper
    def media
      @media ||= Capture.new(root: Rails.root, enabled: Media.enabled?, shooter: ->(path) { page.save_screenshot(path) })
    end
  end
end

RSpec.configure do |config|
  config.include Media::ExampleHelper, type: :system
  # Only examples tagged media: true are held back, and only while capture is off.
  config.filter_run_excluding(media: true) unless Media.enabled?
end
