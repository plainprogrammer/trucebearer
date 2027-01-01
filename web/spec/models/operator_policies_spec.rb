require "rails_helper"

# The two addresses an operator may give (docs/behavior/about-and-self-hosting.md, "The operator's privacy policy and terms").
RSpec.describe OperatorPolicies do
  def build(privacy: nil, terms: nil)
    described_class.build("TRUCEBEARER_PRIVACY_URL" => privacy, "TRUCEBEARER_TERMS_URL" => terms)
  end

  it "keeps an https address as written" do
    [ "https://example.org/privacy", "HTTPS://example.org/t", "https://example.org:8443/a?b=1#c" ].each do |url|
      expect(build(privacy: url, terms: url)).to have_attributes(privacy_url: url, terms_url: url)
    end
  end

  it "squishes the spaces and newlines around an address" do
    expect(build(terms: "  https://example.org/t\n").terms_url).to eq("https://example.org/t")
  end

  it "treats unset and blank as nothing" do
    [ nil, "", "  \n " ].each do |value|
      policies = build(privacy: value, terms: value)
      expect(policies).to have_attributes(privacy_url: nil, terms_url: nil)
      expect(policies.links).to eq([])
    end
  end

  it "refuses what is not an https address" do
    [ "http://example.org", "example.org/privacy", "/privacy", "//example.org/x", "https:///x", "https:x",
      "https://user@example.org", "https://user:pass@example.org", "javascript:alert(1)", "https://exa mple.org",
      "https://example.org/a b", "https://example.org/p?a b", "https://example.org/p?a=1 https://example.org/t",
      "https://example.org/datenschutzerklärung", "https://exämple.org" ].each do |value|
      expect(build(privacy: value, terms: value)).to have_attributes(privacy_url: nil, terms_url: nil), value
    end
  end

  # A value that cannot even be split would otherwise stop every page, since the footer asks on each request.
  it "refuses bytes that are not text" do
    invalid = "https://example.org/\xFF".dup.force_encoding(Encoding::UTF_8)
    binary = "https://example.org/\xFF".b
    [ invalid, binary ].each do |value|
      expect(build(privacy: value, terms: value)).to have_attributes(privacy_url: nil, terms_url: nil)
    end
  end

  it "lists the ones that are set, privacy first" do
    privacy = "https://example.org/privacy"
    terms = "https://example.org/terms"
    expect(build(privacy: privacy, terms: terms).links).to eq([ [ "Privacy policy", privacy ], [ "Terms of service", terms ] ])
    expect(build(terms: terms).links).to eq([ [ "Terms of service", terms ] ])
  end

  it "reads the environment" do
    with_env("TRUCEBEARER_PRIVACY_URL" => "https://example.org/p") do
      expect(described_class.current).to have_attributes(privacy_url: "https://example.org/p", terms_url: nil)
    end
  end

  it "reads no other setting, so a broken one cannot stop a page from drawing" do
    env = Hash.new { |_, name| raise "read #{name}" }.merge("TRUCEBEARER_PRIVACY_URL" => nil, "TRUCEBEARER_TERMS_URL" => nil)
    expect(described_class.build(env).links).to eq([])
  end
end
