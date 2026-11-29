require "rails_helper"

# Spec 051 AC-8.2 to AC-8.4: the README tells an operator how the About page is set.
RSpec.describe "The About note in the README" do
  let(:readme) { File.read(Rails.root.join("README.md")) }
  let(:variables) { %w[TRUCEBEARER_MODIFICATIONS TRUCEBEARER_MODIFIED_ON TRUCEBEARER_OPERATOR_CONTACT TRUCEBEARER_SOURCE_URL] }
  let(:table) { readme[/^## Self-hosting on a home lab.*?(?=^## |\z)/m] }
  let(:section) { readme[/^## About this instance.*?(?=^## |\z)/m] }

  it "lists the four variables in the variable table, none of them secret (AC-8.2)" do
    variables.each do |name|
      row = table.lines.find { |line| line.start_with?("| `#{name}`") }
      expect(row).not_to be_nil, "no row for #{name}"
      expect(row.split("|")[3].strip).to eq("No")
    end
  end

  it "has its own section that names the page, the variables and the build arguments (AC-8.3)" do
    expect(section).not_to be_nil
    expect(section).to include("/about")
    (variables + %w[TRUCEBEARER_VERSION TRUCEBEARER_COMMIT]).each { |name| expect(section).to include("`#{name}`") }
    expect(section).to include("builder.args")
  end

  it "says the arguments prove nothing, that the variables are configuration, and that another dependency is a modification (AC-8.3)" do
    expect(section).to match(/prove nothing/i)
    expect(section).to match(/not modifications/i)
    expect(section).to include("bundle update")
    expect(section).to include("${")
  end

  it "tells a modified instance to set the description, the date and the source URL, and says the page cannot detect changes (AC-8.4)" do
    expect(section).to match(/set `TRUCEBEARER_MODIFICATIONS`, `TRUCEBEARER_MODIFIED_ON` and `TRUCEBEARER_SOURCE_URL`/)
    expect(section).to match(/cannot detect/i)
    expect(section).to match(/has not said where the source/i)
  end
end
