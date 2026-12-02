require "spec_helper"

# The README's phone checklist for the whole style guide (#83). It stays small on purpose: the section, the four checks by number,
# the command and the path. The wording is free to change.
RSpec.describe "The README's phone check of the style guide (#83)" do
  readme = File.read(File.expand_path("../../README.md", __dir__))
  section = readme[/^## Checking the style guide on a phone\n.*?(?=^## |\z)/m].to_s

  it "has a section for it" do
    expect(section).not_to be_empty
  end

  it "names the four checks of #71 by their numbers in spec 020" do
    expect(section).to include("AC-1.4", "AC-1.6", "AC-3.2", "AC-3.5")
  end

  it "gives the server command that reaches a phone, and the path" do
    expect(section).to include("bin/rails server -b 0.0.0.0").and include("/styleguide")
  end
end
