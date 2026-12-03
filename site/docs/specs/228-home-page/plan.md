# The home page for trucebearer.app: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build `site/`, a Jekyll site with one home page and a 404 page, that invites a group to the table and links to the app and the guide.

**Architecture:** One layout owns the head, the footer and the theme. The home page is `index.html`; the table artwork and the logo are includes; one plain CSS file holds both themes as custom properties. Every outbound address comes from `_data/links.yml`, and one include decides whether a link renders. RSpec builds the site into a temporary folder and reads the output.

**Tech Stack:** Ruby 4.0.10 (root `.ruby-version`), Jekyll 4.4.1, RSpec 3.13, plain HTML and CSS. No theme, no plugins, no JavaScript, no HTML parser.

**Spec:** `site/docs/specs/228-home-page/spec.md`, with `mockup.html` beside it. Read both before starting. Where this plan and the spec disagree, the spec wins; say so in the pull request.

**Before starting:** Issue #227 (the root files and the CI job) must be closed. #228 lists it under "Needs".

## Global Constraints

- Work only inside `site/`. Read `assets/` and `web/docs/design-system.md`; change nothing outside `site/`.
- No `.ruby-version` in `site/`.
- Jekyll with no theme and no plugins. `Gemfile` holds exactly `jekyll` (`~> 4.4`) and `rspec` (`~> 3.13`). `Gemfile.lock` is committed.
- "Trucebearer" is one word. No file, class, id, data key or CSS name contains or echoes "Diplomacy" or "Dip".
- "Diplomacy" appears only inside `<p class="description">` and `<p class="disclaimer">`. Never in the title, a heading, a button, an `alt`, an `aria-label` or a `meta` field. Never "official", "licensed" or "authorized" about Trucebearer.
- No `script` element, no `<style>` element, no `style` attribute, no cookie, and no resource loaded from another host.
- A blank optional link renders nothing at all: no button, no heading, no rule.
- The seven power colors, exactly: England `#822635`, France `#744983`, Germany `#196666`, Italy `#866713`, Austria `#586f2a`, Russia `#994324`, Turkey `#324e8f`.
- Text sizes in `rem`; no root font size; nothing animates.
- Test first. Each task ends with `bundle exec rspec` green, run from `site/`.
- Commit messages are one plain sentence ending in `(#228)`, with the `Co-Authored-By` trailer the session specifies.
- Write every sentence of the documents and the page from scratch, except the disclaimer, which uses the README's words.

## Checked before this plan was written

These were tried on the maintainer's machine, so the builder need not rediscover them:

- Jekyll 4.4.1 installs and builds on Ruby 4.0.10.
- A second config file with `data_dir: spec/fixtures/<name>` makes Jekyll read fixture data, even when `spec` is in `exclude`.
- Jekyll publishes every file it is not told to exclude, including `AGENTS.md` and `LICENSE`.
- In Jekyll's Liquid an empty string is truthy, and `!= blank` is true for both `nil` and `""`. The test that works for `nil`, `""` and spaces alike is `{% assign v = value | strip %}{% if v != "" %}`.

## Review Focus

Conditions the spec implies but does not spell out. Each has a test in the task named.

1. **A link set to an empty string or to spaces** (`guide: ""`). Expected: it renders nothing, the same as a blank entry. Task 4.
2. **A supporter entry with no `name` or no `url`.** Expected: that entry is skipped; if no entry is whole, the section is absent. Task 4.
3. **Source files published by accident** (`AGENTS.md`, `README.md`, `docs/`, `spec/`, the `Gemfile`). Expected: the built folder holds exactly the files meant for visitors. Task 1.
4. **An address typed without `https://`** (`guide: guide.trucebearer.app`), which a browser would treat as a path on this site. Expected: the suite fails on the shipped data file. Task 4.
5. **The font file fails to load, or text is enlarged to 200% on a 320-pixel screen.** Expected: the headline falls back to Georgia and stays readable, and button labels wrap instead of being cut off. Task 5.

## File structure

```
site/
├── Gemfile  Gemfile.lock  _config.yml  .gitignore  .rspec
├── AGENTS.md  CLAUDE.md  README.md  LICENSE          (CC BY-SA 4.0)
├── index.html                the home page: headline, description, buttons, optional sections
├── 404.html
├── _layouts/default.html     head, logo, page content, footer
├── _includes/
│   ├── logo.html             the mark and the themed wordmark
│   ├── table.html            the table artwork: symbols and the ring of pieces
│   └── optional-link.html    one link, or nothing when its address is blank
├── _data/links.yml
├── assets/
│   ├── site.css
│   ├── brand/                mark-tile.svg, wordmark.svg, wordmark-on-dark.svg, og-image-1200x630.png
│   └── fonts/                Fraunces.woff2 (the static 72pt SemiBold), OFL.txt
├── icon.svg  favicon.ico  apple-touch-icon.png
├── docs/page.md              the system document (Task 7)
└── spec/                     (AGPL-3.0-or-later, own LICENSE)
    ├── LICENSE  spec_helper.rb
    ├── support/built_site.rb  support/page.rb
    ├── fixtures/filled/links.yml  fixtures/partial/links.yml  fixtures/blankish/links.yml
    └── publishing_spec.rb  head_and_footer_spec.rb  words_spec.rb  artwork_spec.rb
        links_spec.rb  stylesheet_spec.rb  not_found_spec.rb
```

No `bin/` folder: nothing here needs a script yet.

---

### Task 1: The skeleton, and only visitor files are published

**Files:**
- Create: `site/Gemfile`, `site/Gemfile.lock`, `site/_config.yml`, `site/.gitignore`, `site/.rspec`, `site/LICENSE`, `site/spec/LICENSE`, `site/index.html` (a stub), `site/_data/links.yml`
- Create: `site/spec/spec_helper.rb`, `site/spec/support/built_site.rb`, `site/spec/support/page.rb`
- Test: `site/spec/publishing_spec.rb`

**Interfaces:**
- Produces, in `spec/support/built_site.rb`:
  - `REPO_ROOT` (`Pathname`, the repository root) and `SITE_ROOT` (`Pathname`, `site/`).
  - `BuiltSite.for(name) -> BuiltSite`, where `name` is `:shipped` (the real `_data/`) or a fixture folder name (`:filled`, `:partial`, `:blankish`). It runs `bundle exec jekyll build` once per name into a `Dir.mktmpdir`, memoizes the result, raises with Jekyll's output if the build fails, and removes the folders `at_exit`. For a fixture it writes a one-line config file (`data_dir: spec/fixtures/<name>`) into the temporary folder and passes `--config _config.yml,<that file>`.
  - `BuiltSite#read(path) -> String`, `BuiltSite#paths -> Array<String>` (sorted, relative, files only), `BuiltSite#page(path = "index.html") -> Page`.
- Produces, in `spec/support/page.rb`, `Page.new(html)` with regex-based readers (no parser):
  - `#html -> String`, `#title -> String`, `#headings -> Array<String>` (text of `h1` to `h6`), `#links -> Array<[href, text]>` (every `a`, text with tags stripped and whitespace squeezed), `#attribute_values(name) -> Array<String>`, `#meta(key) -> String or nil` (matches `name=` or `property=`), `#without(css_class) -> Page` (the page with every `<p class="css_class">…</p>` removed).

- [ ] **Step 1: Write `site/Gemfile`** with the two gems, run `bundle install`, and confirm `Gemfile.lock` records `jekyll (4.4.1)` or a later 4.x.

- [ ] **Step 2: Write the failing test**

```ruby
# spec/publishing_spec.rb
RSpec.describe "what the build publishes" do
  let(:site) { BuiltSite.for(:shipped) }

  it "publishes exactly the files meant for visitors" do
    expect(site.paths).to eq(%w[index.html])
  end
end
```

Later tasks add their own files to this list. It is the one place that says what is public.

- [ ] **Step 3: Run it.** `bundle exec rspec spec/publishing_spec.rb`. Expected: fails, `BuiltSite` is not defined.

- [ ] **Step 4: Write the helpers and the skeleton.**
  - `_config.yml`: `title: Trucebearer`, `url: https://trucebearer.app`, `baseurl: ""`, and `exclude:` listing `AGENTS.md`, `CLAUDE.md`, `README.md`, `LICENSE`, `docs`, `spec`, `.rspec`. (Jekyll already excludes the `Gemfile`, `Gemfile.lock` and `vendor`.) Add a comment that a new non-public file must be added here.
  - `_data/links.yml`: exactly the block under "The links" in the spec.
  - `index.html`: front matter and one line, enough to build.
  - `.gitignore`: `_site/`, `.jekyll-cache/`, `.jekyll-metadata`, `vendor/`, `.bundle/`.
  - `.rspec`: `--require spec_helper`.
  - `LICENSE`: a copy of `guide/LICENSE`. `spec/LICENSE`: a copy of `guide/capture/LICENSE`.

- [ ] **Step 5: Run it.** Expected: passes. Run `bundle exec jekyll build` once by hand and confirm `_site/` appears and git ignores it.

- [ ] **Step 6: Commit.** "Add the site's Jekyll skeleton and a check on what it publishes (#228)".

---

### Task 2: The layout: head, footer and the words rule

**Files:**
- Create: `site/_layouts/default.html`, `site/assets/brand/og-image-1200x630.png`, `site/icon.svg`, `site/favicon.ico`, `site/apple-touch-icon.png`
- Modify: `site/index.html` (use the layout), `site/spec/publishing_spec.rb` (the new files)
- Test: `site/spec/head_and_footer_spec.rb`, `site/spec/words_spec.rb`

**Interfaces:**
- Consumes: `BuiltSite`, `Page`, `REPO_ROOT` from Task 1.
- Produces: the layout, with `{{ content }}` inside `<main>`, a `<footer>` holding `<p class="disclaimer">`, and page front matter `title` (optional; the `<title>` is "Trucebearer" when absent and "<title> · Trucebearer" when present). The stylesheet link (`/assets/site.css`) is added in Task 5.

- [ ] **Step 1: Write the failing tests**

```ruby
# spec/head_and_footer_spec.rb
RSpec.describe "the head and the footer" do
  let(:site) { BuiltSite.for(:shipped) }
  let(:page) { site.page }

  it "is titled with the name alone" do
    expect(page.title).to eq("Trucebearer")
  end

  it "describes the app in the manifest's words" do
    expect(page.meta("description")).to eq(
      "Enter your secret orders on your phone and have each turn adjudicated, around a physical board."
    )
  end

  it "carries the link-preview fields" do
    expect(page.meta("og:title")).to eq("Trucebearer")
    expect(page.meta("og:description")).to eq(page.meta("description"))
    expect(page.meta("og:url")).to eq("https://trucebearer.app/")
    expect(page.meta("og:image")).to eq("https://trucebearer.app/assets/brand/og-image-1200x630.png")
    expect(page.meta("twitter:card")).to eq("summary_large_image")
  end

  it "names its canonical address" do
    expect(page.html).to include('<link rel="canonical" href="https://trucebearer.app/">')
  end

  it "links its icons" do
    expect(page.html).to include('<link rel="icon" href="/icon.svg" type="image/svg+xml">')
    expect(page.html).to include('<link rel="icon" href="/favicon.ico" sizes="32x32">')
    expect(page.html).to include('<link rel="apple-touch-icon" href="/apple-touch-icon.png">')
  end

  it "sets a theme color for each theme" do
    expect(page.html).to match(/<meta name="theme-color" content="#eef3f6" media="\(prefers-color-scheme: light\)">/)
    expect(page.html).to match(/<meta name="theme-color" content="#16191D" media="\(prefers-color-scheme: dark\)">/i)
  end

  it "links the source and names the license in the footer" do
    footer = page.html[/<footer.*<\/footer>/m]
    expect(footer).to include('href="https://github.com/plainprogrammer/trucebearer"')
    expect(footer).to include("CC BY-SA 4.0")
  end

  it "carries the trademark disclaimer" do
    disclaimer = page.html[/<p class="disclaimer">.*?<\/p>/m]
    expect(disclaimer).to include("independent, unofficial companion")
    expect(disclaimer).to include("Diplomacy® is a registered trademark of Hasbro, Inc.")
    expect(disclaimer).to include("not affiliated with, sponsored or endorsed by Hasbro, Avalon Hill or Renegade Game Studios")
    expect(disclaimer).to include("buying a copy")
  end

  {
    "assets/brand/og-image-1200x630.png" => "assets/brand/social/og-image-1200x630.png",
    "icon.svg" => "assets/brand/rails/public/icon.svg",
    "favicon.ico" => "assets/brand/rails/public/favicon.ico",
    "apple-touch-icon.png" => "assets/brand/rails/public/apple-touch-icon.png"
  }.each do |published, master|
    it "publishes #{published} as an exact copy of its master" do
      expect(site.read(published).b).to eq(REPO_ROOT.join(master).binread)
    end
  end
end
```

```ruby
# spec/words_spec.rb
RSpec.describe "the words rule" do
  %w[index.html].each do |path|
    it "names the game only in the description and the disclaimer of #{path}" do
      rest = BuiltSite.for(:filled).page(path).without("description").without("disclaimer")
      expect(rest.html).not_to match(/diplomacy/i)
    end

    it "never calls Trucebearer official, licensed or authorized in #{path}" do
      rest = BuiltSite.for(:filled).page(path).without("disclaimer")
      expect(rest.html).not_to match(/\b(official|licensed|authorized)\b/i)
    end
  end
end
```

`words_spec.rb` lists its pages by name, so a broken build fails the examples instead of stopping the whole suite from loading; Task 6 adds `404.html` to the list. It builds the `filled` fixture, so create `spec/fixtures/filled/links.yml` now with the content given in Task 4.

- [ ] **Step 2: Run them.** Expected: every `head_and_footer_spec.rb` example fails (no title, no meta, files missing). The `words_spec.rb` examples pass already, because a stub page has no forbidden words; they guard what later tasks write.

- [ ] **Step 3: Write the layout and copy the four files.** The disclaimer is the README's paragraph ("Trucebearer is an independent, unofficial companion… buying a copy."), word for word. The source link's address comes from `site.data.links.source`. Word the license line without "licensed" (for example "Text and artwork: CC BY-SA 4.0"), because `words_spec.rb` forbids that word outside the disclaimer. `lang="en"`, a `viewport` meta, `icon.svg` and `favicon.ico` as icons, `apple-touch-icon.png` as the touch icon. Add the four files to the list in `publishing_spec.rb`.

- [ ] **Step 4: Run the whole suite.** Expected: passes.

- [ ] **Step 5: Commit.** "Add the site's layout with its head, footer and disclaimer (#228)".

---

### Task 3: The logo and the table

**Files:**
- Create: `site/_includes/logo.html`, `site/_includes/table.html`, `site/assets/brand/mark-tile.svg`, `site/assets/brand/wordmark.svg`, `site/assets/brand/wordmark-on-dark.svg`
- Modify: `site/_layouts/default.html` (include the logo above `<main>`), `site/index.html` (include the table), `site/spec/publishing_spec.rb`
- Test: `site/spec/artwork_spec.rb`

**Interfaces:**
- Produces: `{% include logo.html %}` (classes `logo`, `logo-mark`, `logo-wordmark`) and `{% include table.html %}`. In the table: symbols with ids `piece-army`, `piece-fleet` and `piece-supply-center`; each of the seven `<use>` elements carries `class="piece power-<name>"`; the disc is `<circle class="table-disc">` and the dotted line `<circle class="seat-line">`. Task 5 styles these names.

- [ ] **Step 1: Write the failing tests**

```ruby
# spec/artwork_spec.rb
RSpec.describe "the artwork" do
  let(:site) { BuiltSite.for(:shipped) }
  let(:html) { site.read("index.html") }
  let(:table) { html[/<svg class="table".*?<\/svg>/m] }

  POWERS = %w[england france germany italy austria russia turkey].freeze

  it "shows the mark and a wordmark for each theme" do
    expect(html).to include('src="/assets/brand/mark-tile.svg"')
    expect(html).to match(/<source media="\(prefers-color-scheme: dark\)" srcset="\/assets\/brand\/wordmark-on-dark\.svg">/)
    expect(html).to match(/<img[^>]*src="\/assets\/brand\/wordmark\.svg"[^>]*alt="Trucebearer"/)
  end

  it "gathers four armies and three fleets around one supply center" do
    uses = table.scan(/<use[^>]*>/)
    expect(uses.grep(/href="#piece-army"/).size).to eq(4)
    expect(uses.grep(/href="#piece-fleet"/).size).to eq(3)
    expect(uses.grep(/href="#piece-supply-center"/).size).to eq(1)
  end

  it "gives each power one piece, clockwise from the top, alternating army and fleet" do
    pieces = table.scan(/<use[^>]*class="piece power-(\w+)"[^>]*>/).flatten
    expect(pieces).to eq(POWERS)
    kinds = table.scan(/<use[^>]*href="#piece-(army|fleet)"[^>]*>/).flatten
    expect(kinds).to eq(%w[army fleet army fleet army fleet army])
  end

  it "is one labeled image for screen readers" do
    expect(table).to match(/<svg class="table"[^>]*role="img"[^>]*aria-label="[^"]+"/)
  end

  {
    "piece-army" => "assets/icons/army.svg",
    "piece-fleet" => "assets/icons/fleet.svg",
    "piece-supply-center" => "assets/icons/supply-center.svg"
  }.each do |id, master|
    it "draws ##{id} with its master's path data" do
      symbol = table[/<symbol id="#{id}".*?<\/symbol>/m]
      original = REPO_ROOT.join(master).read
      expect(symbol.scan(/ d="([^"]+)"/)).to eq(original.scan(/ d="([^"]+)"/))
      expect(symbol.scan(/ (fill|fill-rule)="([^"]+)"/)).to eq(original.scan(/ (fill|fill-rule)="([^"]+)"/))
    end
  end

  %w[mark-tile.svg wordmark.svg wordmark-on-dark.svg].each do |name|
    it "publishes #{name} as an exact copy of its master" do
      expect(site.read("assets/brand/#{name}").b).to eq(REPO_ROOT.join("assets/brand/masters", name).binread)
    end
  end
end
```

- [ ] **Step 2: Run it.** Expected: fails; there is no table.

- [ ] **Step 3: Write `logo.html`.** One `<a class="logo" href="/">` holding an `<img class="logo-mark">` for the mark with an empty `alt` (the wordmark under it carries the name), then `<picture>` with the dark `source` and the light `<img class="logo-wordmark">`, `alt="Trucebearer"`. Give the mark `width="56" height="56"`: `assets/brand/README.md` keeps `mark-tile.svg` for 48 pixels and up, so it is drawn a little larger than the mockup's 44. Give the wordmark `width="154" height="28"` (its drawing is 658.1 by 120). Task 5 keeps at least 14 pixels clear on every side of the logo, a quarter of the mark's height, as that README asks.

- [ ] **Step 4: Write `table.html`.** One `<svg class="table" viewBox="0 0 280 280" role="img" aria-label="…">`:
  - The three symbols, each `viewBox="0 0 32 32"`, with the masters' paths. In the unit symbols the silhouette keeps `fill="currentColor"` and the marks group keeps `fill="#fff"`. In the supply center the disk keeps `fill="#fff"` and the edge and center keep `fill="currentColor"`.
  - `<circle class="table-disc" cx="140" cy="140" r="132"/>`, `<circle class="seat-line" cx="140" cy="140" r="96"/>`.
  - The supply center: `<use href="#piece-supply-center" class="table-center" x="90" y="90" width="100" height="100"/>`.
  - The seven pieces, each 42 wide and high, in this order with these top-left corners. They are the approved mockup's (A2) values, not a pure circle: the army shield is drawn left of center in its box, so an evenly computed ring looks lopsided.

    | Power | Symbol | x | y |
    |---|---|---|---|
    | england | army | 123 | 24 |
    | france | fleet | 191 | 62 |
    | germany | army | 216 | 142 |
    | italy | fleet | 159 | 207 |
    | austria | army | 82 | 207 |
    | russia | fleet | 25 | 142 |
    | turkey | army | 49 | 62 |

  - Drop the masters' `id` attributes (`silhouette`, `marks` and the rest) inside the symbols: two unit drawings in one document would repeat them.

- [ ] **Step 5: Copy the three brand files, add them to `publishing_spec.rb`, run the whole suite.** Expected: passes.

- [ ] **Step 6: Commit.** "Add the logo and the round-table artwork to the site (#228)".

---

### Task 4: The words, the buttons and the optional links

**Files:**
- Create: `site/_includes/optional-link.html`, `site/spec/fixtures/filled/links.yml` (if not made in Task 2), `site/spec/fixtures/partial/links.yml`, `site/spec/fixtures/blankish/links.yml`
- Modify: `site/index.html`
- Test: `site/spec/links_spec.rb`

**Interfaces:**
- Produces: `{% include optional-link.html url=… label=… class=… %}`, which outputs one `<a class="button {{ class }}" href="{{ url }}">{{ label }}</a>` when `url` and `label` are both non-blank after `strip`, and nothing otherwise. Classes used: `primary`, `secondary`.
- Produces, in `index.html`: `<h1>`, `<p class="description">`, `<div class="actions">`, and the two optional `<section>`s with ids `get-the-app` and `support`, each with an `<h2>`.

**Fixtures.** `filled` uses addresses of its own for `play` and `source`, so the tests prove the page reads both from the data file. `partial` and `blankish` use the shipped ones; `blankish` must build the same page as the shipped data.

```yaml
# filled
play: https://play.example.org
source: https://example.org/source
guide: https://guide.example.org
stores:
  app_store: https://apps.apple.com/app/id0000000000
  google_play: https://play.google.com/store/apps/details?id=app.trucebearer.example
supporters:
  - name: Sponsor on GitHub
    url: https://github.com/sponsors/example
  - name: Give once
    url: https://example.org/give
```

```yaml
# partial
play: https://play.trucebearer.app
source: https://github.com/plainprogrammer/trucebearer
guide: "   "
stores:
  app_store: https://apps.apple.com/app/id0000000000
  google_play: ""
supporters:
  - name: No address
  - url: https://example.org/no-name
  - name: Give once
    url: https://example.org/give
```

```yaml
# blankish
play: https://play.trucebearer.app
source: https://github.com/plainprogrammer/trucebearer
guide: ""
stores:
  app_store: ""
  google_play: "  "
supporters:
  - name: No address
  - url: https://example.org/no-name
```

- [ ] **Step 1: Write the failing tests**

```ruby
# spec/links_spec.rb
require "yaml"

RSpec.describe "the links" do
  def links(name) = BuiltSite.for(name).page.links
  def headings(name) = BuiltSite.for(name).page.headings

  it "has one headline and the description" do
    page = BuiltSite.for(:shipped).page
    expect(page.headings.first).to eq("Gather round the table.")
    expect(page.html.scan(/<h1/).size).to eq(1)
    expect(page.html).to match(%r{<p class="description">\s*A companion for the board game Diplomacy, played face to face\. Everyone enters secret orders on their own phone, and Trucebearer works out the turn\.\s*</p>})
  end

  context "with the shipped data" do
    it "offers Play, and nothing that is not ready" do
      expect(links(:shipped)).to include(["https://play.trucebearer.app", "Play"])
      expect(links(:shipped).map(&:last)).not_to include("Read the guide")
      expect(headings(:shipped)).to eq(["Gather round the table."])
      html = BuiltSite.for(:shipped).page.html
      expect(html).not_to include("<section")
      expect(html).not_to include("<hr")
      expect(html).not_to include("free and open source")
    end

    it "links out only to the app and the source" do
      outside = links(:shipped).map(&:first).reject { |href| href.start_with?("/") }
      expect(outside.uniq).to contain_exactly("https://play.trucebearer.app", "https://github.com/plainprogrammer/trucebearer")
    end
  end

  context "with everything filled in" do
    it "shows every link with its address" do
      expect(links(:filled)).to include(
        ["https://play.example.org", "Play"],
        ["https://guide.example.org", "Read the guide"],
        ["https://apps.apple.com/app/id0000000000", "Download on the App Store"],
        ["https://play.google.com/store/apps/details?id=app.trucebearer.example", "Get it on Google Play"],
        ["https://github.com/sponsors/example", "Sponsor on GitHub"],
        ["https://example.org/give", "Give once"]
      )
      expect(headings(:filled)).to eq(["Gather round the table.", "Get the app", "Support the project"])
      expect(BuiltSite.for(:filled).page.html).to include("Trucebearer is free and open source.")
      expect(BuiltSite.for(:filled).page.html[/<footer.*<\/footer>/m]).to include('href="https://example.org/source"')
      expect(links(:filled).map(&:first)).not_to include("https://play.trucebearer.app", "https://github.com/plainprogrammer/trucebearer")
    end

    it "makes Play the primary button and the guide the secondary" do
      html = BuiltSite.for(:filled).page.html
      expect(html).to include('<a class="button primary" href="https://play.example.org">Play</a>')
      expect(html).to include('<a class="button secondary" href="https://guide.example.org">Read the guide</a>')
    end
  end

  context "with some entries blank, spaces or half-written" do
    it "shows only the whole ones" do
      texts = links(:partial).map(&:last)
      expect(texts).to include("Download on the App Store", "Give once")
      expect(texts).not_to include("Read the guide", "Get it on Google Play", "No address")
      expect(links(:partial).map(&:first)).not_to include("https://example.org/no-name")
    end
  end

  context "with every optional entry empty, spaces or half-written" do
    it "renders the same page as the shipped data" do
      expect(BuiltSite.for(:blankish).read("index.html")).to eq(BuiltSite.for(:shipped).read("index.html"))
    end
  end

  it "ships only whole https addresses" do
    data = YAML.load_file(SITE_ROOT.join("_data/links.yml"))
    addresses = [data["play"], data["guide"], data["source"], *data.fetch("stores").values, *data.fetch("supporters").map { |s| s["url"] }]
    expect(addresses.compact.reject { |a| a.strip.empty? }).to all(match(%r{\Ahttps://\S+\z}))
    expect(data["play"]).to eq("https://play.trucebearer.app")
  end
end
```

- [ ] **Step 2: Run it.** Expected: fails; the page has no headline or buttons.

- [ ] **Step 3: Write `optional-link.html`** as the Interfaces block says, using the `strip` test from "Checked before this plan was written".

- [ ] **Step 4: Write `index.html`.** In order: the table, the `h1`, the description, the actions (Play as `primary`, the guide as `secondary`), then the two sections, whose links all take the `secondary` class. Build each section's links first with `{% capture %}`, strip the capture, and output the `<section>`, its `<h2>` and the links only when the capture is not empty. That keeps the heading and the rule out when every link in it is blank. The supporter sentence sits under the "Support the project" heading.

- [ ] **Step 5: Run the whole suite.** Expected: passes, including the `words_spec.rb` examples against the filled page.

- [ ] **Step 6: Commit.** "Add the site's headline, buttons and optional links (#228)".

---

### Task 5: The stylesheet: both themes, the font and nothing from outside

**Files:**
- Create: `site/assets/site.css`, `site/assets/fonts/Fraunces.woff2`, `site/assets/fonts/OFL.txt`
- Modify: `site/_layouts/default.html` (link the stylesheet), `site/spec/publishing_spec.rb`
- Test: `site/spec/stylesheet_spec.rb`

**Interfaces:**
- Consumes: the class names from Tasks 2 to 4 (`logo`, `logo-mark`, `logo-wordmark`, `table`, `table-disc`, `seat-line`, `table-center`, `piece`, `power-<name>`, `button`, `primary`, `secondary`, `description`, `disclaimer`, `actions`).
- Produces: these custom properties on `:root`, with the dark values inside one `@media (prefers-color-scheme: dark)` block:

  | Property | Light | Dark |
  |---|---|---|
  | `--ground` | `#eef3f6` | `#16191d` |
  | `--text` | `#22262b` | `#ffffff` |
  | `--quiet` | `#4a5560` | `#a8b5bf` |
  | `--rule` | `#c9d6de` | `#2d343c` |
  | `--action` | `#3d6178` | `#a7c4d4` |
  | `--on-action` | `#ffffff` | `#22262b` |
  | `--disc` | `#eef3f6` | `#a7c4d4` |
  | `--seat-line` | `#c9d6de` | `#4f7a93` |

- [ ] **Step 1: Write the failing tests**

```ruby
# spec/stylesheet_spec.rb
RSpec.describe "the stylesheet and what the pages load" do
  let(:site) { BuiltSite.for(:filled) }
  let(:css) { site.read("assets/site.css") }
  let(:light) { css[/:root\s*\{.*?\}/m] }
  let(:dark) { css[/@media \(prefers-color-scheme: dark\)\s*\{\s*:root\s*\{.*?\}/m] }

  def value(block, property) = block[/#{property}:\s*(#\h{6})/i, 1]

  def luminance(hex)
    hex.delete("#").scan(/../).map { |c| c.hex / 255.0 }
       .map { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
       .zip([0.2126, 0.7152, 0.0722]).sum { |c, w| c * w }
  end

  def contrast(a, b)
    hi, lo = [luminance(a), luminance(b)].sort.reverse
    (hi + 0.05) / (lo + 0.05)
  end

  %i[light dark].each do |theme|
    [%w[--text --ground], %w[--quiet --ground], %w[--action --ground], %w[--on-action --action]].each do |front, back|
      it "keeps #{front} on #{back} at 4.5 to 1 or better in #{theme}" do
        block = send(theme)
        expect(contrast(value(block, front), value(block, back))).to be >= 4.5
      end
    end
  end

  it "colors each power's piece with the app's color" do
    {
      "england" => "#822635", "france" => "#744983", "germany" => "#196666", "italy" => "#866713",
      "austria" => "#586f2a", "russia" => "#994324", "turkey" => "#324e8f"
    }.each do |power, color|
      expect(css).to match(/\.power-#{power}\s*\{\s*color:\s*#{color};?\s*\}/i)
    end
  end

  it "serves Fraunces from the site, with a fallback while it loads" do
    face = css[/@font-face\s*\{.*?\}/m]
    expect(face).to include('url("/assets/fonts/Fraunces.woff2")')
    expect(face).to match(/font-display:\s*swap/)
    expect(css).to match(/font-family:\s*"Fraunces",\s*Georgia,[^;]*serif/)
    expect(site.read("assets/fonts/OFL.txt")).to include("SIL OPEN FONT LICENSE Version 1.1")
  end

  it "sizes text in rem and sets no root size" do
    expect(css).not_to match(/font(-size)?:[^;]*\dpx/)
    expect(css).not_to match(/(^|\})\s*(html|:root)\s*\{[^}]*font-size/m)
  end

  it "lets a button grow with its text" do
    button = css[/\.button\s*\{.*?\}/m]
    expect(button).to match(/min-height:\s*2\.75rem/)
    expect(button).not_to match(/(^|[\s;{])height:|white-space:\s*nowrap/)
  end

  it "moves nothing" do
    expect(css).not_to match(/animation|transition|@keyframes/)
  end

  it "loads nothing from another host" do
    expect(css).not_to match(/@import/)
    expect(css.scan(/url\(\s*["']?([^"')]+)/).flatten).to all(match(%r{\A/[^/]}))
    site.paths.grep(/\.html\z/).each do |path|
      page = site.page(path)
      link_hrefs = page.html.scan(/<link\b[^>]*>/).reject { |tag| tag.include?('rel="canonical"') }
                       .map { |tag| tag[/href="([^"]*)"/, 1] }
      loaded = page.attribute_values("src") + page.attribute_values("srcset") + link_hrefs
      expect(loaded).to all(match(%r{\A/[^/]}))
    end
  end

  it "links the stylesheet from every page" do
    site.paths.grep(/\.html\z/).each do |path|
      expect(site.read(path)).to include('<link rel="stylesheet" href="/assets/site.css">')
    end
  end

  it "has no script, no style element and no style attribute" do
    site.paths.grep(/\.html\z/).each do |path|
      expect(site.read(path)).not_to match(/<script|<style|\sstyle=/i)
    end
  end
end
```

- [ ] **Step 2: Run it.** Expected: fails; `assets/site.css` does not exist.

- [ ] **Step 3: Get the font.** Take the static SemiBold cut made for display sizes, `Fraunces72pt-SemiBold.woff2` (about 42 KB), from `fonts/webfonts/` in the Fraunces project's repository (github.com/undercasetype/Fraunces), and the project's `OFL.txt`. Save the font as `assets/fonts/Fraunces.woff2`, unchanged: no subsetting tool is on the maintainer's machine, and the file is small enough without one. The variable font is not used; it is about 205 KB for one headline. Put the commit it came from and its download address in the pull request description and in `site/README.md`. **(builder's call:** the 72pt optical size, for a headline of about 30 to 36 pixels.**)**

- [ ] **Step 4: Write `site.css`.**
  - The custom properties above, with the light `:root` block first in the file and the dark block after it (the tests read them in that order); `color-scheme: light dark` on `:root`; `body` in the system sans-serif stack that `guide/index.html` uses, on `--ground`.
  - The seven `.power-<name> { color: … }` rules and `.table-center { color: #22262b; }` (Iron in both themes).
  - `.table-disc { fill: var(--disc); }`; `.seat-line { fill: none; stroke: var(--seat-line); stroke-width: 1.5; stroke-dasharray: 2 6; }`.
  - `@font-face` for Fraunces with `font-weight: 600` and `font-display: swap`; `h1` in `"Fraunces", Georgia, "Times New Roman", serif` at weight 600. The `h2`s use the body stack, uppercase and letter-spaced, in `--quiet`. The mockup colors them Steel, which is only about 4.1 to 1 on the light ground, so `--quiet` is used on purpose; name that in the pull request.
  - One centered column: `max-width: 34rem`, side padding `max(1rem, env(safe-area-inset-left))` and the same on the right. The table is `width: 100%; max-width: 22.5rem`, centered. The logo (mark above wordmark, with 0.875rem or more clear around it), headline and description are centered, as in the mockup.
  - `.button`: `display: flex`, centered, `min-height: 2.75rem`, padding so wrapped text keeps room, a 2-pixel border in `--action`. `.primary` fills with `--action` and uses `--on-action`. A `:focus-visible` outline in `--action`, offset from the button.
  - The two optional sections each start with a top border in `--rule`. The footer text is smaller, in `--quiet`, and its links are in `--action`, underlined.
  - Spacing and sizes follow `mockup.html` (A1 and A2); the mockup's pixel sizes become `rem` (divide by 16).

- [ ] **Step 5: Link the stylesheet in the layout, add the three new files to `publishing_spec.rb`, run the whole suite.** Expected: passes.

- [ ] **Step 6: Look at it.** Run `bundle exec jekyll serve` and open the page, then build the `filled` fixture (`bundle exec jekyll serve --config _config.yml,<a file holding "data_dir: spec/fixtures/filled">`) and open that. Check each of these against `mockup.html`, and fix what is off:
  - 390 pixels wide, light and dark (the browser's rendering setting for `prefers-color-scheme`).
  - 1280 pixels wide, light and dark: one centered column.
  - 320 pixels wide with the browser's text size at 200%: nothing is cut off or overlaps, and "Download on the App Store" wraps inside its button.
  - With the font request blocked: the headline shows in Georgia.
  - Keyboard only: Tab reaches every link in order, each with a visible ring.
  Save a screenshot of the shipped page at 390 and at 1280, in light and in dark (four files), and of the filled page at 390 in light and dark (two more) for the pull request.

- [ ] **Step 7: Commit.** "Style the site in light and dark and serve its font (#228)".

---

### Task 6: The 404 page

**Files:**
- Create: `site/404.html`
- Modify: `site/_layouts/default.html` (the canonical link only on the home page), `site/spec/publishing_spec.rb`, `site/spec/words_spec.rb` (add `404.html` to its list)
- Test: `site/spec/not_found_spec.rb`

- [ ] **Step 1: Write the failing test**

```ruby
# spec/not_found_spec.rb
RSpec.describe "the 404 page" do
  let(:page) { BuiltSite.for(:shipped).page("404.html") }

  it "says the page is missing and links home" do
    expect(page.title).to eq("Page not found · Trucebearer")
    expect(page.headings).to eq(["That page isn't here."])
    expect(page.links).to include(["/", "Go to the home page"])
  end

  it "shares the layout" do
    expect(page.html).to include('src="/assets/brand/mark-tile.svg"')
    expect(page.html).to include('<p class="disclaimer">')
  end

  it "keeps the home page's canonical address off itself" do
    expect(page.html).not_to include('rel="canonical"')
  end
end
```

- [ ] **Step 2: Run it.** Expected: fails; no `404.html`.

- [ ] **Step 3: Write `404.html`** with `layout: default`, `title: Page not found`, `permalink: /404.html`, an `h1` and one `secondary` button home. In the layout, output the canonical link and `og:url` only for the home page (`page.url == "/"`). Add `404.html` to `publishing_spec.rb`. The final list there is:

```ruby
%w[
  404.html apple-touch-icon.png assets/brand/mark-tile.svg assets/brand/og-image-1200x630.png
  assets/brand/wordmark-on-dark.svg assets/brand/wordmark.svg assets/fonts/Fraunces.woff2
  assets/fonts/OFL.txt assets/site.css favicon.ico icon.svg index.html
]
```

- [ ] **Step 4: Run the whole suite.** Expected: passes. Look at `/404.html` in both themes.

- [ ] **Step 5: Commit.** "Add the site's 404 page (#228)".

---

### Task 7: The side's documents, and retiring the spec

**Files:**
- Create: `site/AGENTS.md`, `site/CLAUDE.md`, `site/README.md`, `site/docs/page.md`
- Delete: `site/docs/specs/228-home-page/` (the spec, this plan and the mockup)

No test cycle: these are documents. Follow the root `AGENTS.md`, "Specs": present-tense facts, each stated once with its reason, no history, no spec numbers.

- [ ] **Step 1: Write `site/AGENTS.md`** on the pattern of `guide/AGENTS.md`: what the side is; a table of what lives here; "never change another side" and that copies come from `assets/`; how to build and test; the words rule; "a blank link renders nothing"; no script, no style attribute, nothing from another host; a new non-public file goes in `exclude` and a new public file in `publishing_spec.rb`; the license split. `CLAUDE.md` is the one line `@AGENTS.md`.

- [ ] **Step 2: Write `site/README.md`:** install, build, preview, run the specs; how to fill in a link (with the supporter entry's shape); how to refresh a copy when a master in `assets/` changes; where the font came from; and what a host needs (run `bundle exec jekyll build` in `site/`, publish `site/_site/` at the root of `trucebearer.app`, serve `404.html` for missing pages).

- [ ] **Step 3: Write `site/docs/page.md`,** the system document. Fold in the spec's lasting rules: who the page is for and what it leaves to the guide; the order of the page; the table (which piece, which power, which color, and why no tags); the two themes with the token table and why dark has an Ice disc; why the pieces keep the app's colors below 3 to 1; the type rule and why the font is served from the site; the links file and "blank means absent"; why the store links are plain buttons; the copies and the check that keeps them matching.

- [ ] **Step 4: Delete `site/docs/specs/228-home-page/`** and confirm with `grep -rnE "specs/228|#228|spec\.md|mockup" site/ --exclude-dir=vendor --exclude-dir=_site --exclude-dir=.jekyll-cache` that nothing in `site/` still points at it.

- [ ] **Step 5: Run the whole suite and a clean build.** `bundle exec rspec` passes; `bundle exec jekyll build` prints no warning; `git status` shows nothing untracked that should be ignored.

- [ ] **Step 6: Commit.** "Add the site's instructions and system document, and retire its spec (#228)".

- [ ] **Step 7: Open the pull request,** when the maintainer asks for it. It touches `site/` only. Publish the six screenshots to the pull request's own `<PR number>/` folder on `pr-media`, by hand in a temporary worktree (`docs/repository-layout.md`, "Pull request media"), and link them by raw URL. The description names each builder's call from the spec that was kept or changed, the Jekyll and font versions, and the font file's size. It closes #228.
