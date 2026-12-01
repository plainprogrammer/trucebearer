require "fileutils"
require "tmpdir"
require_relative "error"
require_relative "git"
require_relative "snippet"

module PrMediaTools
  # Publishes the captured files in tmp/pr-media to the pr-media branch, in a folder named for the pull request, and builds the
  # Markdown to paste into its description. The branch is an orphan: it shares no history with main, so no binary ever lands on main
  # or a feature branch. Everything happens in a temporary worktree and a temporary directory, so the current checkout (its branch,
  # HEAD, index and files) is never touched, and the branch is fetched and pushed by URL so no local pr-media branch is left behind.
  class Publisher
    BRANCH = "pr-media"
    REPOSITORY = "plainprogrammer/trucebearer"
    REMOTE = "https://github.com/#{REPOSITORY}.git"
    BASE_URL = "https://github.com/#{REPOSITORY}/raw/#{BRANCH}"
    MEDIA = File.join("tmp", "pr-media")
    EXTENSIONS = %w[ .png .gif .mp4 ].freeze
    ORPHAN_GIT = [ 2, 42 ].freeze # git worktree add --orphan

    # root: the web/ folder. git: a PrMediaTools::Git for the checkout. remote and base_url: where to push, and what the links say.
    def initialize(root:, git:, out:, remote: REMOTE, base_url: BASE_URL)
      @root = root
      @git = git
      @out = out
      @remote = remote
      @base_url = base_url
    end

    # The finished files in tmp/pr-media: PNG, GIF and MP4 directly in the folder. Frames live in a dot folder and are ignored.
    def files
      dir = File.join(@root, MEDIA)
      return [] unless File.directory?(dir)

      Dir.children(dir).sort.select { |name| !name.start_with?(".") && File.file?(File.join(dir, name)) && EXTENSIONS.include?(File.extname(name).downcase) }
    end

    def publish(number, dry_run: false)
      number = check_number(number)
      names = files
      if names.empty? && !dry_run
        raise Error, "No media in #{MEDIA}. Run bin/pr-media with no number first: it runs the media specs with capture on."
      end

      snippet = Snippet.build(number, names, base_url: @base_url)
      if dry_run
        print_plan(number, names)
      else
        push(number, names)
      end
      @out.puts "\nMarkdown for the pull request description:\n\n#{snippet}" unless snippet.empty?
    end

    private

    def check_number(number)
      return number.to_s.to_i if /\A[1-9]\d*\z/.match?(number.to_s)

      raise Error, "The pull request number must be a positive integer, not #{number.inspect}."
    end

    def print_plan(number, names)
      @out.puts <<~PLAN
        Dry run: nothing is written and nothing is pushed.

        Would publish to #{BRANCH}/#{number}/ on #{@remote}, replacing that folder if it exists
        (the #{BRANCH} branch is created, with no history shared with main, if it does not exist yet):
        #{names.empty? ? "  (nothing captured yet: a real run captures first)" : names.map { |name| "  #{number}/#{name}" }.join("\n")}
      PLAN
    end

    def push(number, names)
      existing = @git.remote_branch?(@remote, BRANCH)
      check_git_version! unless existing

      Dir.mktmpdir("pr-media-publish") do |tmp|
        worktree = File.join(tmp, "worktree")
        temp_branch = existing ? nil : "pr-media-publish-#{Process.pid}"
        begin
          add_worktree(worktree, temp_branch)
          inside = @git.at(worktree)
          verb = File.directory?(File.join(worktree, number.to_s)) ? "Update" : "Add"
          replace_folder(worktree, number, names)
          inside.add([ number.to_s ])
          if inside.status_lines.empty?
            @out.puts "#{BRANCH}/#{number}/ is already up to date; nothing was pushed."
          else
            inside.commit("#{verb} media for pull request #{number}")
            inside.push(@remote, "HEAD:refs/heads/#{BRANCH}")
            @out.puts "Published #{names.size} file#{'s' unless names.size == 1} to #{BRANCH}/#{number}/ on #{@remote}."
          end
        ensure
          clean_up(worktree, temp_branch)
        end
      end
    end

    def check_git_version!
      installed = @git.version
      return if (installed <=> ORPHAN_GIT) >= 0

      raise Error, "Creating the #{BRANCH} branch needs git #{ORPHAN_GIT.join('.')} or newer (git worktree add --orphan); " \
                   "this is git #{installed.join('.')}. Upgrade git, or create the branch by hand."
    end

    # An existing branch is checked out detached at its fetched tip; a first publish starts an orphan on a temporary local branch
    # that clean_up deletes (the push names the remote branch directly).
    def add_worktree(worktree, temp_branch)
      if temp_branch
        @git.add_orphan_worktree(worktree, temp_branch)
      else
        @git.fetch(@remote, BRANCH)
        # Resolved at once: FETCH_HEAD is shared with any other fetch in this checkout and could move before the worktree is made.
        @git.add_detached_worktree(worktree, @git.rev_parse("FETCH_HEAD"))
      end
    end

    def replace_folder(worktree, number, names)
      folder = File.join(worktree, number.to_s)
      FileUtils.rm_rf(folder)
      FileUtils.mkdir_p(folder)
      names.each { |name| FileUtils.cp(File.join(@root, MEDIA, name), folder) }
    end

    # Best effort and in order: a failure here must not hide the error that got us here.
    def clean_up(worktree, temp_branch)
      [ -> { @git.remove_worktree(worktree) }, -> { @git.prune_worktrees }, -> { temp_branch && @git.delete_branch(temp_branch) } ].each do |step|
        step.call
      rescue Error
        nil
      end
    end
  end
end
