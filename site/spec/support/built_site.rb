require "fileutils"
require "open3"
require "pathname"
require "tmpdir"
require_relative "page"
require_relative "scripts"

REPO_ROOT = Pathname.new(File.expand_path("../../..", __dir__))
SITE_ROOT = REPO_ROOT.join("site")

# The site built once per data set: :shipped uses the real _data/, any other
# name is a folder under spec/fixtures/ used as the data directory.
class BuiltSite
  @builds = {}
  @folders = []

  class << self
    def for(name)
      @builds[name] ||= build(name)
    end

    private

    def build(name)
      dir = Dir.mktmpdir("trucebearer-site-")
      @folders << dir
      configs = "_config.yml"
      if name != :shipped
        extra = File.join(dir, "data_dir.yml")
        File.write(extra, "data_dir: #{SITE_ROOT.join("spec", "fixtures", name.to_s)}\n")
        configs += ",#{extra}"
      end
      out, status = Open3.capture2e(
        "bundle", "exec", "jekyll", "build",
        "--source", SITE_ROOT.to_s, "--destination", File.join(dir, "_site"),
        "--config", configs, "--disable-disk-cache",
        chdir: SITE_ROOT.to_s
      )
      raise "jekyll build failed for #{name}:\n#{out}" unless status.success?
      new(Pathname.new(File.join(dir, "_site")))
    end

    public

    def cleanup
      @folders.each { |f| FileUtils.remove_entry(f, true) }
    end
  end

  at_exit { BuiltSite.cleanup }

  def initialize(root)
    @root = root
  end

  def read(path)
    @root.join(path).read
  end

  def paths
    Dir.glob("**/*", File::FNM_DOTMATCH, base: @root.to_s)
       .select { |p| @root.join(p).file? }
       .sort
  end

  def page(path = "index.html")
    Page.new(read(path))
  end
end
