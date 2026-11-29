require "rails_helper"

# Spec 051 FR-1: what the About page says about this instance, decided from a hash so no case touches the process environment.
RSpec.describe InstanceInfo do
  let(:sha) { "0123456789abcdef0123456789abcdef01234567" }

  def build(env = {}) = described_class.build(env)

  describe "the build arguments (D1, D2)" do
    it "counts a build as published when both are well-formed (AC-1.1)" do
      info = build("TRUCEBEARER_VERSION" => "0.3.1", "TRUCEBEARER_COMMIT" => sha)

      expect(info).to be_published
      expect(info.version).to eq("0.3.1")
      expect(info.commit).to eq(sha)
      expect(info.short_commit).to eq("0123456789ab")
      expect(info.tag).to eq("web-v0.3.1")
      expect(info.tag_url).to eq("https://github.com/plainprogrammer/trucebearer/tree/web-v0.3.1")
      expect(info.commit_url).to eq("https://github.com/plainprogrammer/trucebearer/commit/#{sha}")
    end

    it "accepts a prerelease suffix (AC-1.3)" do
      info = build("TRUCEBEARER_VERSION" => "1.0.0-rc.1", "TRUCEBEARER_COMMIT" => sha)

      expect(info).to be_published
      expect(info.tag).to eq("web-v1.0.0-rc.1")
    end

    [ nil, "", "  ", "v1.2.3", "1.2", "1.2.3.4", "1.2.x", "1.2.3 4" ].each do |version|
      it "reads version #{version.inspect} as not published and keeps neither value (AC-2.2, AC-2.3)" do
        info = build("TRUCEBEARER_VERSION" => version, "TRUCEBEARER_COMMIT" => sha)

        expect(info).not_to be_published
        expect([ info.version, info.commit ]).to eq([ nil, nil ])
      end
    end

    [ nil, "", " ", "a" * 39, "a" * 41, "A" * 40, "g" * 40 ].each do |commit|
      it "reads commit #{commit.inspect} as not published and keeps neither value (AC-2.2, AC-2.3)" do
        info = build("TRUCEBEARER_VERSION" => "1.2.3", "TRUCEBEARER_COMMIT" => commit)

        expect(info).not_to be_published
        expect([ info.version, info.commit ]).to eq([ nil, nil ])
      end
    end

    it "reads no arguments as not published (AC-2.1)" do
      expect(build).not_to be_published
    end
  end

  describe "the operator's values (D3)" do
    it "treats blank as unset, trims, and squishes whitespace and newlines to single spaces" do
      info = build("TRUCEBEARER_MODIFICATIONS" => "  Changed\n the   order\tpickers ", "TRUCEBEARER_OPERATOR_CONTACT" => " \n ")

      expect(info.modifications).to eq("Changed the order pickers")
      expect(info).to be_modified
      expect(info.contact).to be_nil
      expect(build).not_to be_modified
    end

    it "keeps the text as given, never as markup" do
      expect(build("TRUCEBEARER_MODIFICATIONS" => "<b>x</b> & \"q\"").modifications).to eq("<b>x</b> & \"q\"")
    end
  end

  describe "the date (D4, AC-3.4)" do
    it "reads a calendar date" do
      expect(build("TRUCEBEARER_MODIFIED_ON" => "2026-11-20").modified_on).to eq(Date.new(2026, 11, 20))
    end

    [ "2026-02-30", "yesterday", "20/11/2026", "2026-1-5", "", nil ].each do |text|
      it "reads #{text.inspect} as not given and does not raise" do
        expect(build("TRUCEBEARER_MODIFIED_ON" => text).modified_on).to be_nil
      end
    end
  end

  describe "the source URL (D5)" do
    it "keeps an http or https URL with a host" do
      expect(build("TRUCEBEARER_SOURCE_URL" => "https://git.example.org/me/trucebearer").source_url).to eq("https://git.example.org/me/trucebearer")
      expect(build("TRUCEBEARER_SOURCE_URL" => "http://git.example.org/x").source_url).to eq("http://git.example.org/x")
    end

    [ "javascript:alert(1)", "ftp://x", "not a url", "https://", "https://user:token@git.example.org/x", "https://user@git.example.org/x", "", nil ].each do |text|
      it "ignores #{text.inspect} (AC-4.2)" do
        expect(build("TRUCEBEARER_SOURCE_URL" => text).source_url).to be_nil
      end
    end

    it "offers the project's repository as the source only when the operator reports no modifications (D5)" do
      repo = described_class::REPOSITORY

      expect(build.source_link_url).to eq(repo)
      expect(build("TRUCEBEARER_MODIFICATIONS" => "x").source_link_url).to be_nil
      expect(build("TRUCEBEARER_MODIFICATIONS" => "x", "TRUCEBEARER_SOURCE_URL" => "https://git.example.org/x").source_link_url).to eq("https://git.example.org/x")
      expect(build("TRUCEBEARER_SOURCE_URL" => "https://git.example.org/x").source_link_url).to eq("https://git.example.org/x")
    end
  end

  describe "the repository links (D7, AC-4.4, AC-4.8)" do
    it "points license files at the tag for a published build and at main otherwise" do
      published = build("TRUCEBEARER_VERSION" => "0.3.1", "TRUCEBEARER_COMMIT" => sha)

      expect(published.file_url("web/NOTICE")).to eq("https://github.com/plainprogrammer/trucebearer/blob/web-v0.3.1/web/NOTICE")
      expect(build.file_url("web/NOTICE")).to eq("https://github.com/plainprogrammer/trucebearer/blob/main/web/NOTICE")
      expect(published.trademarks_url).to eq("https://github.com/plainprogrammer/trucebearer/blob/main/TRADEMARKS.md")
    end
  end

  it "reads the process environment through .current and nothing else (AC-1.4)" do
    expect(described_class.current).to eq(described_class.build(ENV))
  end
end
