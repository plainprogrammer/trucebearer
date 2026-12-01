require_relative "changelog"
require_relative "error"
require_relative "git"
require_relative "version"

module ReleaseTools
  # One release of the app: move the CHANGELOG's Unreleased entries under the new version, commit, and tag web-vX.Y.Z. It never
  # pushes, builds an image or deploys. The tag is the version; pushing it is what makes the Web image job publish the image.
  class Release
    TAG_PREFIX = "web-v"
    CHANGELOG_FILE = "CHANGELOG.md"
    IMAGE = "ghcr.io/plainprogrammer/trucebearer"

    # root: the web/ folder. today: the Date to put on the heading. out: where the plan and the next steps are printed.
    def initialize(root:, git:, today:, out:)
      @root = root
      @git = git
      @today = today
      @out = out
    end

    def run(arg, dry_run: false)
      text = File.read(path(CHANGELOG_FILE))
      current = Version.read(text)
      version = Version.resolve(arg, current)
      tag = "#{TAG_PREFIX}#{version}"
      message = "Release #{tag}"

      check_clean_tree!
      check_tags!(current)

      changelog = Changelog.release(text, version: version, date: @today)
      branch = @git.branch
      @out.puts "Warning: on branch #{branch}, not main. Release from main unless you mean otherwise.\n\n" unless %w[ main HEAD ].include?(branch)

      if dry_run
        print_plan(current, version, tag, message, changelog)
      else
        apply(changelog, message)
        tag!(tag, message)
      end
      print_next_steps(branch, version, tag)
    end

    private

    def path(relative) = File.join(@root, relative)

    def check_clean_tree!
      dirty = @git.status_lines
      return if dirty.empty?

      raise Error, "The working tree is not clean. Commit or discard these first " \
                   "(the whole repository is checked, not just web/; release from a clean checkout of main):\n  #{dirty.join("\n  ")}"
    end

    # The newest CHANGELOG heading and the web-vX.Y.Z tags must tell the same story, or a bump could hand out a version twice or skip
    # one. A tag for the version about to be made is higher than the heading, so it is refused here too.
    def check_tags!(current)
      stable = @git.tags("#{TAG_PREFIX}*").select { |name| Version::STRICT.match?(name.delete_prefix(TAG_PREFIX)) }

      if current.nil?
        return if stable.empty?

        raise Error, "CHANGELOG.md has no released version, but these tags exist: #{stable.join(', ')}. " \
                     "Run git fetch --tags, and check that CHANGELOG.md is the one from main."
      end

      unless stable.include?("#{TAG_PREFIX}#{current}")
        raise Error, "The newest CHANGELOG heading is #{current}, but the tag #{TAG_PREFIX}#{current} is not in this repository. " \
                     "Run git fetch --tags and try again; if the tag was never made, add it first."
      end

      higher = stable.select { |name| (Version.parts(name.delete_prefix(TAG_PREFIX)) <=> Version.parts(current)) == 1 }
      return if higher.empty?

      raise Error, "A tag is higher than the newest CHANGELOG heading (#{current}): #{higher.join(', ')}. " \
                   "CHANGELOG.md is behind the tags (or the tag already exists); bring it up to date first."
    end

    def print_plan(current, version, tag, message, changelog)
      released = changelog[/^## #{Regexp.escape(version)} \(.*?(?=^## |\z)/m].strip
      @out.puts <<~PLAN
        Dry run: nothing is written.

        Version: #{current || 'none'} -> #{version}

        CHANGELOG.md gets this section, under a fresh empty Unreleased:

        #{released}

        Then:
          - git commit -m "#{message}" (#{CHANGELOG_FILE} only)
          - git tag -a #{tag}

        Pushing the tag makes the Web image job publish #{IMAGE}:#{version}#{stable_note(version)}.
      PLAN
    end

    def stable_note(version)
      parts = Version.parts(version)
      " (and :#{parts[0]}.#{parts[1]} and :latest)"
    end

    def print_next_steps(branch, version, tag)
      @out.puts <<~STEPS

        Push when ready (this script never pushes, builds an image or deploys):
          git push --atomic origin #{push_ref(branch)} #{tag}
        Then watch the "Web image" run for the tag, and deploy the image with:
          bin/kamal deploy --skip-push --version=#{version}
        web/README.md, "Releasing", has the whole sequence.
      STEPS
    end

    # A detached HEAD (a second worktree cannot check out main while the first has it) has no branch name, and git refuses to push
    # "HEAD" as a bare name there, so it goes to main explicitly.
    def push_ref(branch) = branch == "HEAD" ? "HEAD:main" : branch

    def apply(changelog, message)
      File.write(path(CHANGELOG_FILE), changelog)
      @git.add([ path(CHANGELOG_FILE) ])
      @git.commit(message)
    rescue StandardError, Interrupt
      restore_files
      raise
    end

    # The tree was clean when we started, so putting HEAD's file back loses nothing. If even that fails, say so without hiding the
    # original error.
    def restore_files
      @git.restore([ path(CHANGELOG_FILE) ])
    rescue Error => e
      @out.puts "Could not restore the file (#{e.message}). Run: git checkout HEAD -- #{path(CHANGELOG_FILE)}"
    end

    def tag!(tag, message)
      @git.tag(tag, message)
    rescue Error => e
      raise Error, "The release was committed (#{message}) but creating the tag failed: #{e.message}\n" \
                   "To finish by hand: git tag -a #{tag} -m \"#{message}\"\n" \
                   "To undo the commit instead: git reset --hard HEAD~1"
    end
  end
end
