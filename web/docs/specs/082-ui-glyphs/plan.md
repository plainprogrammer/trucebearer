# Plan 082: The UI glyphs

**Spec:** `web/docs/specs/082-ui-glyphs/spec.md` (v1.1.1, approved at Gate A)
**Plan version:** 1.0.1 (changed after the Opus review: verdict approve with changes, three blocking findings; the changes are listed in the last section)
**Base:** `main` at 3ef8705. The stylesheets stand at 32,248 of 32,768 bytes (`styleguide.css` 3,716 of 6,144).
**Branch:** `web/82-ui-glyphs`
**Created:** 2026-11-29

## Global Constraints

- Web side only. `git diff --name-only main...HEAD` lists only `web/` paths. The root `NOTICE` change is repository Issue #140.
- Test first, RSpec. Each phase writes its specs before its code and runs them red. A spec that earlier code already satisfies is shown able to fail by a scratch edit, reverted before the commit.
- No new dependency, no migration, no JavaScript, no model, no route, no setting. The glyph files are fetched once, by hand, at the pinned tag; nothing fetches anything at run time or build time.
- The Tabler files are never edited. Their SHA-256 values in `SOURCE.txt` are the proof.
- Nothing under `app/`, `lib/`, `config/` or `spec/` may contain the game's name or its three-letter prefix (`spec/styles/words_spec.rb` scans them, SVG comments and `SOURCE.txt` included).
- No file in `app/views` or `app/helpers` other than `icon_helper.rb` may contain the literal text `<svg` (`spec/assets/icons_spec.rb`), comments included. The glyph helper and the style guide never write it.
- Commit messages are plain imperative sentences ending with the `Co-Authored-By:` line the executing session's attribution gives (its own model name). One git operation per shell call. No force-push. `main` comes in by merge. Push and fetch over https with the gh credential helper (pre-approved).
- Run everything from `web/`. Never two test runs at once in this worktree. Do not touch `.env` files, `config/master.key` or `config/credentials*`.
- If the glyph CSS block cannot do its job inside 200 bytes, or the total would pass 32,768, stop and `ask`; do not raise a cap.

## Goal

Fourteen Tabler Icons glyphs (`v3.53.0`, outline set) sit unchanged in `app/assets/images/glyphs/` with their MIT license and a record of their source; `glyph(name, decorative: true, label: nil)` draws one inline; outcome tags (four kinds), seat-state rows and banners show their glyph before their word, each in the one partial it is rendered through; `/styleguide` shows every glyph; `web/NOTICE`, the About page and `docs/design-system.md` credit and describe them; and specs prove each, with the one narrow edit to the live seat-status payload allowlist.

## Gates checked

- **Simplicity:** three parts. The files with their records, one helper (`GlyphHelper`), and the three partials (plus one CSS block and one style guide section). No model, controller, route, or JavaScript.
- **Anti-abstraction:** the glyph-to-file table is one literal hash in the helper. Each partial picks its glyph with a literal lookup of its own (`OutcomeHelper` for the tag's table, a literal hash in the banner partial, a ternary in the seat-state partial). No component class, no registry, no generated CSS per glyph.
- **Integration-first:** Phase 1 writes the first failing spec (the files and their records). The helper's contract (Phase 2) is specified before the partials call it (Phase 3). The seat-status payload allowlist is edited, and seen to fail, before the partial changes.

## Files

| Create or change | Responsibility |
|---|---|
| `app/assets/images/glyphs/<14 files>.svg`, `LICENSE`, `SOURCE.txt` (create) | The copies, Tabler's MIT text, and where each came from with its SHA-256 (D1, D2) |
| `app/helpers/glyph_helper.rb` (create) | `glyph`: the one table of names to files, loaded once; the one way to draw a glyph (D5, D6) |
| `app/helpers/outcome_helper.rb` (change) | `OUTCOME_GLYPHS` and `outcome_glyph(kind)`: the four kinds that have one (D7) |
| `app/views/results/_outcome_tag.html.erb`, `shared/_seat_status.html.erb`, `shared/_banner.html.erb` (change) | The glyph before the word, in the one writer of each component (D7) |
| `app/assets/stylesheets/components.css` (change) | One `.glyph` block (D8) |
| `app/assets/stylesheets/styleguide.css` (change) | Two selectors added to existing rules, so the glyph list has classes of its own (about 20 bytes) |
| `app/helpers/styleguide_helper.rb`, `app/views/styleguide/show.html.erb` (change) | `GLYPH_GROUPS` and the `glyph` section (D9) |
| `app/helpers/about_helper.rb` (change) | The sixth license row (D2) |
| `NOTICE` (change) | The "Glyphs" section, before the closing disclaimer (D2) |
| `docs/design-system.md` (change) | The Glyphs section, three catalog rows, the helper paragraph (AC-6.4) |
| `spec/assets/glyphs_spec.rb` (create) | Story 1 |
| `spec/helpers/glyph_helper_spec.rb` (create) | Story 2 |
| `spec/views/glyph_partials_spec.rb` (create) | Stories 3, 4 and the partial parts of Story 5 |
| `spec/requests/glyph_pages_spec.rb` (create) | `absent` is on no real page (AC-4.3) |
| `spec/models/status_payload_secrecy_spec.rb` (change) | The allowlist edit and its control cases (D10, AC-5.4 to AC-5.6) |
| `spec/docs/license_map_spec.rb`, `spec/requests/about_spec.rb` (change) | Six rows, the MIT strings (AC-6.2) |
| `spec/docs/glyph_notice_spec.rb` (create) | AC-6.1 and AC-6.4 |
| `spec/requests/styleguide_spec.rb` (change) | `glyph` joins the section list; every glyph is shown (AC-7.1, AC-7.2) |
| `spec/styles/stylesheet_rules_spec.rb` (change) | The glyph block's size and properties (AC-7.4) |
| `spec/system/glyph_layout_spec.rb` (create) | Size, height, stroke colour, no sideways scroll in a real browser (AC-7.5, AC-7.6) |

## Phase 0: Baseline

Not a commit. Before any edit, run `bundle exec rspec` once and record the example count and failures (the last full run on `main` was 1,218 examples, 0 failures; other pull requests may have added some). Record `wc -c app/assets/stylesheets/*.css` (32,248 total). Every later total is compared with this.

**Verify:** the baseline is green. If it is not, stop and report which spec fails on `main`.

## Phase 1: The files and their records

**Implements:** D1, D2, FR-1. **Satisfies:** AC-1.1 to AC-1.6.
**Files:** `spec/assets/glyphs_spec.rb`, `app/assets/images/glyphs/*`.

**Test first.** `spec/assets/glyphs_spec.rb` (plain `spec_helper`, no Rails, like `icons_spec.rb`):

```ruby
require "spec_helper"
require "digest"
require "nokogiri"

# Spec 082 Story 1: the glyph files are unchanged copies of one pinned Tabler release, with its license and a record of each file's source.
RSpec.describe "The glyph files (spec 082 Story 1)" do
  folder = File.expand_path("../../app/assets/images/glyphs", __dir__)
  svgs = %w[check arrow-bounce scissors door-exit circle-check circle-dashed user-off info-circle alert-triangle
            alert-octagon arrow-left chevron-right crown history].map { |name| "#{name}.svg" }
  source_path = File.join(folder, "SOURCE.txt")
  source = File.exist?(source_path) ? File.read(source_path) : ""
  # Each record line: the SHA-256, the path in the Tabler repository, and the file here, separated by two spaces.
  records = source.lines.filter_map { |line| line.chomp.split("  ", 3) if line.match?(/\A\h{64}  /) }

  it "holds the fourteen files, LICENSE and SOURCE.txt, and nothing else (AC-1.1)" do
    expect(Dir.exist?(folder)).to be(true)
    expect(Dir.children(folder).sort).to eq((svgs + %w[LICENSE SOURCE.txt]).sort)
  end

  it "names the repository, the tag and the commit, and one record for each file and LICENSE (AC-1.2)" do
    expect(source).to include("https://github.com/tabler/tabler-icons", "v3.53.0", "999041dfbde45ad28e6da8af9d96b492461ffb59")
    expect(records.map(&:last).sort).to eq((svgs + %w[LICENSE]).sort)
    records.each do |_sha, path, file|
      expect(path).to eq(file == "LICENSE" ? "LICENSE" : "icons/outline/#{file}")
    end
  end

  it "keeps every file equal to its recorded SHA-256 (AC-1.3)" do
    expect(records).not_to be_empty
    records.each do |sha, _path, file|
      expect(Digest::SHA256.file(File.join(folder, file)).hexdigest).to eq(sha), "#{file} differs from its record"
    end
  end

  it "ships Tabler's MIT license (AC-1.4)" do
    license = File.read(File.join(folder, "LICENSE"))
    expect(license).to include("MIT License", "Copyright (c) 2020-2026 Paweł Kuna", "Permission is hereby granted")
  end

  svgs.each do |file|
    it "keeps #{file} a plain stroked drawing: currentColor, no fill, 24 by 24, nothing active (AC-1.5)" do
      doc = Nokogiri::XML(File.read(File.join(folder, file)))
      root = doc.root
      expect(root.name).to eq("svg")
      expect([ root["stroke"], root["fill"], root["viewBox"] ]).to eq([ "currentColor", "none", "0 0 24 24" ])
      expect(doc.xpath("//*[local-name()='script']")).to be_empty
      expect(doc.xpath("//@*").map(&:name) & %w[href style id]).to be_empty
    end
  end
end
```

Run `bundle exec rspec spec/assets/glyphs_spec.rb`: red (the folder does not exist).

**Code.** Fetch from the pinned tag over https (approved), unchanged, and write the record:

```sh
tag=v3.53.0; base="https://raw.githubusercontent.com/tabler/tabler-icons/$tag"; dest=app/assets/images/glyphs
mkdir -p "$dest"
for name in check arrow-bounce scissors door-exit circle-check circle-dashed user-off info-circle alert-triangle alert-octagon arrow-left chevron-right crown history; do
  curl -fsSL -o "$dest/$name.svg" "$base/icons/outline/$name.svg"
done
curl -fsSL -o "$dest/LICENSE" "$base/LICENSE"
{
  printf 'Tabler Icons, https://github.com/tabler/tabler-icons\nRelease %s, commit 999041dfbde45ad28e6da8af9d96b492461ffb59\nLicense: MIT, in LICENSE (Copyright (c) 2020-2026 Paweł Kuna)\n' "$tag"
  printf 'Unchanged copies of the icons/outline/ files named below. Each line: SHA-256, path in the Tabler repository, file here.\n\n'
  for name in check arrow-bounce scissors door-exit circle-check circle-dashed user-off info-circle alert-triangle alert-octagon arrow-left chevron-right crown history; do
    printf '%s  icons/outline/%s.svg  %s.svg\n' "$(shasum -a 256 "$dest/$name.svg" | cut -d' ' -f1)" "$name" "$name"
  done
  printf '%s  LICENSE  LICENSE\n' "$(shasum -a 256 "$dest/LICENSE" | cut -d' ' -f1)"
} > "$dest/SOURCE.txt"
```

Before the commit, check the copies against the tag by a second route: `gh api 'repos/tabler/tabler-icons/contents/icons/outline/check.svg?ref=v3.53.0' --jq .sha` (quoted: zsh treats `?` as a glob) gives the git blob SHA-1; `git hash-object app/assets/images/glyphs/check.svg` must equal it, for all fifteen files. Then show the SHA-256 spec able to fail: append a space to `check.svg`, see AC-1.3 fail, restore the file with `git checkout`.

**Verify:** `bundle exec rspec spec/assets/glyphs_spec.rb spec/assets/icons_spec.rb spec/styles/words_spec.rb` passes (18 examples in the first file: four, and one for each of the fourteen files). Commit "Copy the fourteen Tabler glyphs, their license and a record of their source".

## Phase 2: The helper

**Implements:** D4, D5, D6, FR-2. **Satisfies:** AC-2.1 to AC-2.9.
**Files:** `spec/helpers/glyph_helper_spec.rb`, `app/helpers/glyph_helper.rb`.

**Test first.** `spec/helpers/glyph_helper_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe GlyphHelper, type: :helper do
  names = %w[succeeded bounced cut dislodged submitted not_submitted absent info warning error back chevron host history]

  def svg_of(html) = Nokogiri::HTML5.fragment(html).at_css("svg")

  describe "#glyph" do
    names.each do |name|
      [ name.to_sym, name ].each do |given|
        it "draws #{given.inspect} as one decorative inline svg (AC-2.1)" do
          fragment = Nokogiri::HTML5.fragment(helper.glyph(given))
          svg = fragment.at_css("svg")

          expect(fragment.children.size).to eq(1)
          expect(svg["class"].split).to include("glyph", "glyph--#{name.tr('_', '-')}")
          expect(svg["aria-hidden"]).to eq("true")
          expect(svg["role"]).to be_nil
          expect(svg["aria-label"]).to be_nil
        end
      end
    end

    it "is decorative by default and says so when asked (AC-2.1)" do
      expect(helper.glyph(:info)).to eq(helper.glyph(:info, decorative: true))
    end

    [ "unknown", "check", "", nil, :nope, 3 ].each do |bad|
      it "raises ArgumentError for #{bad.inspect} (AC-2.2)" do
        expect { helper.glyph(bad) }.to raise_error(ArgumentError, /\Aunknown glyph/)
      end
    end

    it "gives a glyph that is not decorative a role and its label (AC-2.3)" do
      svg = svg_of(helper.glyph(:info, decorative: false, label: "Information"))

      expect(svg["role"]).to eq("img")
      expect(svg["aria-label"]).to eq("Information")
      expect(svg["aria-hidden"]).to be_nil
    end

    [ {}, { label: nil }, { label: "" }, { label: "  " } ].each do |extra|
      it "raises ArgumentError for decorative: false with #{extra.inspect} (AC-2.4)" do
        expect { helper.glyph(:info, decorative: false, **extra) }.to raise_error(ArgumentError)
      end
    end

    it "raises ArgumentError for a label on a decorative glyph (AC-2.5)" do
      expect { helper.glyph(:info, label: "Information") }.to raise_error(ArgumentError)
      expect { helper.glyph(:info, decorative: true, label: "Information") }.to raise_error(ArgumentError)
    end

    it "escapes a label, so it is never markup (AC-2.6)" do
      html = helper.glyph(:info, decorative: false, label: %(<b>"&))
      fragment = Nokogiri::HTML5.fragment(html)

      expect(fragment.children.size).to eq(1)
      expect(fragment.at_css("b")).to be_nil
      expect(fragment.at_css("svg")["aria-label"]).to eq(%(<b>"&))
      expect(html).not_to include("<b>")
    end

    names.each do |name|
      it "leaves no comment, text, id, title, image or url() in #{name} (AC-2.7)" do
        html = helper.glyph(name)
        doc = Nokogiri::XML(html)

        expect(doc.xpath("//comment()")).to be_empty
        expect(doc.xpath("//text()")).to be_empty # not even whitespace
        expect(doc.xpath("//@id")).to be_empty
        expect(doc.xpath("//*[local-name()='title']")).to be_empty
        expect(html).not_to include("<img")
        expect(html).not_to include("url(")
      end
    end

    it "writes no self-closing tag, so the markup is the same text after an HTML parse and write (spec 082 D5; the seat list's helper spec compares them)" do
      names.each do |name|
        html = helper.glyph(name)

        expect(html).not_to include("/>")
        expect(Nokogiri::HTML5.fragment(html).to_html).to eq(html)
      end
    end

    it "reads no file when it draws (AC-2.8)" do
      helper # the view is set up before the stubs, which would catch its own reads
      allow(File).to receive(:read).and_raise("read per call")
      allow(File).to receive(:open).and_raise("open per call")
      allow(File).to receive(:binread).and_raise("binread per call")
      allow_any_instance_of(Pathname).to receive(:read).and_raise("read per call")

      names.each { |name| expect { helper.glyph(name) }.not_to raise_error }
    end
  end
end
```

Run: red (`GlyphHelper` is undefined).

**Code.** `app/helpers/glyph_helper.rb`:

```ruby
# The only way to draw a glyph from the interface set (spec 082): fourteen Tabler Icons drawings (MIT), copied unchanged into
# app/assets/images/glyphs/ (see SOURCE.txt there). The game's own icons are never taken from a set; unit_icon and
# supply_center_icon draw those. The files are read once, when this module loads, as IconHelper reads its drawings.
module GlyphHelper
  GLYPH_DIR = Rails.root.join("app/assets/images/glyphs").freeze
  # Glyph name => the Tabler file it is drawn from (icons/outline/<file>.svg at the release in SOURCE.txt).
  GLYPH_FILES = {
    "succeeded" => "check", "bounced" => "arrow-bounce", "cut" => "scissors", "dislodged" => "door-exit",
    "submitted" => "circle-check", "not_submitted" => "circle-dashed", "absent" => "user-off",
    "info" => "info-circle", "warning" => "alert-triangle", "error" => "alert-octagon",
    "back" => "arrow-left", "chevron" => "chevron-right", "host" => "crown", "history" => "history"
  }.freeze
  GLYPH_SOURCES = GLYPH_FILES.transform_values { |file| GLYPH_DIR.join("#{file}.svg").read.freeze }.freeze

  # A symbol or a string. Decorative (the default) hides the drawing from assistive technology: it sits beside its word.
  # decorative: false needs a label, and a label needs decorative: false. Nothing falls back: a wrong name or a wrong
  # combination is a coding error.
  def glyph(name, decorative: true, label: nil)
    key = name.to_s
    raise ArgumentError, "unknown glyph: #{name.inspect}" unless GLYPH_FILES.key?(key)
    if decorative
      raise ArgumentError, "a decorative glyph takes no label: #{label.inspect}" unless label.nil?
    elsif !(label.is_a?(String) && !label.strip.empty?)
      raise ArgumentError, "a glyph that is not decorative needs a label: #{label.inspect}"
    end

    svg = Nokogiri::XML(GLYPH_SOURCES.fetch(key)).root # the root drops the file's leading comment
    svg.xpath(".//text()[normalize-space(.) = '']").each(&:remove) # no text node at all, so a word beside it keeps its text
    svg["class"] = "glyph glyph--#{key.tr('_', '-')}"
    if decorative
      svg["aria-hidden"] = "true"
    else
      svg["role"] = "img"
      svg["aria-label"] = label
    end
    # NO_EMPTY_TAGS writes <path ...></path>, as an HTML parser writes it back, so the markup is the same text before and after an HTML parse.
    svg.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML | Nokogiri::XML::Node::SaveOptions::NO_EMPTY_TAGS).html_safe # the attribute is escaped on output, so a label is never markup
  end
end
```

`glyph(3)`: `3.to_s` is "3", not a key: raises. `glyph(nil)`: `nil.to_s` is "", raises with `nil`.

**Verify:** `bundle exec rspec spec/helpers/glyph_helper_spec.rb spec/assets` passes; `bundle exec rubocop app/helpers/glyph_helper.rb spec/helpers/glyph_helper_spec.rb` is clean. If a decorative render still has a text node or a self-closing tag (Nokogiri keeps `\n` before the closing tag), the AC-2.7 spec fails and the fix is in this phase, before any partial calls it. Commit "Add the glyph helper".

## Phase 3: The components, and the one allowlist

**Implements:** D7, D10, FR-3. **Satisfies:** AC-3.1 to AC-3.5, AC-4.1 to AC-4.7, AC-5.1 to AC-5.6.
**Files:** `spec/models/status_payload_secrecy_spec.rb`, `spec/views/glyph_partials_spec.rb`, `spec/requests/glyph_pages_spec.rb`, `app/helpers/outcome_helper.rb`, the three partials.

**Test first, in this order.**

1. **The allowlist edit** (`spec/models/status_payload_secrecy_spec.rb`), seen red before any partial changes. Add above `violations`:

```ruby
  # Spec 082 D10: the one thing a state span may hold besides its word is the glyph for that word, byte for byte as the helper draws it.
  def glyph_by_word = { "Submitted" => ApplicationController.helpers.glyph(:submitted), "Not submitted" => ApplicationController.helpers.glyph(:not_submitted) }
  def glyph_for(word) = glyph_by_word.fetch(word)
```

and in `violations`: compare in the raw string before parsing, replace the state check, and check digits with the glyphs removed. After `return found unless found.empty?` add:

```ruby
    payload.scan(%r{<span class="seat-status__state">(.*?)</span>}m).flatten.each do |inner|
      found << "state span is not a glyph and its word" unless glyph_by_word.any? { |word, svg| inner == "#{svg}#{word}" }
    end
```

and change the state check to

```ruby
      found << "state" unless state.name == "span" && state["class"] == "seat-status__state" && state.attributes.keys == [ "class" ] &&
                              [ "Submitted", "Not submitted" ].include?(state.text) && state.element_children.map(&:name) == [ "svg" ]
```

and the digit check in the AC-3.4 example (`expect(payload).not_to match(/\d/)`) becomes `expect(glyph_by_word.values.reduce(payload) { |text, svg| text.gsub(svg, "") }).not_to match(/\d/)`. The control example gains three leaks (the glyph for the wrong word, a second child, a glyph that differs by a byte):

```ruby
      "the glyph of the other word" => good.sub(glyph_for("Not submitted"), glyph_for("Submitted")),
      "a second child in the state span" => good.sub(%r{(<span class="seat-status__state">.*?)</span>}m) { "#{$1}<i></i></span>" },
      "a glyph that differs by a byte" => good.sub(glyph_for("Not submitted"), glyph_for("Not submitted").sub('stroke-width="2"', 'stroke-width="3"'))
```

Run `bundle exec rspec spec/models/status_payload_secrecy_spec.rb`: red (the real payload has no glyph yet, so "state span is not a glyph and its word" is reported, and the control `good` is not clean).

2. **The partials** (`spec/views/glyph_partials_spec.rb`, `type: :view`). It renders each partial and reads the result:

```ruby
require "rails_helper"

# Spec 082 Stories 3 to 5: the glyph before the word, in the one writer of each component, adding no text and no input.
RSpec.describe "Glyphs in the partials", type: :view do
  def drawn(partial, **locals) = Nokogiri::HTML5.fragment(render(partial: partial, locals: locals))
  def glyph_of(node) = node.element_children.first

  describe "results/_outcome_tag" do
    { "succeeded" => "Succeeded", "bounced" => "Bounced", "cut" => "Support cut", "dislodged" => "Dislodged" }.each do |kind, word|
      it "puts the #{kind} glyph before #{word.inspect}, with nothing between (AC-3.1, AC-3.3)" do
        tag = drawn("results/outcome_tag", kind: kind).at_css(".outcome-tag")

        expect(tag.children.map(&:name)).to eq([ "svg", "text" ])
        expect(glyph_of(tag)["class"].split).to include("glyph--#{kind}")
        expect(glyph_of(tag)["aria-hidden"]).to eq("true")
        expect(tag.text).to eq(word)
      end
    end

    %w[no_route held given unmatched disrupted void].each do |kind|
      it "shows #{kind} as its word alone (AC-3.2)" do
        tag = drawn("results/outcome_tag", kind: kind).at_css(".outcome-tag")

        expect(tag.element_children).to be_empty
        expect(tag.text).to eq(OutcomeHelper::OUTCOME_WORDS.fetch(kind))
      end
    end

    it "draws the same markup for the same kind every time (AC-5.1)" do
      expect(render(partial: "results/outcome_tag", locals: { kind: "bounced" })).to eq(render(partial: "results/outcome_tag", locals: { kind: "bounced" }))
    end
  end

  describe "shared/_seat_status" do
    let(:statuses) do
      %w[austria england france germany italy russia turkey].map { |power| Phase::Status.new(power: power, submitted: %w[england france].include?(power)) }
    end
    let(:rows) { drawn("shared/seat_status", statuses: statuses).css("li.seat-status__row") }

    it "puts the glyph of the state before its word, inside .seat-status__state (AC-4.1)" do
      rows.each do |row|
        submitted = %w[england france].include?(row["data-power"])
        state = row.at_css(".seat-status__state")

        expect(row.element_children.size).to eq(2) # the badge and the state, as before
        expect(state.children.map(&:name)).to eq([ "svg", "text" ])
        expect(state.element_children.first["class"].split).to include(submitted ? "glyph--submitted" : "glyph--not-submitted")
        expect(state.text).to eq(submitted ? "Submitted" : "Not submitted")
      end
    end

    it "draws, byte for byte, the glyph the helper draws for the state, whatever else differs (AC-5.2)" do
      html = render(partial: "shared/seat_status", locals: { statuses: statuses })

      expect(html.scan(ApplicationController.helpers.glyph(:submitted)).size).to eq(2)
      expect(html.scan(ApplicationController.helpers.glyph(:not_submitted)).size).to eq(5)
    end

    it "never draws the absent glyph (AC-4.3)" do
      expect(render(partial: "shared/seat_status", locals: { statuses: statuses })).not_to include("glyph--absent")
    end
  end

  describe "shared/_banner" do
    { "info" => [ "info", "status", "" ], "warning" => [ "warning", "alert", "Warning: " ], "danger" => [ "error", "alert", "Error: " ] }.each do |kind, (glyph, role, lead)|
      it "puts the #{glyph} glyph before the words of a #{kind} banner and keeps its role and lead word (AC-4.4, AC-4.5)" do
        banner = drawn("shared/banner", kind: kind, text: "One sentence.", marker: "sample").at_css("p.banner")

        expect(banner["class"]).to eq("banner banner--#{kind}")
        expect(banner["role"]).to eq(role)
        expect(banner.key?("data-sample")).to be(true)
        expect(banner.children.map(&:name)).to eq([ "svg", "text" ])
        expect(glyph_of(banner)["class"].split).to include("glyph--#{glyph}")
        expect(banner.text).to eq("#{lead}One sentence.")
      end
    end

    it "raises for a kind it has no glyph for (AC-4.6)" do
      expect { render(partial: "shared/banner", locals: { kind: "notice", text: "x" }) }.to raise_error(ActionView::Template::Error, /notice/)
    end
  end

  describe "results/_row" do
    it "draws the Dislodged glyph, then the result's own glyph, in the existing order (AC-3.5)" do
      order = { "format" => 1, "type" => "move", "power" => "england", "at" => "lvp", "destination" => { "province" => "yor", "coast" => nil } }
      row = PhaseResults::Row.new(order: order, power: "england", province: "lvp", unit: PhaseResults::UnitRef.new(type: :army),
                                  result: "bounced", submitted: true, dislodged: true)
      tags = drawn("results/row", row: row).css(".outcome-tag")

      expect(tags.map(&:text)).to eq([ "Dislodged", "Bounced" ])
      expect(tags.map { |tag| glyph_of(tag)["class"].split.last }).to eq([ "glyph--dislodged", "glyph--bounced" ])
    end
  end

  it "calls glyph with absent nowhere outside the style guide's views (AC-4.3)" do
    files = Dir.glob(Rails.root.join("{app,lib,config}/**/*.{erb,rb}")).reject { |path| path.include?("app/views/styleguide/") }
    hits = files.select { |path| File.read(path).match?(/glyph\(\s*:?["']?absent/) }

    expect(hits).to be_empty, hits.join(", ")
  end
end
```

Run: red for the tag, state and banner examples (no glyph yet); the six word-alone examples and the raise-for-unknown-kind example may already pass for the tag but the banner raise is red.

3. **`spec/requests/glyph_pages_spec.rb`**: `absent` is on no page the secrecy sweep requests except the style guide (AC-4.3's page clause), the seat list's glyphs are on the real pages, and a banner written through the layout's flash carries its glyph (AC-4.7). The sweep loop is modelled on `spec/requests/footer_spec.rb`; the flash flow is the one `spec/requests/components_spec.rb` ("the banner in the layout") already uses:

```ruby
require "rails_helper"
require_relative "../support/secrecy_routes"

# Spec 082 AC-4.3, AC-4.7: no swept page but the style guide draws the absent glyph, and a banner written through the layout's flash carries its glyph.
RSpec.describe "Glyphs on the pages", type: :request do
  around { |example| with_passphrase { example.run } }

  let!(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }

  it "draws no absent glyph on any page the invariance sweep requests, the style guide excepted (AC-4.3)" do
    context = SecrecyRoutes::Context.new(id: id, code: game.join_code, host_token: created.host_token, france_token: "unused")
    checked = 0

    SecrecyRoutes.sweeps(context).each do |label, sweep|
      next if sweep[:path] == "/styleguide"

      created.session.get sweep[:path]
      expect(created.session.response.body).not_to include("glyph--absent"), "#{label} #{sweep[:path]}"
      checked += 1
    end

    expect(checked).to be >= 12
  end

  it "draws the style guide's absent glyph there, and only there (AC-7.1)" do
    get "/styleguide"

    expect(response.body).to include("glyph--absent")
  end

  it "shows the seat list's glyphs on the seat page and the host page (AC-4.1)" do
    [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
      created.session.get path
      page = Nokogiri::HTML5(created.session.response.body)

      expect(page.css("#seat-status .seat-status__state svg.glyph").size).to eq(7), path
    end
  end

  it "draws a banner that a redirect put in the flash with its glyph (AC-4.7)" do
    phase = game.current_phase
    phase.update_columns(adjudication: RulesEngine.adjudicate(RulesEngine.starting_position, []), revealed_at: Time.current)
    game.phases.create!(number: 2, position: RulesEngine.starting_position)

    created.session.get "/games/#{id}/host/phases/1/reveal"
    created.session.follow_redirect!
    banner = Nokogiri::HTML5(created.session.response.body).at_css(".banner--info")

    expect(banner).not_to be_nil
    expect(banner.element_children.first["class"].split).to include("glyph", "glyph--info")
    expect(banner.text).to eq("That phase was already revealed.")
  end
end
```

**Code.**

`app/helpers/outcome_helper.rb`, after `OUTCOME_WORDS`:

```ruby
  # Only these four have a glyph (spec 082 D7); the others stay words alone.
  OUTCOME_GLYPHS = { "succeeded" => :succeeded, "bounced" => :bounced, "cut" => :cut, "dislodged" => :dislodged }.freeze

  def outcome_glyph(kind) = OUTCOME_GLYPHS[kind.to_s]
```

`app/views/results/_outcome_tag.html.erb` (the comment line is kept):

```erb
<% glyph_name = outcome_glyph(kind) -%>
<span class="outcome-tag outcome-tag--<%= kind %> mono"><%= glyph(glyph_name) if glyph_name %><%= outcome_words(kind) %></span>
```

`app/views/shared/_seat_status.html.erb` (the comment line is kept):

```erb
<% statuses.each do |status| -%>
  <% word, glyph_name = status.submitted ? [ "Submitted", :submitted ] : [ "Not submitted", :not_submitted ] -%>
  <li class="seat-status__row" data-power="<%= status.power %>"><%= power_badge(status.power) %> <span class="seat-status__state"><%= glyph(glyph_name) %><%= word %></span></li>
<% end -%>
```

`app/views/shared/_banner.html.erb`: update its first comment to say the glyph is written here, and:

```erb
<% lead = { "warning" => "Warning: ", "danger" => "Error: " }.fetch(kind.to_s, "") %>
<% glyph_name = { "info" => :info, "warning" => :warning, "danger" => :error }.fetch(kind.to_s) -%>
<p class="banner banner--<%= kind %>" role="<%= kind.to_s == "info" ? "status" : "alert" %>"<%= " data-#{marker}".html_safe if local_assigns[:marker] %>><%= glyph(glyph_name) %><%= lead %><%= text %></p>
```

(ERB whitespace: the opening `<%`/`-%>` lines produce no output between the tag's `>` and the glyph, because the glyph and the word are written inside the one element on one line.)

**Verify, in this order.** `bundle exec rspec spec/views/glyph_partials_spec.rb spec/requests/glyph_pages_spec.rb spec/models/status_payload_secrecy_spec.rb` passes. Then the existing specs that read these partials, **unedited**: `bundle exec rspec spec/helpers/seat_status_helper_spec.rb spec/views/results_partials_spec.rb spec/requests/components_spec.rb spec/requests/order_secrecy_spec.rb spec/requests/results_spec.rb spec/requests/real_results_spec.rb spec/models/seat_status_broadcast_spec.rb spec/requests/seat_status_pages_spec.rb spec/channels spec/requests/reveal_post_spec.rb spec/requests/orders_spec.rb spec/requests/phase_pages_spec.rb spec/requests/step_in*_spec.rb spec/assets/icons_spec.rb spec/styles/words_spec.rb`. All pass with no edit (AC-3.3, AC-4.5, AC-5.4); the seat list's helper spec, which compares the helper's rows with the stream partial's after an HTML parse, passes only because the glyph helper writes no self-closing tag (Phase 2). `git diff --stat spec/` lists only the files of the table. If any one fails because the glyph added text or an element, fix the code, never the assertion; the one exception is the allowlist spec above. Commit "Show a glyph before the word of outcome tags, seat states and banners".

## Phase 4: The stylesheet, the style guide and the browser check

**Implements:** D8, D9, FR-5. **Satisfies:** AC-7.1 to AC-7.7.
**Files:** `spec/styles/stylesheet_rules_spec.rb`, `spec/requests/styleguide_spec.rb`, `spec/system/glyph_layout_spec.rb`, `app/assets/stylesheets/components.css`, `app/helpers/styleguide_helper.rb`, `app/views/styleguide/show.html.erb`.

**Test first.**

`spec/styles/stylesheet_rules_spec.rb`, beside the game card's check:

```ruby
  it "keeps the glyph block within 200 bytes and to its four properties (spec 082 AC-7.4)" do
    css = File.read(File.join(Stylesheets::DIR, "components.css")) # the raw file, as the game card's check reads it
    block = css[/^  \/\* ---- Glyph \(#82\)[^\n]* ---- \*\/.*?(?=\n  \/\* ----|\n\}|\z)/m].to_s

    expect(block).not_to be_empty
    expect(block.bytesize).to be <= 200
    declarations = block.scan(/^\s+([a-z-]+):\s*([^;]+);/)
    expect(declarations.map(&:first)).to eq(%w[width height margin-inline-end vertical-align])
    expect(declarations.map(&:last)).to eq(%w[1em 1em 0.25em -0.125em])
  end
```

`spec/requests/styleguide_spec.rb`: `glyph` joins the `components` list, and a new example:

```ruby
    it "shows every glyph, grouped, with its Tabler file (spec 082 AC-7.1, AC-7.2)" do
      section = page.at_css("section[data-component=glyph]")
      names = GlyphHelper::GLYPH_FILES.keys

      expect(section.css("svg.glyph").map { |svg| svg["class"].split.last }).to include(*names.map { |n| "glyph--#{n.tr('_', '-')}" })
      expect(section.css("li").map(&:text).join(" ")).to include(*GlyphHelper::GLYPH_FILES.values.map { |file| "#{file}.svg" })
      expect(section.css("ul.seat-status")).to be_empty # the three components are not drawn again here
      expect(page.css("[id]").map { |node| node["id"] }.tally.values.max).to eq(1)
      expect(page.css("section[data-component=banner] .banner svg.glyph").size).to eq(3)
      expect(page.css("section[data-component=seat-status] .seat-status__state svg.glyph").size).to eq(21)
      expect(page.css("section[data-component=results] .outcome-tag svg.glyph")).not_to be_empty
    end
```

`spec/system/glyph_layout_spec.rb` (`type: :system`, `with_viewport` from `spec/support/system.rb`). A tag's height is compared only among tags that are alone in their row: `.result-row__tags` is a flex container whose items stretch, so a tag beside a taller one would borrow its height. The player group and the reading group are compared separately:

```ruby
require "rails_helper"

# Spec 082 AC-7.5, AC-7.6: a glyph is as big as its text, adds no height to a tag, takes its text's colour, and causes no sideways scroll.
RSpec.describe "Glyph layout", type: :system do
  [ 360, 768 ].each do |width|
    it "sizes, aligns and colours the glyphs of the outcome tags at #{width} pixels wide" do
      with_viewport(width) do
        visit "/styleguide"
        measured = evaluate_script(<<~JS)
          (() => {
            const box = (el) => { const r = el.getBoundingClientRect(); return { width: r.width, height: r.height }; };
            const read = (tag) => {
              const svg = tag.querySelector("svg.glyph");
              return { word: tag.textContent, height: box(tag).height, fontSize: parseFloat(getComputedStyle(tag).fontSize),
                       glyph: svg && box(svg), stroke: svg && getComputedStyle(svg).stroke, color: getComputedStyle(tag).color };
            };
            const alone = (selector) => Array.from(document.querySelectorAll(selector + " .result-row__tags"))
              .filter((tags) => tags.querySelectorAll(".outcome-tag").length === 1).map((tags) => read(tags.querySelector(".outcome-tag")));
            return {
              scroll: document.documentElement.scrollWidth - window.innerWidth,
              all: Array.from(document.querySelectorAll("section[data-component=results] .outcome-tag")).map(read),
              player: alone("section[data-component=results] .result-group:not(.result-group--reading)"),
              reading: alone("section[data-component=results] .result-group--reading")
            };
          })()
        JS

        expect(measured["scroll"]).to be <= 0
        expect(measured["all"].select { |tag| tag["glyph"] }.map { |tag| tag["word"] }).to include("Succeeded", "Bounced", "Support cut", "Dislodged")
        measured["all"].select { |tag| tag["glyph"] }.each do |tag|
          expect(tag["glyph"]["width"]).to be_within(1).of(tag["fontSize"])
          expect(tag["glyph"]["height"]).to be_within(1).of(tag["fontSize"])
          expect(tag["stroke"]).to eq(tag["color"]) # AC-7.6: the stroke is the text colour, danger for Dislodged
        end
        %w[player reading].each do |group|
          with_glyph, without = measured[group].partition { |tag| tag["glyph"] }
          expect(with_glyph).not_to be_empty, "no #{group} row with a single glyph tag"
          expect(without).not_to be_empty, "no #{group} row with a single word-only tag"
          expect(with_glyph.map { |tag| tag["height"] }.max).to be_within(1).of(without.map { |tag| tag["height"] }.max)
        end
      end
    end
  end
end
```

If the style guide's sample has no single-tag row of one of the four kinds in a group, the plan adds one to the sample rather than weakening the check.

Run all three: red (no `.glyph` rule, no section).

**Code.**

`components.css`, after the `.supply-center-icon--turkey` line and before the "Mono text" block:

```css
  /* ---- Glyph (#82): inline drawing, the size of its text ---- */
  .glyph {
    width: 1em;
    height: 1em;
    margin-inline-end: 0.25em;
    vertical-align: -0.125em;
  }

```

Measure: `wc -c app/assets/stylesheets/*.css` totals at most 32,768 (expected about 32,450) and the block is at most 200 bytes (expected about 175). If the browser spec shows the tag taller with a glyph, or the glyph too thin to read, change the numbers inside the same block and the same cap; if that cannot work, stop and `ask`.

`app/assets/stylesheets/styleguide.css`: the glyph list gets classes of its own, because `spec/requests/styleguide_spec.rb` ("shows each owner and the unowned look") counts every `.sg-supply__name` and `.sg-supply__item`. Add one selector to each of two existing rules:

```css
  .sg-units,
  .sg-supply,
  .sg-glyphs { margin: 0; padding: 0; list-style: none; }

  .sg-unit,
  .sg-supply__item,
  .sg-glyph { display: flex; flex-wrap: wrap; align-items: center; gap: var(--space-3); padding: var(--space-2) var(--space-3); }
```

(about 20 bytes; `styleguide.css` stays far under its 6,144.)

`app/helpers/styleguide_helper.rb`, with the other constants:

```ruby
  # The glyph section's groups, in the order the design system names them (spec 082 D9); the file is read from the helper's own table.
  GLYPH_GROUPS = {
    "Outcome" => %w[succeeded bounced cut dislodged], "Seat state" => %w[submitted not_submitted absent],
    "Banner" => %w[info warning error], "Chrome" => %w[back chevron host history]
  }.freeze
```

`app/views/styleguide/show.html.erb`, a new section after the supply-center section and before "Mono text":

```erb
  <section data-component="glyph" class="stack" aria-labelledby="sg-glyph">
    <h2 id="sg-glyph">Glyphs</h2>
    <p>Fourteen small drawings from Tabler Icons (MIT). A glyph sits before its word and never replaces it; it takes the colour of its text. The outcome tags, the seat list and the banners below show them in use. "Absent" is drawn by no page yet.</p>
    <ul class="sg-glyphs">
      <% StyleguideHelper::GLYPH_GROUPS.each do |group, names| %>
        <% names.each do |name| %>
          <li class="sg-glyph"><%= glyph(name) %><span><%= group %>: <%= name.tr("_", " ") %> (<%= GlyphHelper::GLYPH_FILES.fetch(name) %>.svg)</span></li>
        <% end %>
      <% end %>
    </ul>
    <p class="sg-bg-ice-pale">On <code>ice-pale</code>: <% GlyphHelper::GLYPH_FILES.each_key do |name| %><%= glyph(name) %><% end %></p>
  </section>
```

(The gap between glyphs on the `ice-pale` line is the glyph's own margin.)

**Verify:** `bundle exec rspec spec/styles spec/requests/styleguide_spec.rb spec/system/glyph_layout_spec.rb spec/system/styleguide_layout_spec.rb spec/system/icons_spec.rb` passes, and `wc -c app/assets/stylesheets/*.css` is at most 32,768 with `styleguide.css` at most 3,800 (it stands at 3,716). Commit "Size the glyphs with one rule and show them all on the style guide".

## Phase 5: The notice, the About page and the design system

**Implements:** D2, FR-4. **Satisfies:** AC-6.1 to AC-6.4.
**Files:** `spec/docs/glyph_notice_spec.rb`, `spec/docs/license_map_spec.rb`, `spec/requests/about_spec.rb`, `spec/docs/design_system_spec.rb`, `NOTICE`, `app/helpers/about_helper.rb`, `docs/design-system.md`.

**Test first.**

`spec/docs/glyph_notice_spec.rb`:

```ruby
require "rails_helper" # it names GlyphHelper

# Spec 082 Story 6: the credit and license of the copies are kept in web/NOTICE, and the design system describes the glyphs.
RSpec.describe "The glyphs' notice and documentation" do
  web = File.expand_path("../..", __dir__)
  notice = File.read(File.join(web, "NOTICE")).gsub("(C)", "©").split.join(" ")
  doc = File.read(File.join(web, "docs/design-system.md"))

  it "has a Glyphs section that names the source, the release, the holder, the license and the files (AC-6.1)" do
    section = notice[/Glyphs ---+ (.*?) (?=Trucebearer is an independent)/m, 1].to_s
    [ "Tabler Icons", "https://github.com/tabler/tabler-icons", "v3.53.0", "© 2020-2026 Paweł Kuna", "MIT License",
      "app/assets/images/glyphs/LICENSE", "SOURCE.txt", "unmodified" ].each { |text| expect(section).to include(text) }
    GlyphHelper::GLYPH_FILES.values.uniq.each { |file| expect(section).to include("#{file}.svg") }
    expect(notice).to include("The unit and supply-center drawings inlined by the app are copies") # the earlier sections stay
    expect(notice).to include("The app serves one font, IBM Plex Mono Medium")
    expect(notice.split("Trucebearer is an independent").last).to include("Please support the game") # the disclaimer is still last
  end

  it "describes the glyphs in the design system, in three catalog rows and a section (AC-6.4)" do
    expect(doc).to include("### Glyphs (#82)")
    expect(doc).not_to include("In the playtest these states use words alone")
    section = doc[/### Glyphs \(#82\).*?(?=\n### |\n## |\z)/m]
    [ "v3.53.0", "glyph(name, decorative: true, label: nil)", "shared/_banner", "shared/_seat_status", "results/_outcome_tag", "decision 45" ].each do |text|
      expect(section).to include(text)
    end
    GlyphHelper::GLYPH_FILES.each { |name, file| expect(section).to include("`#{name}`").and(include("#{file}.svg")) }
    { "Banner" => "shared/_banner", "Seat status" => "shared/_seat_status", "Result row" => "results/_outcome_tag" }.each do |row, partial|
      line = doc.lines.find { |l| l.start_with?("| #{row} |") }
      expect(line).to include(partial, "glyph (#82)", "built")
    end
  end
end
```

`spec/docs/license_map_spec.rb`: add `expect(web_notice).to include("MIT License")` to the license example, `"© 2020-2026 Paweł Kuna"` to the holders example (the normalised notices carry `©`), and both strings to the page-rows list. `spec/requests/about_spec.rb`: the exact array gains `"MIT License, © 2020-2026 Paweł Kuna"` after the Plex entry, and `size).to eq(5)` becomes `eq(6)`. `spec/docs/design_system_spec.rb` is covered by the new file. Run: red.

**Code.**

`NOTICE`, after the "Fonts" section and before the closing disclaimer paragraph:

```
Glyphs
------
The small interface glyphs (outcome, seat-state, banner and chrome marks) are
fourteen unmodified SVG files from Tabler Icons, release v3.53.0,
https://github.com/tabler/tabler-icons (the icons/outline/ folder), (C)
2020-2026 Paweł Kuna, under the MIT License. They are kept byte for byte in
app/assets/images/glyphs/ as check.svg, arrow-bounce.svg, scissors.svg,
door-exit.svg, circle-check.svg, circle-dashed.svg, user-off.svg,
info-circle.svg, alert-triangle.svg, alert-octagon.svg, arrow-left.svg,
chevron-right.svg, crown.svg and history.svg. The license text is in
app/assets/images/glyphs/LICENSE, and each file's source path and SHA-256 are
in app/assets/images/glyphs/SOURCE.txt.

```

`app/helpers/about_helper.rb`: after the Plex row:

```ruby
    [ "The interface glyphs (Tabler Icons)", "MIT License, © 2020-2026 Paweł Kuna", %w[web/app/assets/images/glyphs/LICENSE] ],
```

`docs/design-system.md`: replace the "### Glyphs (#82)" body with the section of AC-6.4: a table of the fourteen names, Tabler files, and where each is used; the source line (Tabler Icons, MIT, release `v3.53.0`, `icons/outline/`, unchanged, `SOURCE.txt`, `LICENSE`); the helper `glyph(name, decorative: true, label: nil)` and its rules; the three components, their partials and the rule that the glyph comes first with no gap in the markup (the gap is the glyph's margin); the accessibility rules (decorative beside a word; the control carries the name; meaning never on colour, decision 45); the note that the unit row's CSS chevron stays and `absent` waits for #48; how to swap a drawing (copy another file from the same tag, update `SOURCE.txt`, the table, `web/NOTICE` and the root `NOTICE`). In "Component catalog", the Banner, Seat status and Result row lines keep `#22`/`#24`/`#25` and "(built)" and gain "glyph (#82)" and their partial names (`shared/_banner`, `shared/_seat_status`, `results/_outcome_tag`), and the Banner line's "so #82 can add a glyph in one place" becomes a statement that the glyph is there. In "Helpers", one paragraph says `glyph` draws the interface set and `unit_icon` and `supply_center_icon` still draw the game's own. In "Palette", the sentence "(and, from #82, a glyph)" stays as written.

**Verify:** `bundle exec rspec spec/docs spec/requests/about_spec.rb` passes. Commit "Credit Tabler Icons in the notice, the About page and the design system".

## Phase 6: Whole-suite verification

**Satisfies:** AC-1.6, AC-5.4, AC-7.3, AC-7.7 and the pull request's review checks.

- `bundle exec rspec`: green; the count is the baseline plus the new examples; no pending that was not pending at baseline.
- `bundle exec rubocop` and `bin/brakeman -q`: clean.
- `wc -c app/assets/stylesheets/*.css`: total at most 32,768, `styleguide.css` at most 3,800, the `.glyph` block at most 200 bytes.
- `git diff --name-only main...HEAD`: only `web/` paths; no change under `app/assets/images/icons/`, no `Gemfile` change, no token or contrast change (`git diff main...HEAD -- app/assets/stylesheets/tokens.css` is empty, `app/helpers/styleguide_helper.rb` gains only `GLYPH_GROUPS`, and `styleguide.css` gains only the two selectors).
- `git diff --stat main...HEAD -- spec/` lists exactly the spec files of the Files table: of the pre-existing ones, only the payload allowlist, the license map, the About page, the style guide and the stylesheet rules specs changed.
- A last look with the `/run` skill at `/styleguide` and a seat page in a browser, at phone width, to see the glyphs beside their words.
- AC-5.3 (*review check*): the partials gain template variables (`glyph_name`, `word`) but no new input local; the pull request description says so.
- Coverage by Story: Story 1 by `glyphs_spec`; 2 by `glyph_helper_spec` and `icons_spec` unchanged; 3 and 4 by `glyph_partials_spec`, `glyph_pages_spec` and the unedited existing specs of Phase 3; 5 by the same, the edited payload allowlist and the unedited sweeps; 6 by `glyph_notice_spec`, `license_map_spec`, `about_spec`; 7 by `stylesheet_rules_spec`, `styleguide_spec`, `glyph_layout_spec`. The review checks (AC-1.6, AC-5.3, AC-6.3, AC-7.7) are the diff lines above and the pull request description, which names repository Issue #140 for the root `NOTICE`.

The pull request description records the implementation review, the root `NOTICE` hand-off (#140), the one secrecy-allowlist edit and why, the stylesheet total, and the real-device point for #71 (stroke weight of a 14-pixel glyph on a phone).

## Changes since 1.0.0 (the Opus review: approve with changes)

- **B1:** the glyph list has its own classes (`.sg-glyphs`, `.sg-glyph`) so the existing owner-and-name examples that count `.sg-supply__name` still pass; `styleguide.css` gains about 20 bytes.
- **B2:** the helper saves with `NO_EMPTY_TAGS`, so the markup survives an HTML parse and write unchanged, which `spec/helpers/seat_status_helper_spec.rb` compares; a helper example is red first.
- **B3:** the flash-banner example uses the reveal flow of `components_spec.rb`.
- Non-blocking: the browser height check compares only single-tag rows within each group; the `gh api` URL is quoted; the example count is 18; the Phase 2 snippet has two plain `not_to include` lines and sets up the view before it stubs reads; `glyph_notice_spec.rb` requires `rails_helper`; AC-4.3's page clause loops over `SecrecyRoutes.sweeps` and its source scan excludes only `app/views/styleguide/`; an example proves AC-3.5's order; AC-5.3 is a stated review check; the commit trailer is the executing session's own.
