require "spec_helper"

# The README's phone checklist for the whole style guide (#83). It stays small on purpose: the section, the four checks by name,
# the command and the path. The wording is free to change.
RSpec.describe "The README's phone check of the style guide (#83)" do
  readme = File.read(File.expand_path("../../README.md", __dir__))
  section = readme[/^## Checking the style guide on a phone\n.*?(?=^## |\z)/m].to_s

  it "has a section for it" do
    expect(section).not_to be_empty
  end

  it "names the four checks of #71 and points at where the design system describes them" do
    expect(section).to include("16 pixels", "pressed state", "sticky action area", "safe-area").and include("Checks on a real phone")
  end

  it "gives the server command that reaches a phone, and the path" do
    expect(section).to include("bin/rails server -b 0.0.0.0").and include("/styleguide")
  end
end
