require "date"
require "fileutils"
require "open3"
require "stringio"
require "tmpdir"
require_relative "../../bin/release_tools/release"

# Every example works in a throwaway repository under a temp directory, with web/ as a subfolder as in the real repository.
# The Git wrapper gets a scrubbed environment through Open3, so nothing here reads the user's git configuration, reaches the
# real repository or changes this process's ENV (other threads of the suite read it).
module WebReleaseSpecFixtures
  GIT_ENV = {
    "GIT_DIR" => nil, "GIT_WORK_TREE" => nil, "GIT_INDEX_FILE" => nil,
    "GIT_CONFIG_GLOBAL" => File::NULL,
    "GIT_CONFIG_NOSYSTEM" => "1",
    "GIT_AUTHOR_NAME" => "Spec", "GIT_AUTHOR_EMAIL" => "spec@example.invalid",
    "GIT_COMMITTER_NAME" => "Spec", "GIT_COMMITTER_EMAIL" => "spec@example.invalid"
  }.freeze
  GIT_CONFIG = { "core.hooksPath" => File::NULL, "commit.gpgsign" => "false", "tag.gpgsign" => "false" }.freeze

  CHANGELOG = <<~MD
    # Changelog

    Intro.

    ## Unreleased

    ### Added

    - A new thing. (#1)

    ### Changed

    ### Fixed
  MD

  AFTER_FIRST_RELEASE = <<~MD
    # Changelog

    ## Unreleased

    ### Added

    - A newer thing. (#2)

    ### Changed

    ### Fixed

    ## 0.1.0 (2026-12-01)

    ### Added

    - The first thing.
  MD

  EMPTY_CHANGELOG = "# Changelog\n\n## Unreleased\n\n### Added\n\n### Changed\n\n### Fixed\n"
end

RSpec.describe ReleaseTools::Release do
  let(:tmp) { Dir.mktmpdir("web-release-spec") }
  let(:repo) { File.join(tmp, "repo") }
  let(:root) { File.join(repo, "web") }
  let(:out) { StringIO.new }
  let(:env) { WebReleaseSpecFixtures::GIT_ENV.merge("GIT_CEILING_DIRECTORIES" => tmp) }
  let(:git) { ReleaseTools::Git.new(root, env: env, config: WebReleaseSpecFixtures::GIT_CONFIG) }
  let(:changelog_text) { WebReleaseSpecFixtures::CHANGELOG }
  let(:release) { described_class.new(root: root, git: git, today: Date.new(2026, 12, 1), out: out) }

  def sh(*args)
    output, status = Open3.capture2e(env, "git", "-C", repo, *args)
    raise "git #{args.join(' ')} failed: #{output}" unless status.success?

    output
  end

  def write(relative, text)
    path = File.join(root, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
  end

  def commit_all(message = "Start")
    sh("add", ".")
    sh("-c", "commit.gpgsign=false", "-c", "core.hooksPath=#{File::NULL}", "commit", "-q", "-m", message)
  end

  before do
    FileUtils.mkdir_p(repo)
    sh("init", "-q", "-b", "main")
    write("CHANGELOG.md", changelog_text)
    write("config/deploy.yml", "servers: placeholder\n")
    commit_all
  end

  after { FileUtils.remove_entry(tmp) }

  def head_message = sh("log", "-1", "--format=%s").strip
  def status = sh("status", "--porcelain")
  def changelog = File.read(File.join(root, "CHANGELOG.md"))

  describe "the first release, when no version heading exists" do
    it "refuses minor, major and patch" do
      expect { release.run("minor") }.to raise_error(ReleaseTools::Error, /first release/i)
      expect(status).to be_empty
    end

    it "takes an explicit version" do
      release.run("0.1.0")

      expect(head_message).to eq("Release web-v0.1.0")
      expect(sh("tag").split).to eq([ "web-v0.1.0" ])
    end

    it "refuses when a web tag exists already, because the CHANGELOG then lost a release or the tags are newer" do
      sh("tag", "web-v0.0.5")

      expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, /web-v0\.0\.5.*CHANGELOG/m)
    end
  end

  describe "refusals" do
    it "refuses a staged, uncommitted file and changes nothing" do
      write("README.md", "hello")
      sh("add", "web/README.md")

      expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, /not clean|uncommitted/i)
      expect(changelog).to eq(WebReleaseSpecFixtures::CHANGELOG)
      expect(sh("tag")).to be_empty
    end

    it "refuses an untracked file" do
      write("scratch.txt", "x")

      expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, /not clean|uncommitted/i)
    end

    # A self-hoster who writes their server address into config/deploy.yml has an uncommitted edit, and releases from a clean
    # checkout of main (README.md, "Releasing"). The script never makes an exception for one file.
    it "refuses an uncommitted edit of a tracked file, config/deploy.yml included" do
      write("config/deploy.yml", "servers: the real address\n")

      expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, /not clean/i)
      expect(sh("tag")).to be_empty
    end

    it "refuses a change outside the web folder, because the whole tree must be clean" do
      File.write(File.join(repo, "elsewhere.txt"), "x")

      expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, /whole repository/i)
    end

    context "with nothing under Unreleased" do
      let(:changelog_text) { WebReleaseSpecFixtures::EMPTY_CHANGELOG }

      it "refuses and changes nothing" do
        expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, /Unreleased.*empty/i)
        expect(status).to be_empty
      end
    end
  end

  describe "after a first release" do
    let(:changelog_text) { WebReleaseSpecFixtures::AFTER_FIRST_RELEASE }

    before { sh("tag", "-a", "web-v0.1.0", "-m", "Release web-v0.1.0") }

    it "bumps from the newest heading" do
      release.run("minor")

      expect(head_message).to eq("Release web-v0.2.0")
      expect(changelog).to include("## 0.2.0 (2026-12-01)\n\n### Added\n\n- A newer thing. (#2)\n\n## 0.1.0 (2026-12-01)")
    end

    it "accepts patch" do
      release.run("patch")

      expect(head_message).to eq("Release web-v0.1.1")
    end

    it "accepts an explicit version that is higher than the newest heading, skipping numbers" do
      release.run("0.3.0")

      expect(head_message).to eq("Release web-v0.3.0")
    end

    it "refuses a version that is not higher than the newest heading" do
      expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, /higher/)
    end

    it "stops and says to fetch the tags when the newest heading has no tag here" do
      sh("tag", "-d", "web-v0.1.0")

      expect { release.run("minor") }.to raise_error(ReleaseTools::Error, /web-v0\.1\.0.*git fetch --tags/m)
      expect(status).to be_empty
    end

    it "stops when a higher web tag exists than the newest heading, which a bump would silently skip over" do
      sh("tag", "web-v0.3.0")

      expect { release.run("minor") }.to raise_error(ReleaseTools::Error, /higher.*web-v0\.3\.0/m)
      expect(sh("tag").split).to contain_exactly("web-v0.1.0", "web-v0.3.0")
    end

    it "refuses when the tag for the new version already exists" do
      sh("tag", "web-v0.2.0")

      expect { release.run("minor") }.to raise_error(ReleaseTools::Error, /higher.*web-v0\.2\.0.*already exists/m)
      expect(status).to be_empty
    end

    it "does not count a tag of another shape or another side as a web release" do
      sh("tag", "adjudicator-v9.0.0")
      sh("tag", "web-v0.9.0-rc.1")

      release.run("minor")

      expect(head_message).to eq("Release web-v0.2.0")
    end
  end

  describe "a dry run" do
    it "prints the plan and touches nothing" do
      release.run("0.1.0", dry_run: true)

      expect(out.string).to include("none -> 0.1.0", "## 0.1.0 (2026-12-01)", "- A new thing. (#1)")
      expect(out.string).to include("Release web-v0.1.0", "git push --atomic origin main web-v0.1.0")
      expect(status).to be_empty
      expect(sh("tag")).to be_empty
      expect(head_message).to eq("Start")
      expect(changelog).to eq(WebReleaseSpecFixtures::CHANGELOG)
    end

    it "prints the new CHANGELOG section as it will be written, not indented" do
      release.run("0.1.0", dry_run: true)

      expect(out.string).to include("\n## 0.1.0 (2026-12-01)\n\n### Added\n\n- A new thing. (#1)\n")
    end

    it "says what the image job will publish for the tag, and that nothing is built or pushed here" do
      release.run("0.1.0", dry_run: true)

      expect(out.string).to include("ghcr.io/plainprogrammer/trucebearer:0.1.0")
      written = git.commands.select { |command| %w[ add commit push checkout ].include?(command[command.index("-C") + 2]) || command.include?("-a") }
      expect(written).to be_empty
    end

    it "still refuses what a real run would refuse" do
      write("scratch.txt", "x")

      expect { release.run("0.1.0", dry_run: true) }.to raise_error(ReleaseTools::Error)
    end
  end

  describe "a real run" do
    before { release.run("0.1.0") }

    it "commits only CHANGELOG.md, in one commit" do
      expect(head_message).to eq("Release web-v0.1.0")
      expect(sh("show", "--name-only", "--format=").split).to eq([ "web/CHANGELOG.md" ])
      expect(status).to be_empty
    end

    it "moves the Unreleased entries under the version and leaves a fresh Unreleased" do
      expect(changelog).to include("## Unreleased\n\n### Added\n\n### Changed\n\n### Fixed\n\n## 0.1.0 (2026-12-01)")
    end

    it "creates an annotated tag web-v0.1.0 on the release commit" do
      expect(sh("tag").split).to eq([ "web-v0.1.0" ])
      expect(sh("cat-file", "-t", "web-v0.1.0").strip).to eq("tag")
      expect(sh("rev-parse", "web-v0.1.0^{commit}")).to eq(sh("rev-parse", "HEAD"))
    end

    it "prints the push command, and the steps the maintainer still does, and never runs a push" do
      expect(out.string).to include("git push --atomic origin main web-v0.1.0")
      expect(out.string).to match(/never pushes/i)
      expect(git.commands.flatten).not_to include("push")
    end
  end

  it "warns, but goes on, when not on main" do
    sh("checkout", "-q", "-b", "feature")

    release.run("0.1.0")

    expect(out.string).to match(/warning.*feature/i)
    expect(head_message).to eq("Release web-v0.1.0")
    expect(out.string).to include("git push --atomic origin feature web-v0.1.0")
  end

  # A second worktree cannot check out main while the first one has it, so the maintainer releases from a detached HEAD at
  # origin/main. There is no branch name then, and git rejects "push origin HEAD <tag>" from a detached HEAD.
  describe "from a detached HEAD" do
    before { sh("checkout", "-q", "--detach") }

    it "prints a push command that sends HEAD to main, and does not warn about a branch called HEAD" do
      release.run("0.1.0")

      expect(out.string).to include("git push --atomic origin HEAD:main web-v0.1.0")
      expect(out.string).not_to match(/warning/i)
      expect(head_message).to eq("Release web-v0.1.0")
    end

    it "prints the same in a dry run" do
      release.run("0.1.0", dry_run: true)

      expect(out.string).to include("git push --atomic origin HEAD:main web-v0.1.0")
    end
  end

  # The real entry point, run as the maintainer runs it: the script finds web/ from its own location, in the temporary repository.
  describe "the bin/release command" do
    it "reads the CHANGELOG next to it, prints the plan for a dry run and changes nothing" do
      FileUtils.cp_r(File.expand_path("../../bin", __dir__), root)
      commit_all("Add bin")

      output, status = Open3.capture2e(env, "ruby", File.join(root, "bin/release"), "--dry-run", "0.1.0", chdir: tmp)

      expect(status).to be_success, output
      expect(output).to include("none -> 0.1.0", "- A new thing. (#1)", "git push --atomic origin main web-v0.1.0")
      expect(status()).to be_empty
      expect(sh("tag")).to be_empty
    end

    it "stops with a message and a failure status when it cannot release" do
      FileUtils.cp_r(File.expand_path("../../bin", __dir__), root)
      commit_all("Add bin")

      output, status = Open3.capture2e(env, "ruby", File.join(root, "bin/release"), "minor", chdir: tmp)

      expect(status).not_to be_success
      expect(output).to match(/bin\/release: .*first release/i)
    end
  end

  describe "when something fails after the file was written" do
    it "restores CHANGELOG.md if the commit fails" do
      allow(git).to receive(:commit).and_raise(ReleaseTools::Error, "commit boom")

      expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, "commit boom")
      expect(status).to be_empty
      expect(changelog).to eq(WebReleaseSpecFixtures::CHANGELOG)
      expect(head_message).to eq("Start")
    end

    it "says how to recover when the commit worked but tagging failed" do
      allow(git).to receive(:tag).and_raise(ReleaseTools::Error, "tag boom")

      expect { release.run("0.1.0") }.to raise_error(ReleaseTools::Error, /committed.*tag boom.*git tag -a web-v0\.1\.0/im)
      expect(head_message).to eq("Release web-v0.1.0")
    end
  end
end
