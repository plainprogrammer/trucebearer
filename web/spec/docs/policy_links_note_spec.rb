require "rails_helper"

# The README tells an operator how to link their own privacy policy and terms.
RSpec.describe "The policy links note in the README" do
  let(:readme) { File.read(Rails.root.join("README.md")) }
  let(:names) { %w[TRUCEBEARER_PRIVACY_URL TRUCEBEARER_TERMS_URL] }
  let(:table) { readme[/^## Self-hosting on a home lab.*?(?=^## |\z)/m] }
  let(:section) { readme[/^## Privacy policy and terms.*?(?=^## |\z)/m] }

  it "lists both variables in the variable table, neither secret" do
    names.each do |name|
      row = table.lines.find { |line| line.start_with?("| `#{name}`") }
      expect(row).not_to be_nil, "no row for #{name}"
      expect(row.split("|")[3].strip).to eq("No")
    end
  end

  it "says what the addresses must be and that the app holds no text" do
    names.each { |name| expect(section).to include("`#{name}`") }
    expect(section).to include("`https`")
    expect(section).to match(/holds no policy text/i)
    expect(section).to match(/ASCII/)
  end

  it "says plainly that setting the terms address makes the app say a person agrees, and where" do
    expect(section).to match(/setting `TRUCEBEARER_TERMS_URL` puts the sentence/i)
    expect(section).to include("By signing in you agree to the terms of service.")
    expect(section).to include("Sign in as").and include("Pick a power")
    expect(section).to match(/sign-in page/)
  end

  it "says how to host the documents and what a missing link means" do
    expect(section).to match(/host name other than/i)
    expect(section).to match(/refused or did not reach the container/i)
    expect(section).to include("config/deploy.yml")
  end
end
