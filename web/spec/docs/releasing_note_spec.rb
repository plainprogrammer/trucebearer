require "rails_helper"

# Issue #54: the README's "Releasing" section tells the maintainer how a release goes. It is held to the script it describes.
RSpec.describe "The releasing note in the README" do
  let(:readme) { File.read(Rails.root.join("README.md")) }
  let(:section) { readme[/^## Releasing.*?(?=^## |\z)/m] }

  it "exists, as its own section" do
    expect(section).not_to be_nil
  end

  it "points at a script that exists and runs, and says to try it with --dry-run first" do
    expect(Rails.root.join("bin/release")).to be_executable
    expect(section).to include("bin/release --dry-run")
  end

  it "says the git tag is the version, that there is no version file, and that nothing is pushed by the script" do
    expect(section).to include("web-vX.Y.Z")
    expect(section).to match(/no version file/i)
    expect(section).to match(/never pushes/i)
    expect(Rails.root.join("VERSION")).not_to exist
  end

  it "says to release from a clean checkout of main, because the whole tree must be clean" do
    expect(section).to match(/clean checkout of main/i)
  end

  it "gives the order: tag pushed, image job watched, package made public, then deployed by version" do
    steps = section[/^1\. .*/m].to_s
    positions = [ "git push --atomic", "Web image", "public", "bin/kamal deploy --skip-push --version=" ].map { |text| steps.index(text) }

    expect(positions).to all(be_a(Integer))
    expect(positions).to eq(positions.sort)
  end

  it "says prereleases are not made by the script" do
    expect(section).to match(/prerelease/i)
    expect(section).to match(/not .*(made|create)/i)
  end

  it "says what to do when the tags are not all here" do
    expect(section).to include("git fetch --tags")
  end
end
