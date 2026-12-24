require "spec_helper"
require "bundler"

# Gemfile.lock lists the ruby platform so that the app installs as committed (frozen, as CI and the image install it) on a Ruby
# that the prebuilt platform builds refuse. Such a build caps the Ruby it accepts below the next minor version, and a release that
# accepts a new Ruby comes only after that Ruby does. With the ruby platform listed, the lock also holds each gem's generic build
# and what that build depends on, so Bundler falls back to it and compiles it. A gem that publishes no generic build fails here.
RSpec.describe "The lockfile's platforms" do
  lockfile = Bundler::LockfileParser.new(File.read(File.expand_path("../../Gemfile.lock", __dir__)))
  remedy = "run `bundle lock --add-platform ruby` in web/"

  # A platform that is not listed can lose its entries the next time the lock is resolved.
  it "lists the ruby platform" do
    expect(lockfile.platforms.map(&:to_s)).to include("ruby"), "the ruby platform is not listed: #{remedy}"
  end

  it "holds a generic build of every gem it locks" do
    builds = lockfile.specs.group_by(&:name)
    missing = builds.reject { |_name, specs| specs.any? { |spec| spec.platform == Gem::Platform::RUBY } }.keys

    expect(missing).to be_empty, "no generic build is locked for #{missing.join(", ")}: #{remedy}"
  end
end
