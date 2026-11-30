require "rails_helper"

# Spec 051 Stories 1 to 4 and 9: the About page, for each combination of a build that does or does not claim to be published and an operator who
# does or does not report modifications, and the same page for every viewer.
RSpec.describe "About this instance", type: :request do
  let(:sha) { "0123456789abcdef0123456789abcdef01234567" }
  let(:repo) { "https://github.com/plainprogrammer/trucebearer" }
  let(:published) { { "TRUCEBEARER_VERSION" => "0.3.1", "TRUCEBEARER_COMMIT" => sha } }
  let(:modified) { { "TRUCEBEARER_MODIFICATIONS" => "Changed the order pickers", "TRUCEBEARER_MODIFIED_ON" => "2026-11-20" } }

  # Draws the page for the given environment without touching the process environment.
  def about(env = {})
    allow(InstanceInfo).to receive(:current).and_return(InstanceInfo.build(env))
    get "/about"
    Nokogiri::HTML5(response.body)
  end

  def rows(page) = page.css(".key-value > div").to_h { |row| [ row.at_css("dt").text.strip, row.at_css("dd") ] }

  it "shows the version, the commit and the published release of a published build (AC-1.1, the first test)" do
    page = about(published)

    expect(response).to have_http_status(:ok)
    expect(rows(page)["Version"].text.strip).to eq("0.3.1")
    commit = rows(page)["Commit"].at_css("a")
    expect(commit.text).to eq("0123456789ab")
    expect(commit["href"]).to eq("#{repo}/commit/#{sha}")
    release = rows(page)["Published version"]
    expect(release.text).to include("web-v0.3.1")
    expect(release.at_css("a")["href"]).to eq("#{repo}/tree/web-v0.3.1")
  end

  it "shows no banner and says the operator has reported no changes, for a published and unmodified build (AC-1.2, AC-3.7)" do
    page = about(published)

    expect(page.css(".banner")).to be_empty
    expect(page.text.squish).to include("The operator has not reported any changes to the program.")
  end

  it "names a prerelease tag (AC-1.3)" do
    page = about("TRUCEBEARER_VERSION" => "1.0.0-rc.1", "TRUCEBEARER_COMMIT" => sha)

    expect(rows(page)["Published version"].at_css("a").text).to eq("web-v1.0.0-rc.1")
  end

  describe "a build that does not claim a published version" do
    def expect_unpublished(page)
      expect(page.css(".banner")).to be_empty
      expect(page.text.squish).to include("This build does not claim to match a published version.")
      expect(rows(page).keys).not_to include("Version", "Commit")
      expect(page.css("a").map { |a| a["href"] }.grep(%r{/commit/|/tree/web-v})).to be_empty
    end

    it "says so and shows neither value when no argument is set (AC-2.1)" do
      expect_unpublished(about)
    end

    [ { "TRUCEBEARER_VERSION" => "1.2.3" }, { "TRUCEBEARER_COMMIT" => "0123456789abcdef0123456789abcdef01234567" },
      { "TRUCEBEARER_VERSION" => "v1.2.3", "TRUCEBEARER_COMMIT" => "0123456789abcdef0123456789abcdef01234567" },
      { "TRUCEBEARER_VERSION" => "1.2.3", "TRUCEBEARER_COMMIT" => "ABCDEF" }, { "TRUCEBEARER_VERSION" => " ", "TRUCEBEARER_COMMIT" => " " } ].each do |env|
      it "does the same for #{env.inspect} (AC-2.2, AC-2.3)" do
        expect_unpublished(about(env))
      end
    end
  end

  describe "an operator who reports modifications (the additional term)" do
    it "opens with the warning banner right after the heading and its sentence (AC-3.1)" do
      page = about(modified.merge("TRUCEBEARER_SOURCE_URL" => "https://git.example.org/me/trucebearer"))
      main = page.at_css("main > .stack")
      banner = main.element_children[2]

      expect(main.element_children.first.name).to eq("h1")
      expect(banner["class"]).to include("banner--warning")
      expect(banner.text.squish).to eq("Warning: This instance has been modified from the program the Trucebearer project publishes.")
    end

    it "shows the description as plain text, escaped (AC-3.2)" do
      page = about("TRUCEBEARER_MODIFICATIONS" => "<b>x</b> & \"quotes\"\n second line")

      expect(rows(page)["Description"].text.strip).to eq("<b>x</b> & \"quotes\" second line")
      expect(page.css("main b")).to be_empty
    end

    it "shows the date as a date (AC-3.3)" do
      time = rows(about(modified))["Most recent change"].at_css("time")

      expect(time["datetime"]).to eq("2026-11-20")
      expect(time.text).to eq("20 Nov 2026")
    end

    [ nil, "2026-02-30", "yesterday", "20/11/2026" ].each do |date|
      it "says the date was not given for #{date.inspect} and does not raise (AC-3.4)" do
        page = about("TRUCEBEARER_MODIFICATIONS" => "x", "TRUCEBEARER_MODIFIED_ON" => date)

        expect(response).to have_http_status(:ok)
        expect(rows(page)["Most recent change"].text.strip).to eq("The operator has not given a date.")
      end
    end

    it "shows no banner and no date for a date alone (AC-3.5)" do
      page = about("TRUCEBEARER_MODIFIED_ON" => "2026-11-20")

      expect(page.css(".banner")).to be_empty
      expect(page.css("time")).to be_empty
    end

    it "offers the operator's source on the same page as the notice (AC-3.6)" do
      page = about(modified.merge("TRUCEBEARER_SOURCE_URL" => "https://git.example.org/me/trucebearer"))
      link = page.css("a").find { |a| a.text == "Source code of this instance" }

      expect(page.css(".banner--warning")).not_to be_empty
      expect(link["href"]).to eq("https://git.example.org/me/trucebearer")
      expect(page.css("a").find { |a| a.text == "The project's repository" }["href"]).to eq(repo)
    end

    [ nil, "not a url", "javascript:alert(1)" ].each do |url|
      it "does not offer the project as its own source when the source URL is #{url.inspect} (AC-3.6, AC-4.2)" do
        page = about(modified.merge("TRUCEBEARER_SOURCE_URL" => url))

        expect(page.css("a").map(&:text)).not_to include("Source code of this instance")
        expect(page.text.squish).to include("The operator has not said where the source of the modified version is offered. Ask the operator.")
        expect(page.css("a").find { |a| a.text.start_with?("The project's repository, which this instance was changed from") }["href"]).to eq(repo)
        expect(response.body).not_to include("javascript:")
      end
    end

    it "puts the contact in the sentence about the missing source, when the operator gave one (D5)" do
      page = about(modified.merge("TRUCEBEARER_OPERATOR_CONTACT" => "ops@example.org"))

      expect(page.text.squish).to include("The operator has not said where the source of the modified version is offered. Ask the operator: ops@example.org.")
    end

    it "shows the banner for an unpublished build too, and keeps the unpublished sentence (AC-3.1, AC-3.7)" do
      page = about(modified)

      expect(page.css(".banner--warning").size).to eq(1)
      expect(page.text.squish).to include("This build does not claim to match a published version.")
    end

    it "shows the banner with the build rows for a published build (AC-3.7)" do
      page = about(published.merge(modified))

      expect(page.css(".banner--warning").size).to eq(1)
      expect(rows(page).keys).to include("Version", "Commit")
    end
  end

  describe "source, operator, licenses and notices" do
    it "links the project's repository as the source of an unmodified instance, in a tappable row (AC-4.1)" do
      page = about
      link = page.css("a.list__row").find { |a| a.text == "Source code of this instance" }

      expect(link["href"]).to eq(repo)
      expect(page.text.squish).to include("right to get its source code")
    end

    it "shows the operator's contact as plain text, modified or not, and its absence in words (AC-4.3)" do
      expect(rows(about("TRUCEBEARER_OPERATOR_CONTACT" => "ops@example.org <x>"))["Contact"].text.strip).to eq("ops@example.org <x>")
      expect(rows(about(modified.merge("TRUCEBEARER_OPERATOR_CONTACT" => "ops@example.org")))["Contact"].text.strip).to eq("ops@example.org")
      expect(about.text.squish).to include("The operator has not given a contact.")
    end

    it "links the trademark file at main and says whose marks they are (AC-4.4)" do
      page = about(published)

      expect(page.css("a").find { |a| a.text == "TRADEMARKS.md" }["href"]).to eq("#{repo}/blob/main/TRADEMARKS.md")
      expect(page.text.squish).to include("trademarks of James Thompson")
    end

    it "shows the disclaimer paragraph of web/NOTICE (AC-4.5)" do
      expected = File.read(Rails.root.join("NOTICE")).split(/\n{2,}/).last.split.join(" ")

      expect(about.css("p").map { |p| p.text.squish }).to include(expected)
    end

    it "has one row for each licensed part, with the strings of D7 (AC-4.6)" do
      page = about
      listed = page.css("#about-licenses .key-value > div").map { |row| [ row.at_css("dt").text.strip, row.at_css("dd").text.squish ] }

      expect(listed.map(&:first)).to eq(AboutHelper::LICENSES.map(&:first))
      AboutHelper::LICENSES.each { |part, license, _| expect(listed.to_h[part]).to include(license) }
      expect(AboutHelper::LICENSES.map { |_, license, _| license }).to eq([
        "AGPL-3.0-or-later, with the additional term of section 7(c) (a modified version must say so) and the trademark term of section 7(e)",
        "AGPL-3.0-or-later",
        "CC BY-SA 4.0, © 2026 James Thompson",
        "SIL Open Font License 1.1, © 2017 IBM Corp.",
        "MIT License, © 2020-2026 Paweł Kuna",
        "SIL Open Font License 1.1, © The Fraunces Project Authors"
      ])
    end

    it "shows the default source link for a bad source URL when nothing is modified, and never prints the bad value (AC-4.2)" do
      [ "not a url", "ftp://x", "javascript:alert(1)", "https://user:token@git.example.org/x" ].each do |bad|
        page = about("TRUCEBEARER_SOURCE_URL" => bad)

        expect(page.css("a").find { |a| a.text == "Source code of this instance" }["href"]).to eq(repo)
        expect(response.body).not_to include(bad)
        expect(response.body).not_to include("token@")
      end
    end

    it "keeps the source section, the repository link, the licenses and the disclaimer on every combination of settings (AC-4.7)" do
      [ {}, published, modified, published.merge(modified), { "TRUCEBEARER_SOURCE_URL" => "https://git.example.org/x" },
        modified.merge("TRUCEBEARER_SOURCE_URL" => "nope", "TRUCEBEARER_OPERATOR_CONTACT" => "x") ].each do |env|
        page = about(env)

        expect(response).to have_http_status(:ok)
        expect(page.css("#about-source")).not_to be_empty
        expect(page.css("a").map { |a| a["href"] }).to include(repo)
        expect(page.css("#about-licenses .key-value > div").size).to eq(6)
        expect(page.text.squish).to include("independent, unofficial companion")
      end
    end

    it "points license files at the tag of a published build and at main otherwise (AC-4.8)" do
      hrefs = ->(page) { page.css("#about-licenses a").map { |a| a["href"] }.grep(%r{/blob/}) }

      expect(hrefs.call(about(published))).to all(include("/blob/web-v0.3.1/"))
      expect(hrefs.call(about)).to all(include("/blob/main/"))
      expect(hrefs.call(about)).not_to be_empty
    end

    it "shows the copyright line, a no-warranty sentence and a LICENSE link (AC-4.10)" do
      page = about
      notice_line = File.read(Rails.root.join("NOTICE"))[/^Copyright \(C\) \d{4} .*$/].sub("(C)", "©")

      expect(page.text.squish).to include(notice_line)
      expect(page.text.squish).to include("comes with no warranty")
      expect(page.css("#about-notices a").map { |a| a["href"] }).to include("#{repo}/blob/main/web/LICENSE")
    end

    it "never names the game outside the NOTICE paragraph (AC-4.9)" do
      page = about(published.merge(modified))
      text = page.css("main").text.gsub(File.read(Rails.root.join("NOTICE")).split(/\n{2,}/).last.split.join(" "), "")
      # The word is built from pieces so this file does not contain it (spec/styles/words_spec.rb).
      expect(text).not_to match(Regexp.new("(?i:di" + "plo" + "macy)"))
    end
  end

  describe "secrecy and sameness (Story 9)" do
    it "is classified as showing no order, with a reason (AC-9.1)" do
      entry = SecrecyRoutes::APP.fetch("GET /about")

      expect(entry).to include(shows: :none, revealed: :none)
      expect(entry[:why]).to be_present
      expect(entry[:sweep].call(nil)).to eq("/about")
    end

    it "is drawn by files that read no cookie and no game data (AC-9.3)" do
      files = %w[app/models/instance_info.rb app/models/notice_text.rb app/controllers/about_controller.rb app/views/about/show.html.erb
                 app/helpers/about_helper.rb app/views/shared/_footer.html.erb]
      files.each do |file|
        source = Rails.root.join(file).read
        expect(source).not_to match(/\bcookies\b|\bGame\b|\bSeat\b|\bPhase\b|saved_orders|SavedOrder|Submission/), file
      end
    end
  end
end
