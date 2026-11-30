# Plan 051: The "About this instance" page

**Spec:** `web/docs/specs/051-about-instance/spec.md` (v1.0.2, approved at Gate A)
**Base:** `main` at 6e8773a. The stylesheets stand at 31,057 of 32,768 bytes; `styleguide.css` at 3,716 of 6,144. Spec 022 is at 1.8.0, so its new row is 1.9.0. Measure again after any merge of `main`.
**Branch:** `web/51-about-instance`
**Created:** 2026-11-29

## Global Constraints

- Web side only. Nothing under `adjudicator/`, `.github/` or the root files changes (`git diff --name-only main...HEAD` lists only `web/` paths).
- Test first, RSpec. Each phase writes its specs before its code and runs them red. A spec the earlier code already satisfies is shown able to fail by a scratch edit, reverted before the commit.
- No new dependency, no migration, no JavaScript, no model table. The rules engine's constants are not used (`rules_engine_boundary_spec` keeps passing).
- Words: no rulebook text; the game's name appears nowhere under `app/`, `lib/` or `spec/` (`spec/styles/words_spec.rb`). The disclaimer comes from `web/NOTICE` at run time.
- Stylesheets: the three components together at most 1,500 bytes (AC-6.4), each under a two-space-indented `/* ---- Name (#51): ... ---- */` comment; total at most 32,768; `styleguide.css` at most 6,144. If the real CSS does not fit, **stop and ask** before changing a cap.
- Commit messages are plain imperative sentences ending with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. One git operation per shell call. No force-push. `main` comes in by merge. Push and fetch over https with the gh credential helper (the coordinator pre-approved it): `git push https://github.com/plainprogrammer/trucebearer.git web/51-about-instance`.
- Run everything from `web/`. Never two test runs at once in this worktree. Do not touch `.env` files, `config/master.key` or `config/credentials*`.
- Request specs build the page's input with `InstanceInfo.build(hash)` and stub `InstanceInfo.current`; they never write the process environment. System specs run the server in the same process, so they set and restore `TRUCEBEARER_*` in an `around` block, as the other system specs do for the passphrase.

## Goal

`/about` shows, from two build arguments and four operator variables, what this instance runs, whether it claims a published version, what the operator changed and when, where the source and licenses are, and the notices and disclaimer; a footer link reaches it from every page; `.prose`, `.key-value` and `.app-footer` are built and listed in `/styleguide`.

## Gates checked

- **Simplicity:** three parts: `InstanceInfo` (a value built from a hash) with `NoticeText` (one method), `AboutController` with one view, and the footer partial with its CSS. No service, no presenter, no setting model. One new route.
- **Anti-abstraction:** the view reads the `InstanceInfo` value directly. Rails' `URI`, `Date` and `to_json` do the parsing and encoding. The `.key-value` markup is written where it is used, not wrapped in a partial.
- **Integration-first:** Phase 1 writes the failing unit and request specs, including the first test (AC-1.1), before any code. The Dockerfile and `deploy.yml` contracts are specs (Phase 4) before their edits.

## Files

| Create | Responsibility |
|---|---|
| `app/models/instance_info.rb` | the value: build args, operator variables, the shapes of D2/D4/D5, repository links (FR-1) |
| `app/models/notice_text.rb` | the disclaimer paragraph of `web/NOTICE` (D6, FR-2) |
| `app/controllers/about_controller.rb` | `show` (D10) |
| `app/views/about/show.html.erb` | the page of D12 |
| `app/helpers/about_helper.rb` | `AboutHelper::LICENSES`, the license rows of D7 |
| `app/views/shared/_footer.html.erb` | the footer (D8) |
| `spec/models/instance_info_spec.rb`, `spec/models/notice_text_spec.rb` | FR-1, FR-2; AC-1.4, AC-2.2, AC-2.3, AC-3.4, AC-4.2, AC-4.5 |
| `spec/requests/about_spec.rb` | Stories 1 to 4, AC-4.6 to AC-4.10, Story 9 |
| `spec/requests/footer_spec.rb` | Story 5 |
| `spec/docs/license_map_spec.rb` | AC-4.6 (D7): each license, holder and year against the two NOTICE files |
| `spec/config/dockerfile_spec.rb` | AC-2.4, AC-8.6 |
| `spec/docs/about_note_spec.rb` | AC-8.2 to AC-8.4 |
| `spec/system/about_screens_spec.rb` | Story 7 |
| `docs/specs/051-about-instance/screens/*.png` | the screenshots (AC-7.4) |

| Change | What |
|---|---|
| `config/routes.rb` | `get "about"` (with `format: false`) |
| `app/views/layouts/application.html.erb` | render the footer after `main`, before the action area |
| `Dockerfile` | the two `ARG`/`ENV` pairs (D1) |
| `config/deploy.yml` | the four variables under `env.clear`, JSON-encoded; a commented `builder.args` example |
| `spec/support/deploy_config.rb`, `spec/config/deploy_config_spec.rb` | the four variables, AC-8.1 |
| `spec/support/secrecy_routes.rb` | the `GET /about` row |
| `spec/requests/order_secrecy_spec.rb` | two examples on its six viewers: `/about` is identical for all (AC-9.2) and every layout page of the sweep carries the footer (AC-5.1) |
| `app/assets/stylesheets/components.css`, `layout.css` | `.prose`, `.key-value`; `.app-footer` |
| `app/views/styleguide/show.html.erb`, `spec/requests/styleguide_spec.rb` | three sections, the components list |
| `spec/styles/stylesheet_rules_spec.rb` | the 1,500-byte check (AC-6.4) |
| `docs/design-system.md`, `spec/docs/design_system_spec.rb` | the catalog rows (AC-6.2) |
| `README.md` | four rows in the variable table, the "About this instance" section |
| `docs/specs/022-phase-lifecycle/spec.md`, `spec/docs/spec_amendments_spec.rb` | the 1.9.0 row, FR-9's `GET /about` row (AC-8.5) |

---

## Phase 1: The failing specs (red)

**Implements:** FR-1, FR-2, Stories 1 to 4. **Satisfies:** AC-1.1 to AC-1.4, AC-2.1 to AC-2.3, AC-3.1 to AC-3.7, AC-4.1 to AC-4.10, AC-9.2. **Files:** `spec/models/instance_info_spec.rb`, `spec/models/notice_text_spec.rb`, `spec/requests/about_spec.rb`, `spec/docs/license_map_spec.rb`, `spec/requests/order_secrecy_spec.rb`. **Interfaces:** Consumes: nothing. Produces: the contract Phase 2 builds to: `InstanceInfo.build(hash)`, `InstanceInfo.current`, the readers `version commit modifications modified_on contact source_url`, `published? modified? tag tag_url commit_url short_commit ref file_url(path) trademarks_url source_link_url`, constant `InstanceInfo::REPOSITORY`; `NoticeText.disclaimer(path = Rails.root.join("NOTICE"))`; route `about_path`; `AboutHelper::LICENSES`.

- [ ] **Step 1: Write `spec/models/instance_info_spec.rb`.**

```ruby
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

    [ "javascript:alert(1)", "ftp://x", "not a url", "https://", "", nil ].each do |text|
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
```

- [ ] **Step 2: Write `spec/models/notice_text_spec.rb`.**

```ruby
require "rails_helper"
require "tempfile"

# Spec 051 D6, FR-2, AC-4.5: the disclaimer is read from web/NOTICE, and a damaged NOTICE fails here before it can drop the paragraph.
RSpec.describe NoticeText do
  it "returns the last paragraph of web/NOTICE with its line breaks joined" do
    last = File.read(Rails.root.join("NOTICE")).split(/\n{2,}/).map { |text| text.split.join(" ") }.reject(&:empty?).last

    expect(described_class.disclaimer).to eq(last)
    expect(last).to start_with("Trucebearer is an independent, unofficial companion")
    expect(last).not_to include("\n")
  end

  def with_notice(text)
    Tempfile.create("notice") do |file|
      file.write(text)
      file.flush
      yield file.path
    end
  end

  it "reads the last paragraph of any file shaped like it" do
    with_notice("Top\n\nTrucebearer is an independent, unofficial companion\nfor something.\n") do |path|
      expect(described_class.disclaimer(path)).to eq("Trucebearer is an independent, unofficial companion for something.")
    end
  end

  it "raises when the file does not end with the paragraph" do
    with_notice("Trucebearer is an independent, unofficial companion for x.\n\nSomething else last.\n") do |path|
      expect { described_class.disclaimer(path) }.to raise_error(/disclaimer paragraph/)
    end
  end

  it "raises when the file is missing" do
    expect { described_class.disclaimer("/nonexistent/NOTICE") }.to raise_error(/missing/)
  end
end
```

- [ ] **Step 3: Write `spec/requests/about_spec.rb`.** The first test is the first example.

```ruby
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

    it "shows the banner for an unpublished build too, and keeps the unpublished sentence (AC-3.1, AC-3.7)" do
      page = about(modified)

      expect(page.css(".banner--warning").size).to eq(1)
      expect(page.text.squish).to include("This build does not claim to match a published version.")
    end

    it "shows the banner with the build rows for a published build (AC-3.7)" do
      page = about(published.merge(modified))

      expect(page.css(".banner--warning").size).to eq(1)
      expect(rows(page)).to include("Version", "Commit")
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
        "SIL Open Font License 1.1, © The Fraunces Project Authors"
      ])
    end

    it "keeps the source section, the repository link, the licenses and the disclaimer on every combination of settings (AC-4.7)" do
      [ {}, published, modified, published.merge(modified), { "TRUCEBEARER_SOURCE_URL" => "https://git.example.org/x" },
        modified.merge("TRUCEBEARER_SOURCE_URL" => "nope", "TRUCEBEARER_OPERATOR_CONTACT" => "x") ].each do |env|
        page = about(env)

        expect(response).to have_http_status(:ok)
        expect(page.css("#about-source")).not_to be_empty
        expect(page.css("a").map { |a| a["href"] }).to include(repo)
        expect(page.css("#about-licenses .key-value > div").size).to eq(5)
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
```

- [ ] **Step 3b: Write the two repository-level specs.** `spec/docs/license_map_spec.rb` holds D7's check that the page's licenses, holders and years are in the notice files (AC-4.6):

```ruby
require "rails_helper"

# Spec 051 D7, AC-4.6: the license map on the About page says only what the two notice files say. The root NOTICE is outside the app's
# folder, so this is a repository spec (it reads ../NOTICE the way spec/assets/icons_spec.rb reads ../assets). A root-only pull request
# does not run the web specs, so a later change to the root file is caught by the next web pull request.
RSpec.describe "The license map against the notice files" do
  normalize = ->(text) { text.gsub("(C)", "©").split.join(" ") }
  let(:web_notice) { normalize.call(File.read(Rails.root.join("NOTICE"))) }
  let(:root_notice) { normalize.call(File.read(Rails.root.join("../NOTICE"))) }
  let(:both) { "#{web_notice} #{root_notice}" }

  it "names each license in the file that names it" do
    expect(root_notice).to include("AGPL-3.0-or-later")
    expect(root_notice).to include("CC BY-SA 4.0")
    expect(web_notice).to include("SIL Open Font License 1.1")
    expect(root_notice).to include("SIL Open Font License 1.1")
  end

  it "names each holder and year in one of the two files" do
    expect(both).to include("© 2026 James Thompson")
    expect(both).to include("© 2017 IBM Corp.")
    expect(both).to include("© The Fraunces Project Authors")
  end

  it "has a row of the page for each of those, with the same strings (AC-4.6)" do
    licenses = AboutHelper::LICENSES.map { |_, license, _| license }.join(" ")

    [ "AGPL-3.0-or-later", "CC BY-SA 4.0", "SIL Open Font License 1.1", "© 2026 James Thompson", "© 2017 IBM Corp.", "© The Fraunces Project Authors" ].each do |text|
      expect(licenses).to include(text)
      expect(both).to include(text)
    end
  end
end
```

And in `spec/requests/order_secrecy_spec.rb`, inside the describe that defines `viewers`, `context` and `normalized` (the one holding the snapshot sweep), add the AC-9.2 example (the six viewers of the invariance sweep, plus one with no cookie; `/about` sets `@step_in` for none of them, because only game pages do):

```ruby
    it "serves the About page identically to all six viewers and to one with no cookie, setting no game cookie (spec 051 AC-9.2)" do
      pages = viewers.to_h do |name, session|
        session.get "/about"
        [ name, normalized(session.response) ]
      end
      none = open_session
      none.get "/about"
      pages["no cookie"] = normalized(none.response)

      expect(pages.values.uniq.size).to eq(1), pages.reject { |_, page| page == pages.values.first }.keys.join(", ")
      expect(pages.values.first[0]).to eq(200)
      expect(pages.values.first[3]).to be_empty # no host_, seat_ or step_in_ cookie line (comparable reads only those)
    end
```

- [ ] **Step 4: Run them red.** `bundle exec rspec spec/models/instance_info_spec.rb spec/models/notice_text_spec.rb spec/requests/about_spec.rb spec/docs/license_map_spec.rb` — expect: FAIL (uninitialized constant `InstanceInfo`, `NoticeText`, `AboutHelper`; no route for `/about`; `license_map_spec` already fails on `AboutHelper::LICENSES` only in its third example, the first two read the notice files and pass). Note the output in the commit body.
- [ ] **Step 5: Commit.** `Add the failing specs for the About this instance page`.

---

## Phase 2: The value, the route and the page (green)

**Implements:** FR-1, FR-2, FR-3 (the page), D1 to D7, D10, D12. **Satisfies:** AC-1.1 to AC-1.4, AC-2.1 to AC-2.3, AC-3.1 to AC-3.7, AC-4.1 to AC-4.10, AC-9.1 (with Step 5), AC-9.2, AC-9.3. **Files:** `app/models/instance_info.rb`, `app/models/notice_text.rb`, `app/controllers/about_controller.rb`, `app/helpers/about_helper.rb`, `app/views/about/show.html.erb`, `config/routes.rb`, `spec/support/secrecy_routes.rb`. **Interfaces:** Consumes: the Phase 1 specs. Produces: the contract of Phase 1; the page markup that Phase 5 styles (`.key-value`, `.prose`, `ul.list`) and the ids `about-build`, `about-changes`, `about-operator`, `about-source`, `about-licenses`, `about-notices`.

- [ ] **Step 1: `app/models/instance_info.rb`.**

```ruby
# What this instance says about itself on the About page (spec 051). It is built from a hash, so a spec decides each case without touching the
# process environment; `current` builds it from the real one, and the environment is read each time a page is drawn.
class InstanceInfo < Data.define(:version, :commit, :modifications, :modified_on, :contact, :source_url)
  REPOSITORY = "https://github.com/plainprogrammer/trucebearer".freeze
  VERSION_SHAPE = /\A\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?\z/
  COMMIT_SHAPE = /\A[0-9a-f]{40}\z/
  DATE_SHAPE = /\A(\d{4})-(\d{2})-(\d{2})\z/

  def self.current = build(ENV)

  # The build arguments count only as a pair (D2): a version or a commit that cannot be backed up is not kept.
  def self.build(env)
    read = ->(name) { env[name].to_s.split.join(" ").presence }
    version = read.("TRUCEBEARER_VERSION")
    commit = read.("TRUCEBEARER_COMMIT")
    published = version&.match?(VERSION_SHAPE) && commit&.match?(COMMIT_SHAPE)
    new(version: (version if published), commit: (commit if published),
        modifications: read.("TRUCEBEARER_MODIFICATIONS"),
        modified_on: parse_date(read.("TRUCEBEARER_MODIFIED_ON")),
        contact: read.("TRUCEBEARER_OPERATOR_CONTACT"),
        source_url: valid_url(read.("TRUCEBEARER_SOURCE_URL")))
  end

  def self.parse_date(text)
    match = DATE_SHAPE.match(text.to_s) or return nil
    Date.new(*match.captures.map(&:to_i))
  rescue Date::Error
    nil
  end

  def self.valid_url(text)
    uri = URI.parse(text.to_s)
    text if uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    nil
  end

  def published? = version.present?
  def modified? = modifications.present?
  def short_commit = commit[0, 12]
  def tag = "web-v#{version}"
  def tag_url = "#{REPOSITORY}/tree/#{tag}"
  def commit_url = "#{REPOSITORY}/commit/#{commit}"
  def ref = published? ? tag : "main"
  def file_url(path) = "#{REPOSITORY}/blob/#{ref}/#{path}"
  def trademarks_url = "#{REPOSITORY}/blob/main/TRADEMARKS.md"

  # D5: the project's repository is offered as the source only for an instance that reports no modifications.
  def source_link_url = source_url || (REPOSITORY unless modified?)
end
```

- [ ] **Step 2: `app/models/notice_text.rb`.**

```ruby
# The disclaimer of web/NOTICE, the file's last paragraph (spec 051 D6). The page reads it instead of holding a second copy, and
# a NOTICE without it raises here, so the paragraph cannot silently drop off the page.
module NoticeText
  OPENING = "Trucebearer is an independent, unofficial companion".freeze

  def self.disclaimer(path = Rails.root.join("NOTICE"))
    raise "#{path} is missing" unless File.file?(path)

    paragraphs = File.read(path).split(/\n{2,}/).map { |text| text.split.join(" ") }.reject(&:empty?)
    last = paragraphs.last
    raise "#{path} does not end with the disclaimer paragraph" unless last&.start_with?(OPENING)

    last
  end
end
```

- [ ] **Step 3: the route, the controller, the helper.** In `config/routes.rb`, after the `styleguide` constraint block:

```ruby
  # The About page (spec 051). Unconditional: no setting removes it.
  get "about" => "about#show", as: :about, format: false
```

`app/controllers/about_controller.rb`:

```ruby
# The About this instance page (spec 051): the same for every viewer, with no game cookie and no game data.
class AboutController < ApplicationController
  def show
    @info = InstanceInfo.current
    @disclaimer = NoticeText.disclaimer
  end
end
```

`app/helpers/about_helper.rb`:

```ruby
# The license map of the About page (spec 051 D7): the part, its license as the page words it, and the files that carry the text.
module AboutHelper
  LICENSES = [
    [ "This web app", "AGPL-3.0-or-later, with the additional term of section 7(c) (a modified version must say so) and the trademark term of section 7(e)",
      %w[web/LICENSE web/NOTICE] ],
    [ "The rules engine (trucebearer-adjudicator)", "AGPL-3.0-or-later", %w[adjudicator/LICENSE] ],
    [ "Artwork, logo and unit icons", "CC BY-SA 4.0, © 2026 James Thompson", %w[assets/LICENSE] ],
    [ "The IBM Plex Mono font", "SIL Open Font License 1.1, © 2017 IBM Corp.", %w[web/app/assets/fonts/OFL.txt] ],
    [ "The wordmark's letter shapes (Fraunces, outlined)", "SIL Open Font License 1.1, © The Fraunces Project Authors", %w[NOTICE] ]
  ].freeze
end
```

- [ ] **Step 4: `app/views/about/show.html.erb`.**

```erb
<% content_for :title, "About this instance" %>
<% info = @info %>

<div class="stack">
  <h1>About this instance</h1>
  <p>Trucebearer helps a group around a physical board enter secret orders on their phones and have each turn adjudicated. This page says which build this is, who runs it, and where its source and licenses are.</p>

  <% if info.modified? %>
    <%= render "shared/banner", kind: "warning", text: "This instance has been modified from the program the Trucebearer project publishes." %>
  <% end %>

  <section class="stack" aria-labelledby="about-build">
    <h2 id="about-build">This build</h2>
    <dl class="key-value">
      <% if info.published? %>
        <div><dt>Version</dt><dd><%= info.version %></dd></div>
        <div><dt>Commit</dt><dd><%= link_to info.short_commit, info.commit_url %></dd></div>
        <div><dt>Published version</dt><dd>This build says it is the release <%= link_to info.tag, info.tag_url %>.</dd></div>
      <% else %>
        <div><dt>Published version</dt><dd>This build does not claim to match a published version.</dd></div>
      <% end %>
    </dl>
  </section>

  <section class="stack" aria-labelledby="about-changes">
    <h2 id="about-changes">Changes by the operator</h2>
    <% if info.modified? %>
      <dl class="key-value">
        <div><dt>Description</dt><dd><%= info.modifications %></dd></div>
        <div>
          <dt>Most recent change</dt>
          <dd><% if info.modified_on %><time datetime="<%= info.modified_on.iso8601 %>"><%= info.modified_on.strftime("%-d %b %Y") %></time><% else %>The operator has not given a date.<% end %></dd>
        </div>
      </dl>
    <% else %>
      <p>The operator has not reported any changes to the program.</p>
    <% end %>
  </section>

  <section class="stack" aria-labelledby="about-operator">
    <h2 id="about-operator">Operator</h2>
    <% if info.contact %>
      <dl class="key-value"><div><dt>Contact</dt><dd><%= info.contact %></dd></div></dl>
    <% else %>
      <p>The operator has not given a contact.</p>
    <% end %>
  </section>

  <section class="stack" id="about-source" aria-labelledby="about-source-title">
    <h2 id="about-source-title">Source code</h2>
    <div class="prose">
      <p>The program's license gives everyone who uses this instance the right to get its source code.</p>
      <% unless info.source_link_url %>
        <p>The operator has not said where the source of the modified version is offered. Ask the operator.</p>
      <% end %>
    </div>
    <ul class="list">
      <% if info.source_link_url %>
        <li><%= link_to "Source code of this instance", info.source_link_url, class: "list__row" %></li>
      <% end %>
      <% if info.source_url || info.modified? %>
        <% project = info.modified? && !info.source_url ? "The project's repository, which this instance was changed from" : "The project's repository" %>
        <li><%= link_to project, InstanceInfo::REPOSITORY, class: "list__row" %></li>
      <% end %>
    </ul>
  </section>

  <section class="stack" id="about-licenses" aria-labelledby="about-licenses-title">
    <h2 id="about-licenses-title">Licenses</h2>
    <dl class="key-value">
      <% AboutHelper::LICENSES.each do |part, license, files| %>
        <div>
          <dt><%= part %></dt>
          <dd><%= license %>. <%= safe_join(files.map { |path| link_to(path, info.file_url(path)) }, " ") %></dd>
        </div>
      <% end %>
    </dl>
    <p class="prose">Other gems and libraries keep their own licenses; see <%= link_to "web/Gemfile.lock", info.file_url("web/Gemfile.lock") %>.</p>
  </section>

  <section class="stack" id="about-notices" aria-labelledby="about-notices-title">
    <h2 id="about-notices-title">Notices</h2>
    <div class="prose">
      <p>Copyright © 2026 James Thompson. This program comes with no warranty, as its license says; see <%= link_to "web/LICENSE", info.file_url("web/LICENSE") %>.</p>
      <p>The Trucebearer name and logo are trademarks of James Thompson. You may use them on the terms in <%= link_to "TRADEMARKS.md", info.trademarks_url %>.</p>
      <p><%= @disclaimer %></p>
    </div>
  </section>
</div>
```

The `id`s: `#about-licenses` and `#about-notices` sit on the section (the specs select `#about-licenses .key-value` and `#about-notices a`).

- [ ] **Step 5: the secrecy row.** In `spec/support/secrecy_routes.rb`, after the `GET /styleguide` line:

```ruby
    "GET /about" => { shows: :none, revealed: :none, sweep: ->(_c) { "/about" }, why: "instance information: the build, the operator's own text, the license map and the notices; no game data and no game cookie (spec 051)" },
```

- [ ] **Step 6: Run.** `bundle exec rspec spec/models/instance_info_spec.rb spec/models/notice_text_spec.rb spec/requests/about_spec.rb spec/docs/license_map_spec.rb spec/requests/order_secrecy_spec.rb` — expect: PASS.
- [ ] **Step 7: Commit.** `Add the About page with the build, the operator's notice, the source and the licenses`.

---

## Phase 3: The footer, the three components, the style guide

**Implements:** FR-3 (the footer), D8, D9. **Satisfies:** AC-5.1 to AC-5.5, AC-6.1, AC-6.3 to AC-6.5. **Files:** `spec/requests/footer_spec.rb`, `spec/requests/order_secrecy_spec.rb`, `spec/styles/stylesheet_rules_spec.rb`, `spec/requests/styleguide_spec.rb`, `app/views/shared/_footer.html.erb`, `app/views/layouts/application.html.erb`, `app/assets/stylesheets/layout.css`, `app/assets/stylesheets/components.css`, `app/views/styleguide/show.html.erb`. **Interfaces:** Consumes: `about_path`, the Phase 2 page markup. Produces: `footer.app-footer` on every layout page; classes `.app-footer`, `.prose`, `.key-value`; style-guide sections `prose`, `key-value`, `app-footer`.

- [ ] **Step 1: Write `spec/requests/footer_spec.rb` (red).**

```ruby
require "rails_helper"

# Spec 051 Story 5: the link to the About page is on every page the layout draws, in one place, after main and before the action area.
RSpec.describe "The footer link", type: :request do
  around { |example| with_passphrase { example.run } }

  def expect_footer(response, label)
    page = Nokogiri::HTML5(response.body)
    footers = page.css("footer.app-footer")

    expect(footers.size).to eq(1), "#{label}: #{footers.size} footers"
    links = footers.first.css("a")
    expect(links.map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "About this instance", "/about" ] ]), label
    main = page.at_css("main")
    expect(main.next_element).to eq(footers.first), "#{label}: the footer does not follow main"
    actions = page.at_css(".app-actions")
    expect(footers.first.next_element).to eq(actions), "#{label}: the footer is not before the action area" if actions
  end

  it "is on the home page, the forms, the style guide and the About page itself (AC-5.1)" do
    %w[/ /games/new /join /styleguide /about].each do |path|
      get path
      expect(response).to have_http_status(:ok)
      expect_footer(response, path)
    end
  end

  it "is on a seat page, the host page and the stranger response (AC-5.1, AC-5.2)" do
    created = create_game
    id = created.game.public_id

    created.session.get "/games/#{id}"
    expect_footer(created.session.response, "seat page")
    created.session.get "/games/#{id}/host"
    expect_footer(created.session.response, "host page")
    open_session.tap { |session| session.get "/games/#{id}"; expect_footer(session.response, "stranger") }
  end

  it "is on every page the invariance sweep requests that the layout draws (AC-5.1)" do
    created = create_game
    game = created.game
    context = SecrecyRoutes::Context.new(id: game.public_id, code: game.join_code, host_token: created.host_token, france_token: "unused")
    checked = 0

    SecrecyRoutes.sweeps(context).each do |label, sweep|
      created.session.get sweep[:path]
      next unless created.session.response.body.include?('<body class="app">')

      expect_footer(created.session.response, "#{label} #{sweep[:path]}")
      checked += 1
    end

    expect(checked).to be >= 12
  end

  it "is on the refusal that POST /games gives when games are turned off (AC-5.1)" do
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    ENV["TRUCEBEARER_PASSPHRASE"] = nil # no passphrase set: creating a game is refused with a 403 drawn by the layout
    post "/games", params: { passphrase: "anything", power: "england" }

    expect(response).to have_http_status(:forbidden)
    expect_footer(response, "the refusal")
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
  end

  it "is on the results pages of a revealed phase (AC-5.1)" do
    created = create_game
    id = created.game.public_id
    created.game.current_phase.update_columns(adjudication: RulesEngine.adjudicate(RulesEngine.starting_position, []), revealed_at: Time.current)
    created.game.phases.create!(number: 2, position: RulesEngine.starting_position)

    [ "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results", "/games/#{id}/host" ].each do |path|
      created.session.get path
      expect(created.session.response).to have_http_status(:ok)
      expect_footer(created.session.response, path)
    end
  end

  it "is on `/` and `/about` under any setting of the About page's variables (AC-5.4)" do
    [ {}, { "TRUCEBEARER_VERSION" => "0.3.1", "TRUCEBEARER_COMMIT" => "a" * 40, "TRUCEBEARER_MODIFICATIONS" => "x" },
      { "TRUCEBEARER_SOURCE_URL" => "nope", "TRUCEBEARER_MODIFIED_ON" => "x" } ].each do |env|
      allow(InstanceInfo).to receive(:current).and_return(InstanceInfo.build(env))
      [ "/", "/about" ].each do |path|
        get path
        expect_footer(response, "#{path} with #{env.keys.inspect}")
      end
    end
  end

  it "is rendered once in the layout, after main and before the action area, outside every condition (AC-5.3)" do
    lines = Rails.root.join("app/views/layouts/application.html.erb").read.lines
    index = lines.index { |line| line.include?("shared/footer") }

    expect(lines.grep(/shared\/footer/).size).to eq(1)
    expect(lines[index]).not_to match(/<%-?\s*(?:if|unless)\b/)
    expect(lines[0...index].grep(/<\/main>/).size).to eq(1)
    expect(lines[index..].grep(/content_for\?\(:actions\)/).size).to eq(1)
    # Every ERB block that opens before the footer line is closed before it: the depth there is zero.
    opens = /<%-?\s*(?:if|unless|case|begin)\b|<%[^%]*\sdo\b[^%]*%>/
    depth = lines[0...index].sum { |line| line.scan(opens).size - line.scan(/<%-?\s*end\b/).size }
    expect(depth).to eq(0)
    expect(Rails.root.join("app/views/shared/_footer.html.erb").read).not_to match(/ENV|InstanceInfo|\bif\b/)
  end
end
```

Also add to `spec/requests/order_secrecy_spec.rb`, beside the AC-9.2 example, the AC-5.1 check on the six viewers (the stepped-in host's pages carry the step-in bar, so this reaches the layout's `@step_in` branch):

```ruby
    it "draws the footer link once, after main, on every layout page each of the six viewers is sent (spec 051 AC-5.1)" do
      checked = 0
      viewers.each do |name, session|
        SecrecyRoutes.sweeps(context).each do |label, item|
          requester = item[:entry][:fresh] ? open_session : session
          requester.cookies["seat_#{id}"] = @wearing_france_cookie if name == "the host, with France's seat cookie" && !item[:entry][:fresh]
          requester.get item[:path]
          page = Nokogiri::HTML5(requester.response.body)
          next unless page.at_css("body.app")

          footer = page.css("footer.app-footer")
          expect(footer.size).to eq(1), "#{name} on #{label}"
          expect(footer.first.css("a").map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "About this instance", "/about" ] ]), "#{name} on #{label}"
          expect(page.at_css("main").next_element).to eq(footer.first), "#{name} on #{label}"
          checked += 1
        end
      end

      expect(checked).to be >= 6 * 12
    end
```

- [ ] **Step 2: Add the style-guide and budget checks (red).** In `spec/requests/styleguide_spec.rb`, add `prose key-value app-footer` to `components`, and add:

```ruby
    it "shows the prose, key-value and footer samples (spec 051 AC-6.1)" do
      prose = page.css("section[data-component=prose] .prose")
      pairs = page.css("section[data-component=key-value] .key-value")

      expect(prose.size).to be >= 2
      expect(prose.first.css("ul li").size).to be >= 2
      expect(prose.map { |sample| sample.css("a").size }.sum).to be >= 1
      expect(pairs.size).to be >= 2
      expect(pairs.flat_map { |pair| pair.css("dd").map { |dd| dd.text.strip.size } }.max).to be >= 40
      expect(page.css("section[data-component=app-footer] .app-footer").size).to be >= 1
      expect(page.css("footer.app-footer").size).to eq(1) # the layout's own; the sample is a div
    end
```

In `spec/styles/stylesheet_rules_spec.rb`, after the game-card example:

```ruby
  it "keeps the three #51 components within 1,500 bytes together, each under its own comment (spec 051 AC-6.4)" do
    blocks = { "components.css" => [ "Prose", "Key-value" ], "layout.css" => [ "App footer" ] }
    sizes = blocks.flat_map do |file, names|
      css = File.read(File.join(Stylesheets::DIR, file))
      names.map do |name|
        block = css[/^  \/\* ---- #{Regexp.escape(name)} \(#51\): [^\n]* ---- \*\/.*?(?=\n  \/\* ----|\n\}|\z)/m].to_s
        expect(block).not_to be_empty, "no #{name} (#51) block in #{file}"
        block.bytesize
      end
    end

    expect(sizes.sum).to be <= 1500
  end
```

- [ ] **Step 3: Run red.** `bundle exec rspec spec/requests/footer_spec.rb spec/requests/styleguide_spec.rb spec/styles/stylesheet_rules_spec.rb` and the new `order_secrecy_spec.rb` example (`-e 'footer link once'`) — expect: FAIL (no footer; no sections; no blocks).
- [ ] **Step 4: The footer partial and the layout.** `app/views/shared/_footer.html.erb`:

```erb
<%# The one link to the About page (spec 051 D8). Drawn by the layout on every page, with no condition and no setting. %>
<footer class="app-footer">
  <div class="app-column"><%= link_to "About this instance", about_path %></div>
</footer>
```

In `app/views/layouts/application.html.erb`, between `</main>` and the `content_for?(:actions)` block:

```erb
    <%= render "shared/footer" %>
```

- [ ] **Step 5: The CSS.** Append to `layout.css`, inside the layer, before the closing brace:

```css
  /* ---- App footer (#51): the one link to the About page, after main ---- */
  .app-footer {
    border-top: var(--border-width) solid var(--color-border);
    padding-bottom: env(safe-area-inset-bottom, 0px);
  }

  .app-footer a {
    display: inline-flex;
    align-items: center;
    min-height: var(--tap-min);
  }
```

Insert into `components.css` immediately after the Game card block, that is, just above the `/* ----` comment line that opens the block after it (the game-card size check ends its block at that line, so these blocks are not counted in its 2,800 bytes):

```css
  /* ---- Prose (#51): running text with a readable line length ---- */
  .prose {
    max-width: 65ch;
    overflow-wrap: anywhere;
  }

  .prose > * + * {
    margin-top: var(--space-3);
  }

  .prose :is(ul, ol) {
    padding-left: var(--space-5);
  }

  /* ---- Key-value (#51): terms above their values, one ruled row each ---- */
  .key-value {
    margin: 0;
    border-top: var(--border-width) solid var(--color-border);
  }

  .key-value > div {
    padding: var(--space-3) 0;
    border-bottom: var(--border-width) solid var(--color-border);
  }

  .key-value dt {
    color: var(--color-text-muted);
    font-size: var(--text-sm);
  }

  .key-value dd {
    margin: var(--space-1) 0 0;
    overflow-wrap: anywhere;
  }

  .key-value a {
    display: inline-flex;
    align-items: center;
    min-height: var(--tap-min);
  }
```

Check the size right away: `cat app/assets/stylesheets/*.css | wc -c` must stay at or under 32,768 and the three blocks at or under 1,500. If either fails, **stop and ask** (Global Constraints).

- [ ] **Step 6: The style-guide sections.** In `app/views/styleguide/show.html.erb`, after the `game-card` section:

```erb
  <section data-component="prose" class="stack" aria-labelledby="sg-prose">
    <h2 id="sg-prose">Prose</h2>
    <div class="prose">
      <p>Running text for a page that is mostly sentences, such as <a href="#sg-prose">the About page</a>. The line stops at about 65 characters, and paragraphs sit one step apart.</p>
      <ul>
        <li>A list keeps its indent.</li>
        <li>Links are underlined and colored, as everywhere.</li>
      </ul>
    </div>
    <div class="prose">
      <p>A second block holds one long unbroken word, which wraps where it must: supercalifragilisticexpialidocious-and-so-on-without-end-0123456789abcdef0123456789abcdef.</p>
    </div>
  </section>

  <section data-component="key-value" class="stack" aria-labelledby="sg-key-value">
    <h2 id="sg-key-value">Key-value list</h2>
    <dl class="key-value">
      <div><dt>Version</dt><dd>0.3.1</dd></div>
      <div><dt>Commit</dt><dd><a href="#sg-key-value">0123456789ab</a></dd></div>
    </dl>
    <dl class="key-value">
      <div><dt>A long value</dt><dd>0123456789abcdef0123456789abcdef01234567 and https://git.example.org/a/very/long/path/that/never/ends/and/never/scrolls/the/page</dd></div>
    </dl>
  </section>

  <section data-component="app-footer" class="stack" aria-labelledby="sg-app-footer">
    <h2 id="sg-app-footer">Footer</h2>
    <p>The layout draws the real footer at the bottom of every page, this one included. This copy shows the same markup in the page flow.</p>
    <div class="app-footer"><a href="#sg-app-footer">About this instance</a></div>
  </section>
```

- [ ] **Step 7: Run green, then the existing suites a footer could disturb.** `bundle exec rspec spec/requests spec/styles spec/docs` — expect: PASS. If an existing spec counts links or compares pages and now sees the footer, fix the spec's expectation (not the footer) and note it in the commit.
- [ ] **Step 8: Commit.** `Add the footer link and the prose, key-value and footer components`.

---

## Phase 4: The build arguments, the deploy file and the README

**Implements:** FR-4, D1, D3, D11. **Satisfies:** AC-2.4, AC-8.1 to AC-8.4, AC-8.6. **Files:** `spec/config/dockerfile_spec.rb`, `spec/support/deploy_config.rb`, `spec/config/deploy_config_spec.rb`, `spec/docs/about_note_spec.rb`, `Dockerfile`, `config/deploy.yml`, `README.md`. **Interfaces:** Consumes: the four variable names and the two build-argument names. Produces: `env.clear` keys `TRUCEBEARER_MODIFICATIONS`, `TRUCEBEARER_MODIFIED_ON`, `TRUCEBEARER_OPERATOR_CONTACT`, `TRUCEBEARER_SOURCE_URL`; the `ENV` pair in the image.

- [ ] **Step 1: Write the specs (red).** `spec/config/dockerfile_spec.rb`:

```ruby
require "rails_helper"

# Spec 051 D1, AC-2.4, AC-8.6: the image carries the two build arguments in its final stage, and NOTICE and LICENSE ship in it.
RSpec.describe "The Dockerfile and the image's contents" do
  let(:dockerfile) { File.read(Rails.root.join("Dockerfile")) }
  let(:stages) { dockerfile.split(/^(?=FROM )/).reject { |text| text.strip.empty? } }
  let(:final) { stages.last }

  it "declares both arguments with an empty default in the final stage only (AC-2.4)" do
    %w[TRUCEBEARER_VERSION TRUCEBEARER_COMMIT].each do |name|
      expect(final).to match(/^ARG #{name}=""$/)
      expect(stages[0...-1].join).not_to include(name)
    end
  end

  it "copies them to ENV in the KEY=value form, after the final stage's COPY of the app (AC-2.4)" do
    expect(final).to match(/^ENV TRUCEBEARER_VERSION=\$TRUCEBEARER_VERSION \\\n\s+TRUCEBEARER_COMMIT=\$TRUCEBEARER_COMMIT$/)
    expect(final.index("ENV TRUCEBEARER_VERSION")).to be > final.rindex("COPY ")
    expect(final).not_to match(/^ENV \w+ [^=\n]*$/) # the legacy "ENV KEY value" form fails the build check
  end

  it "does not exclude NOTICE or LICENSE from the build context (AC-2.4)" do
    patterns = File.readlines(Rails.root.join(".dockerignore"), chomp: true).reject { |line| line.empty? || line.start_with?("#", "!") }

    %w[NOTICE LICENSE].each do |name|
      excluded = patterns.select { |pattern| File.fnmatch?(pattern.delete_prefix("/").delete_suffix("/"), name, File::FNM_PATHNAME) }
      expect(excluded).to be_empty, "#{name} is excluded by #{excluded.inspect}"
    end
  end

  it "ships web/NOTICE with the additional term (AC-8.6)" do
    expect(File.read(Rails.root.join("NOTICE"))).to include("Additional term under AGPL section 7(c)")
    expect(Rails.root.join("LICENSE")).to exist
  end
end
```

In `spec/support/deploy_config.rb`, change `VARIABLES` to:

```ruby
  VARIABLES = %w[ TRUCEBEARER_HOST TRUCEBEARER_CABLE_ORIGINS TRUCEBEARER_MODIFICATIONS TRUCEBEARER_MODIFIED_ON
                  TRUCEBEARER_OPERATOR_CONTACT TRUCEBEARER_SOURCE_URL ].freeze
```

and its comments ("the two variables") to say "the variables it reads". Add to `spec/config/deploy_config_spec.rb`, a new `describe "the About page's settings (spec 051 D3, AC-8.1)"`:

```ruby
  describe "the About page's settings (spec 051 D3, AC-8.1)" do
    names = %w[TRUCEBEARER_MODIFICATIONS TRUCEBEARER_MODIFIED_ON TRUCEBEARER_OPERATOR_CONTACT TRUCEBEARER_SOURCE_URL]

    it "passes each as a clear value and none as a secret" do
      set = DeployConfig.load(deploy_env.merge(names.to_h { |name| [ name, " value of #{name} " ] }))

      names.each do |name|
        expect(set.dig("env", "clear", name)).to eq("value of #{name}")
        expect(set.dig("env", "secret")).not_to include(name)
      end
    end

    it "renders an empty string for each when unset" do
      names.each { |name| expect(deploy.dig("env", "clear", name)).to eq("") }
    end

    it "carries a hostile value through unchanged, apart from squished whitespace" do
      hostile = "say \"hi\" \\ back: #1 100% {{x}} ${HOME} <b> & more\nnew   line"
      rendered = DeployConfig.load(deploy_env.merge("TRUCEBEARER_MODIFICATIONS" => hostile))

      expect(rendered.dig("env", "clear", "TRUCEBEARER_MODIFICATIONS")).to eq(hostile.split.join(" "))
    end

    it "keeps the build-argument example for a local build commented out" do
      expect(File.read(DeployConfig::PATH)).to match(/^\s*#\s+TRUCEBEARER_VERSION:/)
    end
  end
```

`spec/docs/about_note_spec.rb`:

```ruby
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
```

- [ ] **Step 2: Run red.** `bundle exec rspec spec/config/dockerfile_spec.rb spec/config/deploy_config_spec.rb spec/docs/about_note_spec.rb spec/docs/self_host_note_spec.rb` — expect: FAIL.
- [ ] **Step 3: The Dockerfile.** After the final stage's `COPY --chown=rails:rails --from=build /rails /rails` line, before the `ENTRYPOINT` comment:

```dockerfile
# Which release this image was built from. The publishing workflow passes both as build arguments on a version tag; any other
# build leaves them empty, and the About page then claims no published version (spec 051 D1).
ARG TRUCEBEARER_VERSION=""
ARG TRUCEBEARER_COMMIT=""
ENV TRUCEBEARER_VERSION=$TRUCEBEARER_VERSION \
    TRUCEBEARER_COMMIT=$TRUCEBEARER_COMMIT
```

If Docker is installed, also run `docker build --check .` from `web/` and expect no error (skip and say so if it is not).

- [ ] **Step 4: `config/deploy.yml`.** After the `cable_origins` ERB lines:

```erb
<%# The About page's settings (spec 051 D3): one line each, with whitespace squished, written as JSON strings so a quote, a colon, a # or a backslash cannot break the YAML. %>
<%- require "json" -%>
<%- about = %w[MODIFICATIONS MODIFIED_ON OPERATOR_CONTACT SOURCE_URL].to_h { |name| [ name, ENV["TRUCEBEARER_#{name}"].to_s.split.join(" ") ] } -%>
```

Under `env.clear`, after `TRUCEBEARER_TIME_ZONE: UTC`:

```yaml

    # The About page (/about). The operator's description of how this instance differs from the published program (a modified
    # instance must set it, and TRUCEBEARER_SOURCE_URL too), its date as YYYY-MM-DD, a contact, and where the source is offered.
    # Export them on the deploy machine; unset means "not given". web/README.md, "About this instance", has the rules.
    TRUCEBEARER_MODIFICATIONS: <%= about["MODIFICATIONS"].to_json %>
    TRUCEBEARER_MODIFIED_ON: <%= about["MODIFIED_ON"].to_json %>
    TRUCEBEARER_OPERATOR_CONTACT: <%= about["OPERATOR_CONTACT"].to_json %>
    TRUCEBEARER_SOURCE_URL: <%= about["SOURCE_URL"].to_json %>
```

Replace the commented `# args:` example in the `builder:` block with:

```yaml
  # # Pass arguments and secrets to the Docker build process. To mark a local build of a tag as that release, give the two values
  # # the About page reads (spec 051): the version without the "web-v", and the full commit the tag points at.
  # args:
  #   TRUCEBEARER_VERSION: 0.3.1
  #   TRUCEBEARER_COMMIT: 0123456789abcdef0123456789abcdef01234567
```

keeping `RUBY_VERSION` and `secrets` as commented lines beside them.

- [ ] **Step 5: `README.md`.** In the self-host table, after the `TRUCEBEARER_TIME_ZONE` row, add:

```
| `TRUCEBEARER_MODIFICATIONS` | Deploy machine's shell, optional | No | One line saying how this instance differs from the published program. Setting it makes the About page say the instance is modified. See "About this instance". |
| `TRUCEBEARER_MODIFIED_ON` | Deploy machine's shell, optional | No | The date of the most recent change, `YYYY-MM-DD`. |
| `TRUCEBEARER_OPERATOR_CONTACT` | Deploy machine's shell, optional | No | How to reach you, as plain text. Shown on the About page whether or not you changed anything. |
| `TRUCEBEARER_SOURCE_URL` | Deploy machine's shell, optional | No | Where your source is offered, an `http` or `https` address. Required if you modified the program. |
```

Add a section after "Coming back to a game" (before "Live updates"):

```markdown
## About this instance

`/about` is linked from the footer of every page. It shows the build, what the operator says about changes, the operator's contact, where the source is, the license map, the copyright and no-warranty notice, and the disclaimer (read from `NOTICE`, which ships in the image). No setting removes the page or the link.

**The build.** The image published for a release carries two build arguments, `TRUCEBEARER_VERSION` (the version without the `web-v`, for example `0.3.1`) and `TRUCEBEARER_COMMIT` (the full 40-character commit the tag points at). When both are well-formed the page says "This build says it is the release web-v0.3.1" and links the tag and the commit, so a reader can compare them on GitHub. When either is missing or malformed it says "This build does not claim to match a published version" and shows neither value. These values prove nothing: whoever builds or runs the image can set any value. The page is only as honest as the operator. A local `bin/kamal` build never passes them, so it shows the "does not claim" text; if you build from a checkout of a tag, uncomment the `builder.args` example in `config/deploy.yml` and give the two values.

**What you must say if you changed the program.** The license adds a term (`NOTICE`): a modified instance has to say so, briefly describe the changes and give the date of the latest one, on the page that offers its source. Configuring the app through the variables above, changing deployment files that do not change what the program does, and moving to another published version are not modifications. Changing or updating any other dependency is one, so `bundle update` counts. If you modified the program or its gem, set `TRUCEBEARER_MODIFICATIONS`, `TRUCEBEARER_MODIFIED_ON` and `TRUCEBEARER_SOURCE_URL`. Without a source URL the page says the operator has not said where the source of the modified version is, and never offers the project's repository as yours. The page cannot detect changes on its own.

**Writing the values.** Each is one line of plain text; line breaks and runs of spaces collapse to one space, and nothing is read as markup. `deploy.yml` encodes them, so quotes, colons and `#` are safe. Avoid `${` followed by a name in a value: Kamal puts the value on the `docker run` command line, where the server's shell expands it. A variable you leave unset reaches the container as empty, and Docker may fill an empty name from the server's own environment, which does no harm.
```

- [ ] **Step 6: Run green.** `bundle exec rspec spec/config spec/docs` — expect: PASS (the self-host note spec reads the four new keys and rows).
- [ ] **Step 7: Commit.** `Pass the build arguments, the operator's settings and the README note for the About page`.

---

## Phase 5: The catalog, the amended spec and the screens

**Implements:** D11, Stories 6 (docs) and 7. **Satisfies:** AC-6.2, AC-7.1 to AC-7.4, AC-8.5. **Files:** `spec/docs/design_system_spec.rb`, `spec/docs/spec_amendments_spec.rb`, `spec/system/about_screens_spec.rb`, `docs/design-system.md`, `docs/specs/022-phase-lifecycle/spec.md`, `docs/specs/051-about-instance/screens/*.png`. **Interfaces:** Consumes: the page, the footer, the components. Produces: the screens and the documents.

- [ ] **Step 1: Write the doc specs (red).** In `spec/docs/design_system_spec.rb`, after the #23 example:

```ruby
  it "lists the parts of Issue 51 as built, with their classes and partials (spec 051 AC-6.2)" do
    { ".prose" => nil, ".key-value" => nil, ".app-footer" => "shared/_footer" }.each do |klass, partial|
      line = doc.lines.find { |l| l.include?("`#{klass}`") && l.include?("#51") && l.match?(/built/i) }
      expect(line).not_to be_nil, "no catalog line names #{klass} with #51 and built"
      expect(line).to include(partial) if partial
    end
  end
```

In `spec/docs/spec_amendments_spec.rb`, add:

```ruby
  it "records spec 051's route in spec 022's changelog and route table (spec 051 AC-8.5)" do
    spec = File.read(File.expand_path("../../docs/specs/022-phase-lifecycle/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| 1.9.0 |") }

    expect(row).not_to be_nil
    expect(row).to include("FR-9").and include("GET /about").and include("spec 051")
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new("1.9.0")
    expect(spec.lines.find { |line| line.start_with?("| `GET /about`") }).to include("No game data")
  end
```

Write `spec/system/about_screens_spec.rb`:

```ruby
require "rails_helper"

# Spec 051 Story 7: the About page and the footer at 360 pixels. SCREENSHOTS=<dir> also writes the screenshots of AC-7.4.
RSpec.describe "The About page on a phone", type: :system do
  names = %w[TRUCEBEARER_VERSION TRUCEBEARER_COMMIT TRUCEBEARER_MODIFICATIONS TRUCEBEARER_MODIFIED_ON TRUCEBEARER_OPERATOR_CONTACT
             TRUCEBEARER_SOURCE_URL TRUCEBEARER_PASSPHRASE]
  sha = "0123456789abcdef0123456789abcdef01234567"

  around do |example|
    saved = names.to_h { |name| [ name, ENV[name] ] }
    example.run
  ensure
    saved.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
  end

  def settings(hash)
    hash.each { |name, value| ENV[name] = value }
  end

  def screenshot(name)
    dir = ENV["SCREENSHOTS"]
    page.save_screenshot(File.join(dir, "#{name}.png")) if dir
  end

  def no_sideways_scroll
    widths = evaluate_script(<<~JS)
      ({ page: [document.documentElement.scrollWidth, document.documentElement.clientWidth],
         blocks: Array.from(document.querySelectorAll(".key-value, .prose")).map((el) => [el.scrollWidth, el.clientWidth]) })
    JS
    expect(widths["page"].first).to be <= widths["page"].last
    widths["blocks"].each { |scroll, client| expect(scroll).to be <= client }
  end

  def tap_targets_at_least_44(selector)
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(#{selector.to_json})).filter((el) => el.getBoundingClientRect().height < 43.5).length
    JS
    expect(small).to eq(0)
  end

  it "fits a published, unmodified build with a contact, with tappable links (AC-7.1)" do
    settings("TRUCEBEARER_VERSION" => "0.3.1", "TRUCEBEARER_COMMIT" => sha, "TRUCEBEARER_OPERATOR_CONTACT" => "ops@example.org")
    with_viewport(360) do
      visit "/about"
      expect(page).to have_css("h1", text: "About this instance")
      no_sideways_scroll
      tap_targets_at_least_44(".key-value a, a.list__row, .app-footer a")
      screenshot("01-about-published")
    end
  end

  it "fits a modified, unpublished build with the longest sensible values (AC-7.2)" do
    settings("TRUCEBEARER_MODIFICATIONS" => "Changed the order pickers. " * 15, "TRUCEBEARER_MODIFIED_ON" => "2026-11-20",
             "TRUCEBEARER_OPERATOR_CONTACT" => "a" * 120, "TRUCEBEARER_SOURCE_URL" => "https://git.example.org/#{'path/' * 20}trucebearer")
    with_viewport(360) do
      visit "/about"
      expect(page).to have_css(".banner--warning")
      no_sideways_scroll
      screenshot("02-about-modified")
    end
  end

  it "keeps the footer link clear of the sticky action area at the end of an order screen (AC-7.3)" do
    settings("TRUCEBEARER_PASSPHRASE" => "open sesame")
    with_viewport(360) do
      visit "/games/new"
      fill_in "Passphrase", with: "open sesame"
      click_button "England"
      visit "/games/#{Game.order(:id).last.public_id}/phases/1/orders"
      expect(page).to have_css(".app-actions") # the order screen's sticky bar
      execute_script("window.scrollTo(0, document.body.scrollHeight)")
      rects = evaluate_script(<<~JS)
        (() => {
          const link = document.querySelector(".app-footer a").getBoundingClientRect();
          return { top: link.top, bottom: link.bottom, height: link.height, bar: document.querySelector(".app-actions").getBoundingClientRect().top };
        })()
      JS
      expect(rects["height"]).to be >= 43.5
      expect(rects["top"]).to be >= 0
      expect(rects["bottom"]).to be <= rects["bar"] + 0.5 # the link ends above the bar, which never covers it
      screenshot("03-footer-above-the-action-bar")
    end
  end
end
```

- [ ] **Step 2: Run red.** `bundle exec rspec spec/docs/design_system_spec.rb spec/docs/spec_amendments_spec.rb` — expect: FAIL. The system spec passes already (the page and the footer exist): show it able to fail by changing `.key-value dd` to `white-space: nowrap`, running `bundle exec rspec spec/system/about_screens_spec.rb`, expect FAIL on `no_sideways_scroll`, then revert.
- [ ] **Step 3: `docs/design-system.md`.** Replace the two #51 lines of the 1.0 table and move them to the playtest table as built:

```markdown
| Prose | `.prose` | #51 (built) | Running text with a line of about 65 characters and one spacing step between blocks; the About page's sentences and the notices |
| Key-value list | `.key-value` | #51 (built) | A `dl` of ruled rows with the term in muted small text above the value; values break long words; the build rows, the operator's contact and the license map. Links in it are 44 pixels tall. No mono face |
| Footer | `.app-footer` (partial `shared/_footer`) | #51 (built) | After `main`, before `.app-actions`, on every page: one 44-pixel link, "About this instance", to `/about`. No setting hides it |
```

Delete the old "Prose page, key-value list" and "Footer" rows from the 1.0 table. Update the intro's "Screens #21 to #28" to "Screens #21 to #28 and #51".

- [ ] **Step 4: Spec 022.** In `docs/specs/022-phase-lifecycle/spec.md`: set `**Version:** 1.9.0`; insert as the first data row of the changelog (above the 1.8.0 row):

```
| 1.9.0 | 2026-11-29 | Amended by spec 051 (the About page, #51): FR-9's route table gets a `GET /about` row ("No game data"), as `/about` is classified `shows: :none, revealed: :none` in `spec/support/secrecy_routes.rb`. No other requirement changes. |
```

and add under the `GET /` row of FR-9's table:

```
| `GET /about` | No game data. Static text, the deployment's settings and the build (spec 051) |
```

The row text must not contain the strings the other amendment specs use to find their rows ("spec 028", "spec 029", "Amended by spec 027").
- [ ] **Step 5: Screens.** Run with a directory: `mkdir -p docs/specs/051-about-instance/screens && SCREENSHOTS=$PWD/docs/specs/051-about-instance/screens bundle exec rspec spec/system/about_screens_spec.rb` — expect: PASS and three PNGs. Open each (Read tool) and check them at 360 pixels: nothing clipped, the banner reads first, the footer link visible.
- [ ] **Step 6: Run green.** `bundle exec rspec spec/docs spec/system/about_screens_spec.rb` — expect: PASS.
- [ ] **Step 7: Commit.** `Add the catalog rows, the spec 022 amendment and the screens for the About page`.

---

## Phase 6: Integration verification

**Implements:** all FRs. **Satisfies:** all ACs, AC-9.4 in particular.

- [ ] **Step 1:** `bundle exec rspec` from `web/` — expect: 0 failures. Record the counts. If a system spec flakes, run it alone first; never run two suites at once.
- [ ] **Step 2:** `bin/rubocop` and `bin/brakeman -q` — expect: no offenses, no warnings (the web CI runs only the specs; these are extra).
- [ ] **Step 3:** `cat app/assets/stylesheets/*.css | wc -c` at most 32,768, `styleguide.css` at most 6,144, and the three blocks at most 1,500 (the stylesheet spec says so).
- [ ] **Step 4:** `git diff --name-only main...HEAD` lists only `web/` paths; `git grep -il 'diplo' -- web/app web/lib web/spec` is empty apart from what `words_spec` allows (it passes).
- [ ] **Step 5:** Walk the spec: every AC in `spec.md` has a passing example (the plan's "Satisfies" lines name them); list any gap in the pull request.
- [ ] **Step 6:** Look at the running app once: `bin/rails server` in the background, open `/about` and `/styleguide` through the Orca browser at 360 pixels with `TRUCEBEARER_MODIFICATIONS` unset and set, and stop the server.
- [ ] **Step 7:** Dispatch the read-only Opus implementation review; record its findings and how each was handled in the pull request description.
- [ ] **Step 8:** `sdd-superpowers:session-wrap`; commit only memory a fresh session could not rediscover, inside `web/`, or none.
- [ ] **Step 9:** Push over https, open the draft pull request from `.github/pull_request_template.md` ("Closes #51", `web/` ticked, a reference to #130, the review record, the screenshots, "🤖 Generated with [Claude Code](https://claude.com/claude-code)"), wait for `Web specs` to go green, then `gh pr ready` and `gh pr edit --add-assignee @me`.

## Quickstart validation

```sh
cd web
bundle exec rspec spec/requests/about_spec.rb spec/requests/footer_spec.rb spec/config spec/docs spec/styles
TRUCEBEARER_VERSION=0.3.1 TRUCEBEARER_COMMIT=0123456789abcdef0123456789abcdef01234567 \
TRUCEBEARER_MODIFICATIONS='Changed the order pickers' TRUCEBEARER_MODIFIED_ON=2026-11-20 \
TRUCEBEARER_SOURCE_URL=https://git.example.org/me/trucebearer bin/rails server
# then open http://localhost:3000/about : the warning banner first, the build rows, the operator's description and date, the source link,
# five license rows, the notices; tap "About this instance" in the footer of any other page.
```
