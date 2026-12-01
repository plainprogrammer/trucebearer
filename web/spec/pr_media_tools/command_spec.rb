require "fileutils"
require "stringio"
require "tmpdir"
require_relative "../../bin/pr_media_tools/command"

RSpec.describe PrMediaTools::Command do
  around do |example|
    Dir.mktmpdir("pr-media-command") do |dir|
      @root = dir
      example.run
    end
  end

  let(:out) { StringIO.new }
  let(:media) { File.join(@root, "tmp", "pr-media") }
  let(:ran) { [] }
  let(:publisher) { instance_double(PrMediaTools::Publisher, files: [ "a.png", "b.gif" ], publish: nil) }
  let(:runner) { ->(root, only) { ran << [ root, File.directory?(media) ? Dir.children(media).size : 0, only ] } }
  let(:command) { described_class.new(root: @root, out: out, runner: runner, publisher: publisher) }

  def stale(name)
    FileUtils.mkdir_p(media)
    File.write(File.join(media, name), "old")
  end

  it "clears the media of earlier runs, then runs the media specs with capture on" do
    stale("old.png")
    FileUtils.mkdir_p(File.join(media, ".frames", "x"))

    command.run

    expect(ran).to eq([ [ @root, 0, [] ] ]) # the runner saw an empty folder
    expect(File.exist?(File.join(media, "old.png"))).to be false
    expect(File.exist?(File.join(media, ".frames"))).to be false
  end

  it "runs only the spec files it is given, so one pull request does not re-capture every media spec" do
    command.run(number: "162", only: [ "spec/system/sign_in_media_spec.rb" ])

    expect(ran.map(&:last)).to eq([ [ "spec/system/sign_in_media_spec.rb" ] ])
  end

  it "says in a dry run which spec files it would run" do
    command.run(dry_run: true, only: [ "spec/system/a_spec.rb" ])

    expect(out.string).to include("MEDIA=1 bundle exec rspec --tag media spec/system/a_spec.rb")
  end

  it "does not delete files that are not media" do
    stale("notes.txt")

    command.run

    expect(File.exist?(File.join(media, "notes.txt"))).to be true
  end

  it "with no number lists what was captured and how to publish it" do
    command.run

    expect(out.string).to include("a.png", "b.gif", "bin/pr-media --no-run <pull request number>")
    expect(publisher).not_to have_received(:publish)
  end

  it "with a number publishes after the specs have run" do
    command.run(number: "162")

    expect(ran.size).to eq(1)
    expect(publisher).to have_received(:publish).with("162", dry_run: false)
  end

  it "with --no-run publishes what is already in the folder and runs nothing" do
    stale("keep.png")

    command.run(number: "162", capture: false)

    expect(ran).to be_empty
    expect(File.exist?(File.join(media, "keep.png"))).to be true
    expect(publisher).to have_received(:publish).with("162", dry_run: false)
  end

  it "with --dry-run runs nothing, clears nothing and says what it would do" do
    stale("keep.png")

    command.run(number: "162", dry_run: true)

    expect(ran).to be_empty
    expect(File.exist?(File.join(media, "keep.png"))).to be true
    expect(out.string).to include("Dry run", "MEDIA=1 bundle exec rspec --tag media")
    expect(publisher).to have_received(:publish).with("162", dry_run: true)
  end

  it "stops before publishing when the specs fail" do
    failing = command_with(runner: ->(_root, _only) { raise PrMediaTools::Error, "The media specs failed." })

    expect { failing.run(number: "162") }.to raise_error(PrMediaTools::Error, /specs failed/)
    expect(publisher).not_to have_received(:publish)
  end

  def command_with(runner:) = described_class.new(root: @root, out: out, runner: runner, publisher: publisher)
end
