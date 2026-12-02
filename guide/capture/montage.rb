# Builds the opening montage's timeline from stills the scenes already captured, with captions of its own.
# Usage: ruby montage.rb <raw dir>      (run after the scenes, before compose.rb)
require "json"
require "fileutils"

RAW = File.expand_path(ARGV.fetch(0))

# [scene, step index, caption, hold seconds]
PICKS = [
  [ "01-join", 2, "Join with a QR code", 1.0 ],
  [ "02-orders", 4, "Enter orders in secret", 1.0 ],
  [ "02-orders", 10, "Submit when you're ready", 0.8 ],
  [ "10-run-phase", 4, "The host reveals them all at once", 1.0 ],
  [ "04-results", 2, "Everyone sees what happened", 2.2 ]
].freeze

steps = PICKS.map do |scene, index, caption, hold|
  step = JSON.parse(File.read(File.join(RAW, scene, "timeline.json")))["steps"].fetch(index)
  { "frames" => step["frames"].map { |f| "../#{scene}/#{f}" }, "caption" => caption, "tap" => step["tap"], "hold" => hold }
end

dir = File.join(RAW, "00-montage")
FileUtils.mkdir_p(dir)
File.write(File.join(dir, "timeline.json"), JSON.pretty_generate({ "scene" => "00-montage", "steps" => steps }))
