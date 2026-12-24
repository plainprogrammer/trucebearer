require "spec_helper"

# Dependabot resolves for the lower bound of the Gemfile's ruby line, and the image is built on the Dockerfile's RUBY_VERSION.
# Both are copies of the root .ruby-version, kept by hand. This compares the two copies and not the root file: a change to that
# file arrives in a pull request of its own, which must not fail the app's specs.
RSpec.describe "The Ruby version" do
  gemfile = File.read(File.expand_path("../../Gemfile", __dir__))
  dockerfile = File.read(File.expand_path("../../Dockerfile", __dir__))

  it "names the Dockerfile's RUBY_VERSION as the lower bound in the Gemfile" do
    version = dockerfile[/^ARG RUBY_VERSION=(\S+)$/, 1]

    expect(version).not_to be_nil
    expect(gemfile).to match(/^ruby ">= #{Regexp.escape(version)}"$/)
  end
end
