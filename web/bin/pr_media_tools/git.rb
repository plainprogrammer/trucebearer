require_relative "../release_tools/git"
require_relative "error"

module PrMediaTools
  # The git commands publishing needs, on top of the release script's wrapper (same scrubbed environment, same recorded commands).
  # Failures surface as PrMediaTools::Error. Unlike a release, this does push, and only ever to a refspec the caller names.
  class Git < ReleaseTools::Git
    def initialize(dir, env: {}, config: {})
      @options = { env: env, config: config }
      super
    end

    # The same wrapper, run from another directory (the temporary worktree).
    def at(dir) = self.class.new(dir, **@options)

    # [major, minor] of the installed git.
    def version = run("version")[/\d+\.\d+/].split(".").map(&:to_i)

    def remote_branch?(remote, branch) = !run("ls-remote", "--heads", remote, "refs/heads/#{branch}").strip.empty?

    # Leaves the branch's tip in FETCH_HEAD and changes no branch, tag or remote-tracking ref.
    def fetch(remote, branch) = run("fetch", "--quiet", remote, "refs/heads/#{branch}")

    def rev_parse(ref) = run("rev-parse", "--verify", "#{ref}^{commit}").strip

    def add_orphan_worktree(path, branch) = run("worktree", "add", "--quiet", "--orphan", "-b", branch, path)

    def add_detached_worktree(path, ref) = run("worktree", "add", "--quiet", "--detach", path, ref)

    def remove_worktree(path) = run("worktree", "remove", "--force", path)

    def prune_worktrees = run("worktree", "prune")

    def delete_branch(name) = run("branch", "-D", name)

    def push(remote, refspec) = run("push", "--quiet", remote, refspec)

    private

    def run(*args)
      super
    rescue ReleaseTools::Error => e
      raise Error, e.message
    end
  end
end
