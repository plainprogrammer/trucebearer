require "spec_helper"
require "bundler"

# Gemfile.lock lists the ruby platform so that the app installs as committed (frozen, as CI and the image install it) on a Ruby
# that the prebuilt platform builds refuse. Such a build caps the Ruby it accepts below the next minor version, and a stable release
# that accepts a new Ruby usually comes only after that Ruby does. With the ruby platform listed, the lock also holds each gem's
# generic build and what that build depends on, so Bundler falls back to it and compiles it. A gem that publishes no generic build
# fails here.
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

    expect(missing).to be_empty, "no generic build is locked for #{missing.join(", ")}: #{remedy}, unless the gem publishes none"
  end

  it "holds every gem that a generic build depends on" do
    generic = lockfile.specs.select { |spec| spec.platform == Gem::Platform::RUBY }
    needed = generic.flat_map { |spec| spec.dependencies.map(&:name) }.uniq
    # Bundler is never locked as a gem of its own.
    missing = needed - lockfile.specs.map(&:name) - [ "bundler" ]

    expect(missing).to be_empty, "not locked, though a generic build needs it: #{missing.join(", ")}: #{remedy}"
  end
end
