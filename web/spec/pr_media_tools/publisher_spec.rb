require "fileutils"
require "open3"
require "stringio"
require "tmpdir"
require_relative "../../bin/pr_media_tools/publisher"

# Every example works in throwaway repositories under a temp directory: a checkout with web/ as a subfolder, as in the real
# repository, and a bare repository standing in for the https remote. The git wrapper gets a scrubbed environment and its own
# identity, so nothing here reads the user's git configuration (CI has no identity) or reaches the real repository.
module PrMediaSpecGit
  ENV_VARS = {
    "GIT_DIR" => nil, "GIT_WORK_TREE" => nil, "GIT_INDEX_FILE" => nil,
    "GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_NOSYSTEM" => "1",
    "GIT_AUTHOR_NAME" => "Spec", "GIT_AUTHOR_EMAIL" => "spec@example.invalid",
    "GIT_COMMITTER_NAME" => "Spec", "GIT_COMMITTER_EMAIL" => "spec@example.invalid"
  }.freeze
  CONFIG = { "core.hooksPath" => File::NULL, "commit.gpgsign" => "false", "init.defaultBranch" => "main" }.freeze
  BASE = "https://example.test/org/repo/raw/pr-media".freeze
end

RSpec.describe PrMediaTools::Publisher do
  around do |example|
    Dir.mktmpdir("pr-media-spec") do |dir|
      @dir = dir
      example.run
    end
  end

  let(:checkout) { File.join(@dir, "checkout") }
  let(:web) { File.join(checkout, "web") }
  let(:remote) { File.join(@dir, "remote.git") }
  let(:media) { File.join(web, "tmp", "pr-media") }
  let(:out) { StringIO.new }
  let(:git) { PrMediaTools::Git.new(web, env: PrMediaSpecGit::ENV_VARS, config: PrMediaSpecGit::CONFIG) }

  before do
    FileUtils.mkdir_p(media)
    FileUtils.mkdir_p(File.join(checkout, "web"))
    File.write(File.join(checkout, ".gitignore"), "web/tmp/\n")
    File.write(File.join(web, "README.md"), "app\n")
    sh(checkout, "init", "-q")
    sh(checkout, "add", "-A")
    sh(checkout, "commit", "-q", "-m", "Start")
    sh(@dir, "init", "-q", "--bare", remote)
  end

  def sh(dir, *args)
    output, status = Open3.capture2e(PrMediaSpecGit::ENV_VARS, "git", *PrMediaSpecGit::CONFIG.flat_map { |k, v| [ "-c", "#{k}=#{v}" ] }, "-C", dir, *args)
    raise "git #{args.join(' ')} failed: #{output}" unless status.success?

    output
  end

  def capture_file(name, content = name)
    File.binwrite(File.join(media, name), content)
  end

  def publisher(remote: self.remote)
    described_class.new(root: web, git: git, remote: remote, base_url: PrMediaSpecGit::BASE, out: out)
  end

  # What the remote's pr-media branch holds: sorted paths.
  def published = sh(remote, "ls-tree", "-r", "--name-only", "pr-media").lines.map(&:chomp).sort

  def commit_count = sh(remote, "rev-list", "--count", "pr-media").to_i

  def checkout_state
    [ sh(checkout, "rev-parse", "HEAD"), sh(checkout, "status", "--porcelain"), sh(checkout, "branch", "--list"),
      sh(checkout, "worktree", "list").lines.size ]
  end

  it "creates an orphan pr-media branch on the first publish, holding only the finished files in <N>/" do
    capture_file("new-game.png")
    capture_file("clip.gif")
    capture_file("clip.mp4")
    FileUtils.mkdir_p(File.join(media, ".frames", "clip"))
    capture_file(".frames/clip/0001.png")
    before = checkout_state

    publisher.publish(162)

    expect(published).to eq(%w[ 162/clip.gif 162/clip.mp4 162/new-game.png ])
    expect(commit_count).to eq(1)
    expect(sh(remote, "log", "-1", "--format=%P", "pr-media").strip).to eq("") # no parent: shares no history with main
    expect(checkout_state).to eq(before) # HEAD, working tree, local branches and worktrees all untouched
  end

  it "prints the Markdown for the pull request description" do
    capture_file("new-game.png")

    publisher.publish(162)

    expect(out.string).to include("![new game](#{PrMediaSpecGit::BASE}/162/new-game.png)")
  end

  it "replaces that pull request's folder on a re-run and leaves other pull requests alone" do
    capture_file("old.png")
    publisher.publish(10)
    FileUtils.rm(File.join(media, "old.png"))
    capture_file("one.png")
    publisher.publish(11)
    capture_file("two.png", "second run")
    FileUtils.rm(File.join(media, "one.png"))
    publisher.publish(11)

    expect(published).to eq(%w[ 10/old.png 11/two.png ])
    expect(commit_count).to eq(3)
  end

  it "makes no commit when nothing changed" do
    capture_file("a.png")
    publisher.publish(5)
    publisher.publish(5)

    expect(commit_count).to eq(1)
    expect(out.string).to match(/already up to date/i)
  end

  it "leaves no worktree or local branch behind, even when the push fails" do
    capture_file("a.png")
    before = checkout_state
    allow_any_instance_of(PrMediaTools::Git).to receive(:push).and_raise(PrMediaTools::Error, "git push failed: refused")

    expect { publisher.publish(5) }.to raise_error(PrMediaTools::Error, /push/i)

    expect(checkout_state).to eq(before)
  end

  it "with --dry-run prints the plan and the Markdown and writes nothing" do
    capture_file("a.png")
    before = checkout_state

    publisher.publish(162, dry_run: true)

    expect(out.string).to include("Dry run", "162/a.png", "![a](#{PrMediaSpecGit::BASE}/162/a.png)")
    expect(sh(remote, "branch", "--list").strip).to eq("")
    expect(git.commands.flatten).not_to include("worktree", "push")
    expect(checkout_state).to eq(before)
  end

  it "with --dry-run works before anything is captured, and says so" do
    publisher.publish(162, dry_run: true)

    expect(out.string).to include("Dry run", "nothing captured yet")
    expect(out.string).not_to include("Markdown for the pull request description")
  end

  it "builds on the branch tip it fetched, named by commit, not by FETCH_HEAD" do
    capture_file("a.png")
    publisher.publish(1)
    capture_file("b.png")
    publisher.publish(2)

    expect(git.commands.flatten).to include("rev-parse")
    expect(git.commands.select { |c| c.include?("--detach") }.flatten).not_to include("FETCH_HEAD")
    expect(published).to eq(%w[ 1/a.png 2/a.png 2/b.png ])
  end

  it "says what to do when no media was captured" do
    expect { publisher.publish(162) }.to raise_error(PrMediaTools::Error, %r{No media.*bin/pr-media})
  end

  it "refuses a pull request number that is not a positive integer" do
    capture_file("a.png")

    [ 0, -3, "abc", "12x", nil ].each do |bad|
      expect { publisher.publish(bad) }.to raise_error(PrMediaTools::Error, /pull request number/i)
    end
  end

  it "fails clearly on a git too old for worktree --orphan, before changing anything" do
    capture_file("a.png")
    allow(git).to receive(:version).and_return([ 2, 41 ])

    expect { publisher.publish(5) }.to raise_error(PrMediaTools::Error, /git 2\.42 or newer/)
    expect(git.commands.flatten).not_to include("worktree")
  end
end
