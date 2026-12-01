require "fileutils"
require "tmpdir"
require_relative "../support/media"

# Issue #162. Media capture is off unless MEDIA=1, so the media-tagged system specs do not run in CI. This spec is not tagged, so
# the helper itself is still guarded there: it never touches a browser or ffmpeg (both are stubbed) and never reads or sets ENV.
RSpec.describe Media do
  around do |example|
    Dir.mktmpdir("media-spec") do |dir|
      @root = dir
      example.run
    end
  end

  let(:shots) { [] }
  let(:shooter) { ->(path) { shots << path and File.binwrite(path, "png") } }
  let(:commands) { [] }
  let(:warnings) { [] }
  let(:ffmpeg) { Media::Ffmpeg.new(executable: "/usr/bin/ffmpeg", runner: ->(argv) { commands << argv }) }
  let(:no_ffmpeg) { Media::Ffmpeg.new(executable: nil, runner: ->(argv) { commands << argv }) }
  let(:out_dir) { File.join(@root, "tmp", "pr-media") }

  def capture(enabled: true, ffmpeg: self.ffmpeg)
    Media::Capture.new(root: @root, enabled: enabled, shooter: shooter, ffmpeg: ffmpeg, warn: ->(text) { warnings << text })
  end

  describe ".enabled?" do
    it "is on only for MEDIA=1" do
      expect(Media.enabled?({ "MEDIA" => "1" })).to be true
      expect(Media.enabled?({ "MEDIA" => "0" })).to be false
      expect(Media.enabled?({ "MEDIA" => "" })).to be false
      expect(Media.enabled?({})).to be false
    end
  end

  describe ".chrome_arguments" do
    it "hides the scrollbar only while capturing, so screenshots show none and a normal run is unchanged" do
      expect(Media.chrome_arguments({ "MEDIA" => "1" })).to eq([ "--hide-scrollbars" ])
      expect(Media.chrome_arguments({ "MEDIA" => "0" })).to eq([])
      expect(Media.chrome_arguments({})).to eq([])
    end
  end

  context "when capture is off" do
    it "does nothing: no browser call, no folder, no ffmpeg" do
      media = capture(enabled: false)

      expect(media.screenshot("home")).to be_nil
      expect(media.frame("steps")).to be_nil
      expect(media.finish("steps")).to be_nil

      expect(shots).to be_empty
      expect(commands).to be_empty
      expect(File.exist?(out_dir)).to be false
    end

    it "does not even check a name, so a media call never fails a normal run" do
      expect { capture(enabled: false).screenshot("../Bad Name") }.not_to raise_error
    end
  end

  context "when capture is on" do
    it "saves a screenshot as <name>.png under tmp/pr-media, creating the folder" do
      path = capture.screenshot("create-game")

      expect(path).to eq(File.join(out_dir, "create-game.png"))
      expect(File.read(path)).to eq("png")
      expect(shots).to eq([ path ])
    end

    it "refuses a name that could leave the folder or confuse a URL" do
      [ "../x", "a/b", "Has Space", ".hidden", "", "UPPER" ].each do |bad|
        expect { capture.screenshot(bad) }.to raise_error(ArgumentError, /name/)
      end
    end

    it "numbers frames in order, then builds <name>.gif and <name>.mp4 and removes the frames" do
      media = capture
      3.times { media.frame("join") }
      frames = File.join(out_dir, ".frames", "join")
      expect(Dir.children(frames).sort).to eq(%w[ 0001.png 0002.png 0003.png ])

      media.finish("join")

      gif, mp4 = commands
      expect(gif).to include("/usr/bin/ffmpeg", File.join(out_dir, "join.gif"))
      expect(gif).to include(File.join(frames, "%04d.png"))
      expect(gif.join(" ")).to match(/palettegen.*paletteuse/)
      expect(gif.join(" ")).to include("scale=")
      expect(mp4).to include(File.join(out_dir, "join.mp4"), "libx264", "yuv420p")
      expect(mp4.join(" ")).to match(%r{trunc\(iw/2\)\*2})
      expect(File.exist?(frames)).to be false
      expect(warnings).to be_empty
    end

    it "keeps frame sequences of different names apart" do
      media = capture
      media.frame("one")
      media.frame("two")
      media.frame("two")

      expect(Dir.children(File.join(out_dir, ".frames", "one")).size).to eq(1)
      expect(Dir.children(File.join(out_dir, ".frames", "two")).size).to eq(2)
    end

    it "keeps screenshots and skips the GIF and MP4 with a warning when ffmpeg is missing" do
      media = capture(ffmpeg: no_ffmpeg)
      media.screenshot("kept")
      media.frame("steps")
      media.finish("steps")

      expect(commands).to be_empty
      expect(File.exist?(File.join(out_dir, "kept.png"))).to be true
      expect(File.exist?(File.join(out_dir, ".frames"))).to be false
      expect(warnings.join).to match(/ffmpeg.*not found.*GIF and MP4.*skipped/i)
    end

    it "refuses to finish a sequence that has no frames" do
      expect { capture.finish("empty") }.to raise_error(ArgumentError, /no frames/)
    end

    it "raises a clear error when ffmpeg fails" do
      failing = Media::Ffmpeg.new(executable: "/usr/bin/ffmpeg", runner: ->(_argv) { raise Media::Error, "ffmpeg failed: boom" })
      media = capture(ffmpeg: failing)
      media.frame("steps")

      expect { media.finish("steps") }.to raise_error(Media::Error, /boom/)
    end
  end

  describe Media::Ffmpeg do
    it "finds the executable on a PATH, and reports none when it is absent" do
      bin = File.join(@root, "bin")
      FileUtils.mkdir_p(bin)
      File.write(File.join(bin, "ffmpeg"), "#!/bin/sh\n")
      File.chmod(0o755, File.join(bin, "ffmpeg"))

      expect(Media::Ffmpeg.find("ffmpeg", path: bin)).to eq(File.join(bin, "ffmpeg"))
      expect(Media::Ffmpeg.find("ffmpeg", path: File.join(@root, "empty"))).to be_nil
      expect(Media::Ffmpeg.new(executable: nil).available?).to be false
    end
  end
end
