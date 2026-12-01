# Feature 082: The UI glyphs

**Status:** Approved
**Version:** 1.2.0
**Created:** 2026-11-29
**Last Updated:** 2026-12-01
**Issue:** #82
**Branch:** `web/82-ui-glyphs`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.2.0 | 2026-12-01 | Amended by spec 048 (absent players, #48).<br>• **AC-4.3:** the `absent` glyph is drawn by `shared/_seat_status`, on an "Absent" row of the status list, as well as by `/styleguide`; no other file calls `glyph` with `absent`, and the source scan says so.<br>• **AC-5.5 and D10:** the payload allowlist admits a fourth state, "Absent", whose state span has the class `seat-status__absent` and exactly the `absent` glyph before the word; the control cases (a glyph that does not match its word, a second child, a glyph that differs by one byte) cover it too. The set stays at fourteen glyphs and no file is added. |
| 1.1.3 | 2026-11-30 | Patch, by spec 046 (retreats and adjustments, #46): the seat state "Nothing to do" is a third state, a word with no glyph. The set stays at fourteen glyphs and no file is added; a seat-state glyph is still chosen by the submitted flag for "Submitted" and "Not submitted" only. The payload allowlist of D10 is unchanged: the state span of the third state holds its word and nothing else. |
| 1.1.2 | 2026-11-30 | Patch, by spec 045 (gem 0.3.0, #45): "the other six kinds", "the six others", "the six" (a generic glyph) and "the six outcomes without one" are eight from gem 0.3.0 (six at the time of this spec): `disbanded` and `ignored` join `no_route`, `held`, `given`, `unmatched`, `disrupted` and `void`. Still four glyphs (D7). |
| 1.1.1 | 2026-11-29 | Approved at Gate A by the coordinator under the maintainer's delegation, with the second Fable review's two wording fixes applied (AC-4.3 excepts `/styleguide`; D10 compares the glyph in the raw payload string). All six Open Questions are settled as recommended (below). The root `NOTICE` change is repository Issue #140 (AC-6.3). |
| 1.1.0 | 2026-11-29 | Changed after the first Fable review (verdict: approve with changes).<br>• **B1:** the live seat-status payload has its own allowlist spec (`spec/models/status_payload_secrecy_spec.rb`) that forbids any child in the state span and any digit; it is the one secrecy spec this Issue edits, and D10 and AC-5.4 now say exactly how.<br>• **B2:** the glyph is written with no whitespace (the helper drops the blank text nodes of Tabler's files), and the gap to the word is a CSS margin instead of a space, so every word and text assertion in the existing specs holds unchanged (D5, D7, D8, AC-2.7, AC-3.1, AC-3.3, AC-4.1). The CSS block cap is 200 bytes.<br>• **B3:** `about_spec.rb` and `license_map_spec.rb` are named, with the edits each needs (D2, AC-6.2).<br>• Non-blocking: AC-1.5 as parsed attributes; LICENSE's SHA-256 recorded; the `icons_spec` grep for the literal `svg` stated plainly (AC-2.9); `absent` checked by a source scan (AC-4.3, AC-5.5); AC-5.3 as a review check; AC-7.5 made measurable; AC-2.8 by stubbing reads; the Glyphs section placed before the disclaimer; the catalog rows named; the style guide section points at the three components instead of re-rendering them; the banner's unknown-kind raise is a stated decision (Open Question 6); the root `NOTICE` Issue is opened before the merge (AC-6.3). |
| 1.0.0 | 2026-11-29 | First draft. The coordinator confirmed the route (feature, web only, spec 082) and asked that the root `NOTICE` wording be written out here (D2). |

## Problem Statement

In the playtest, outcome tags, seat states and banners carry their meaning in words alone. At a table, where players glance at a phone between turns of talking, a small shape beside each word is faster to read than the word, and it keeps the meaning off colour (design decision 45). The design system reserves the glyphs for this Issue (`web/docs/design-system.md`, "Glyphs (#82)"), and the banner, seat-status and outcome-tag partials were built so that each can take a glyph in one place.

This Issue adds fourteen glyphs as plain files copied from Tabler Icons (MIT), one helper that draws them, and the glyphs on the three components named above. Nothing is installed as a gem or a package.

## Goals

- Fourteen glyphs exist as SVG files in the app, copied unchanged from one pinned Tabler Icons release, with the license text beside them (D1, D2).
- `glyph(name, decorative: true)` inlines one and raises `ArgumentError` for a name that is not one of the fourteen (D5, D6).
- Each outcome tag with a glyph, each seat-status row and each banner shows its glyph next to its word, written in the one partial each is rendered through (D7).
- The "absent" glyph is in the set and on `/styleguide`; no page uses it yet (#48 does).
- `/styleguide` shows every glyph (D9).
- `web/NOTICE` credits Tabler Icons and carries its license; the About page lists it; the wording owed to the root `NOTICE` is written down (D2).
- The change costs under 200 bytes of the stylesheet budget (D8). The secrecy sweeps and the route classification pass unedited, and the one allowlist that a glyph legitimately widens, the live seat-status payload's, is edited as D10 says.

## Non-Goals

- Replacing or restyling the game's own icons (army, fleet, supply center, power badge). They are original artwork and are never taken from a set (D3).
- A gem, an npm package, an icon font, a sprite sheet, or any request to a third party. The files are served by the app and inlined.
- Using the chrome glyphs (back, chevron, host, history). They join the set and `/styleguide` so #83 and later Issues can use them; this Issue changes no screen to use them, and the chevron that `.unit-row` draws in CSS stays as it is (Open Question 3).
- Using the "absent" glyph on a page. #48 builds the absent seat state.
- Glyphs for outcomes other than the four named in the Issue (D7).
- A new colour, a new token, a new documented contrast pair, or any hover, animation or size variant.
- Editing the Tabler files. Any change a glyph needs is made by choosing a different Tabler file, not by editing one.
- Editing any root file (`NOTICE`, `docs/`, `.github/`). The root `NOTICE` line is a hand-off (D2).

## Users and Context

**Primary users:** A player or host at a table, reading a phone at arm's length and in poor light, who wants to tell "Bounced" from "Succeeded" and "Submitted" from "Not submitted" at a glance.
**Secondary users:** A player who cannot tell some colours apart, and a screen-reader user, for whom the glyph must add nothing to read out. A maintainer who later swaps one Tabler icon for another and needs a failing check when a copy differs from what the notice says it is.
**Usage context:** Small text rows on the phone: an outcome tag at about 14 pixels, a seat-status row at body size, a banner at body size. The host's reading view uses larger type.
**User mental model:** "A little picture next to the word, the same word as before."

## Decisions

**D1. One release, fourteen files, copied unchanged.** All files are copied from the `icons/outline/` folder of the Tabler Icons repository (`https://github.com/tabler/tabler-icons`) at the release tag **`v3.53.0`** (commit `999041dfbde45ad28e6da8af9d96b492461ffb59`, published 2026-11-24). Reasons: it is an exact tag, not a branch; it is five days old, where the newest release (`v3.54.0`) is hours old and has had no time to be noticed if it is bad; and the outline set is the one whose strokes use `currentColor`, so the colour of the surrounding text colours the glyph with no CSS.

| Glyph name | Tabler file (`icons/outline/…`) | Used for | Why this drawing |
|---|---|---|---|
| `succeeded` | `check.svg` | outcome tag "Succeeded" | A tick |
| `bounced` | `arrow-bounce.svg` | outcome tag "Bounced" | An arrow that springs back |
| `cut` | `scissors.svg` | outcome tag "Support cut" | Scissors |
| `dislodged` | `door-exit.svg` | outcome tag "Dislodged" | A unit forced out through a door |
| `submitted` | `circle-check.svg` | seat state "Submitted" | A ticked circle |
| `not_submitted` | `circle-dashed.svg` | seat state "Not submitted" | An empty, dashed circle: the same circle, unfilled |
| `absent` | `user-off.svg` | seat state "Absent" (#48) | A person struck through |
| `info` | `info-circle.svg` | info banner | A round "i" |
| `warning` | `alert-triangle.svg` | warning banner | A triangle |
| `error` | `alert-octagon.svg` | danger banner | An octagon |
| `back` | `arrow-left.svg` | chrome | A left arrow |
| `chevron` | `chevron-right.svg` | chrome | A right-pointing chevron |
| `host` | `crown.svg` | chrome | A crown |
| `history` | `history.svg` | chrome | A clock with a back arrow |

Within each family the silhouettes differ: a tick, a spring, scissors and a door are four different shapes; a ticked circle, a dashed circle and a struck person differ in outline, not in colour; a circle, a triangle and an octagon differ for the three banner kinds. `succeeded` and `submitted` both contain a tick, and never appear in the same row. Alternatives considered for `dislodged`: `arrow-down-right` (reads as "moves", not "forced out") and `logout` (reads as signing out). The glyph names are the Issue's words, with an underscore in the two-word name. The spec fixes the table; swapping a drawing later is a copy of another Tabler file from the same tag plus a line in the table. Each file's leading comment (its tags) is scanned by the repository's word spec (`spec/styles/words_spec.rb`, which reads `app/**`); the fourteen at `v3.53.0` are clean, and a later swap must be checked the same way.

**D2. Where the files live, and how the notice is kept.** The files are `app/assets/images/glyphs/<tabler-file>.svg`, **under Tabler's own file names** (for example `circle-check.svg`), so their origin is visible from the name and a later release can be compared file against file. Beside them:

- `app/assets/images/glyphs/LICENSE`, Tabler's `LICENSE` file at `v3.53.0` copied unchanged (MIT, "Copyright (c) 2020-2026 Paweł Kuna"). The MIT License requires its notice to accompany copies; this is that notice.
- `app/assets/images/glyphs/SOURCE.txt`: the repository, the tag, the commit, and one line per file (the fourteen, and `LICENSE`): the source path (`icons/outline/<name>.svg`, or `LICENSE`) and the file's SHA-256. The files are never edited (an edit would be a change to the file and to the SHA-256 in the same commit, with a reason in the pull request). A spec recomputes each SHA-256 and fails on a mismatch, and fails if the folder holds any file other than the fourteen, `LICENSE` and `SOURCE.txt` (AC-1.2, AC-1.3).

**What is stripped: nothing from the files.** Each Tabler file begins with an HTML comment (tags, category, version) before the `<svg>` element. The files keep it, byte for byte. The helper drops it when it draws (D5), so no comment reaches a page.

**`web/NOTICE` (this pull request).** A new section "Glyphs", after "Fonts" and before the closing disclaimer paragraph (the About page's spec reads the last paragraph of the file as the disclaimer, so it stays last), in the same form: the fourteen files, `Tabler Icons release v3.53.0, https://github.com/tabler/tabler-icons`, `(C) 2020-2026 Paweł Kuna`, the MIT License, the location of the license text, and the note that they are unchanged copies with the SHA-256 values in `SOURCE.txt`. A spec checks that the section names the tag, the holder, the license and the folder (AC-6.1).

**The About page (this pull request).** `AboutHelper::LICENSES` gains one row, "The interface glyphs (Tabler Icons)", with the license `MIT License, © 2020-2026 Paweł Kuna` and the file `web/app/assets/images/glyphs/LICENSE`. Two existing specs are edited with it: `spec/docs/license_map_spec.rb` checks a fixed list of license and holder strings against the notice files and the page's rows, so "MIT License" and "© 2020-2026 Paweł Kuna" join those lists; `spec/requests/about_spec.rb` asserts the exact list of five licenses and a row count of five, which become six (AC-6.2).

**Root `NOTICE` (a hand-off: this pull request cannot touch it).** Its paragraph "Three kinds of file inside web/ are not under that folder's license" names the font, the unit SVGs and the brand icons. The glyphs are a fourth kind, and the root `NOTICE` is where the repository's license map lives. The wording owed to a root pull request is:

> "Three" becomes "Four" in the first line of the paragraph, and a sentence is added after the brand-icons sentence: *"The fourth is the fourteen glyph SVGs in web/app/assets/images/glyphs/ (check.svg, arrow-bounce.svg, scissors.svg, door-exit.svg, circle-check.svg, circle-dashed.svg, user-off.svg, info-circle.svg, alert-triangle.svg, alert-octagon.svg, arrow-left.svg, chevron-right.svg, crown.svg and history.svg). They are unchanged copies of files from Tabler Icons release v3.53.0, (C) 2020-2026 Paweł Kuna, and stay under the MIT License. The license text is beside them in web/app/assets/images/glyphs/LICENSE."*

and, under "Credits", one line: *"The interface glyphs are from Tabler Icons by Paweł Kuna (MIT License)."* The coordinator opens the repository Issue before this pull request merges, and its number goes into the pull request description (AC-6.3). The web pull request does not wait for the root change to merge, so for a short time the root `NOTICE` says "Three kinds" while the web copy says more. MIT is permissive and compatible with AGPL-3.0-or-later, so the app's own license is unchanged. The root `NOTICE` cannot be asserted by a web spec (a root-only pull request does not run the web specs; the existing license-map spec already reads it), so this is a hand-off, as it was for the brand icons.

**D3. The game's icons are untouched.** `unit_icon` and `supply_center_icon` stay the only way to draw units and supply centers, and `app/assets/images/icons/` is unchanged. `glyph` never draws a unit, a power or a supply center, and no Tabler file is a stand-in for one. The glyphs live in their own helper (`GlyphHelper`) and their own folder, so the "icons" spec that keeps the unit drawings identical to their masters never meets a Tabler file.

**D4. A glyph is an inline drawing, 1em square, in the colour of its text.** The drawing is inlined as the page's own markup (no `<img>`, no `url(`, no sprite), so it takes the text colour through `currentColor`, scales with the text (outcome tags at about 14 pixels, the host's reading view larger), and costs no request.

**D5. The helper.** `glyph(name, decorative: true, label: nil)` in a new `app/helpers/glyph_helper.rb`:

- **Finding and caching.** As `IconHelper` does for the unit drawings, the helper reads the fourteen files once, when the helper loads, into a frozen table keyed by glyph name (the table of D1 lives in the helper as the one mapping from glyph name to Tabler file). A call does no file access. The call parses the stored text, takes the `<svg>` element (which leaves the leading comment behind), sets its attributes and returns it as safe markup, as `icon_svg` and `svg_markup` do in `IconHelper`. **It removes the whitespace-only text nodes** that Tabler's files hold between their elements, so the markup it returns has no text node at all, and a tag, a state or a banner has the same text with a glyph in it as without.
- **Attributes.** The element gets `class="glyph glyph--<name>"` (underscores become hyphens in the class: `glyph--not-submitted`) and keeps Tabler's own attributes (`width` and `height` of 24, `viewBox`, `fill="none"`, `stroke="currentColor"`, stroke width, caps and joins). The page's CSS sets the size (D8). No `id` is written, so a page with many glyphs never repeats one. No `<title>`, `<desc>` or text is added.
- **Name.** A symbol or a string. Any other name, including `nil`, raises `ArgumentError` with the message "unknown glyph: " and the inspected value (as `unit_icon` does for an unknown type).
- **Decorative (default).** `aria-hidden="true"`, no `role`, no label. This is the default because every use in this release sits beside its word, and the Issue writes the call that way.
- **Not decorative.** `glyph(name, decorative: false, label: "…")` renders `role="img"` and `aria-label` set to the label, and no `aria-hidden`. `decorative: false` without a non-blank `label` raises `ArgumentError`; so does a `label` given with `decorative: true` (a label on a hidden glyph is a mistake). There is no built-in label per glyph: the words belong to the place that uses the glyph, as the word beside it does in D7.
- **Never user input.** A name is a literal in a view or helper; a label is a literal or computed text, and it reaches the page escaped, never as markup.

**D6. The error case is loud, and nothing silently falls back.** An unknown glyph name is a coding error, so it raises, as an unknown unit type does. There is no blank placeholder and no default glyph.

**D7. Which component shows which glyph, and where it is written.** The glyph is drawn **immediately before** the word, with no whitespace between (the gap is the glyph's own margin, D8), decorative, in the one partial the component is rendered through.

| Component | Partial (the one writer) | Glyph |
|---|---|---|
| Outcome tag | `results/_outcome_tag` | `succeeded` → `succeeded`, `bounced` → `bounced`, `cut` → `cut`, `dislodged` → `dislodged`. The other eight kinds (`no_route`, `held`, `given`, `unmatched`, `disrupted`, `void`, `disbanded`, `ignored`) show their word alone, as today. The kind-to-glyph table sits beside `OUTCOME_WORDS` in `OutcomeHelper` |
| Seat state | `shared/_seat_status`, inside `.seat-status__state` | submitted → `submitted`, not submitted → `not_submitted`. The `absent` glyph is not rendered by any page in this release |
| Banner | `shared/_banner` | `info` → `info`, `warning` → `warning`, `danger` → `error`. Any other kind raises (Open Question 6) |

The words stay exactly as they are: the banner keeps its "Warning: " and "Error: " lead words; the glyph adds a second cue and takes none away. The glyph is inside the element that already holds the word (the tag's `span`, the state's `span`, the banner's `p`), so the live seat list, the outcome tag and the banner each remain one element with the same text.

Only the four outcomes the Issue names get a glyph, and the eight others stay words. The alternatives (a generic glyph for the eight, or reusing `bounced` for `no_route`) invent meaning the Issue did not ask for; Open Question 2 records it.

**D8. The CSS: one block.** The stylesheet stands at 32,248 of 32,768 bytes. One block, under a two-space-indented comment in the house style (`/* ---- Glyph (#82): … ---- */`) in `components.css`, sizes, spaces and aligns the glyph:

```
.glyph { width: 1em; height: 1em; margin-inline-end: 0.25em; vertical-align: -0.125em; }
```

(written in the file's own multi-line style, which is the size the budget counts). It uses no colour, because the strokes are already `currentColor`, and no `display`, because the element is inline already. The margin is the gap to the word, so the markup has no whitespace (D5, D7) and the words' text is untouched. A glyph that later stands with no word after it (an icon-only control) takes the margin as a trailing gap; the Issue that builds one overrides it on its own control, and nothing in this release does. The block, with its comment, stays within **200 bytes** (AC-7.4), leaving about 320 bytes of the budget. The total stays at or under 32,768 bytes. If the rule cannot fit or cannot do the job (for example, a stroke that is too thin at 14 pixels), the plan stops and asks before the budget is raised; it is not raised here.

**D9. `/styleguide` shows every glyph.** A new section `data-component="glyph"`, "Glyphs", lists the fourteen glyphs in four groups (outcome, seat state, banner, chrome), each as the glyph, its name and its Tabler source file, at body size on the page ground and once on `ice-pale`, with a sentence saying the glyph never replaces its word. A sentence in the section points at the three components, which show their glyphs where they already have sections (Banner, Results, Seat status); the glyph section does not render them again, so the page gains no second live list, no repeated `id` and no further banner. The sample uses the page's existing `.sg-` rows and adds no rule, or at most the few bytes that `styleguide.css` has room for within its 6,144-byte cap (it stands at 3,716). The `components` list in `spec/requests/styleguide_spec.rb` gains `glyph`.

**D10. Secrecy: a glyph is a function of what its word is a function of.** The outcome tag's glyph is chosen from the same `kind` its word is; the seat-state glyph from the same submitted flag; the banner's from the same kind. No partial gets a new local, and none reads an order, a count or another seat's state to choose a glyph. So a page's markup carries exactly the information its words did, and the invariance sweep and the route classification in `spec/support/secrecy_routes.rb` need no change and no new route. The `absent` glyph, which would say something the playtest never says, is drawn by no page (AC-4.3).

**One allowlist is widened, on purpose.** `spec/models/status_payload_secrecy_spec.rb` proves that the live seat-status message carries the seven submitted states and nothing else, by an exact allowlist: the state span has no child element, its text is "Submitted" or "Not submitted", and the payload has no digit anywhere. A glyph is a child element with digits in it (`width="24"`, the path data), so the allowlist is edited in this pull request, and the edit is the whole of what the glyph is allowed to add: the state span holds **exactly one child, which is byte for byte `glyph(:submitted)` or `glyph(:not_submitted)`, chosen by the same word beside it**, compared in the raw payload string before it is parsed (the spec's `violations` method parses with an HTML parser, whose re-serialised node would not equal the helper's output; the state span is literally `<span class="seat-status__state">` + the glyph + the word + `</span>`), and the no-digit check runs on the payload with those two exact strings removed. The spec's control cases gain one that fails when the glyph is the wrong one for the word, one that has a second child, and one whose glyph markup differs by a byte. The two quiet-versus-busy runs must still give identical payloads, so a glyph cannot depend on the orders. This is the one secrecy spec this Issue edits; the maintainer sees the edit at Gate A.

**D11. Accessibility.**
- A decorative glyph is `aria-hidden="true"`, so a screen reader reads the word it always read. Nothing about the seat list's polite live region changes: the glyph adds no text, and a row changes its announcement only when its word changes.
- No glyph stands alone in this release. When one does later (an icon-only control such as "back" or "history"), the **control** carries the name, with a visible label or the control's own `aria-label`, and the glyph inside it stays decorative. `decorative: false` with a `label:` is for the rare drawing that is itself the only content and sits in no labelled control; it renders `role="img"` with that label.
- Meaning never rests on colour (decision 45). Every glyph sits beside its word, and its silhouette differs from the others in its family (D1). The glyph takes the colour of its text, so it is as visible as that text: the pairs `text` on `ice-pale` and `surface`, and `danger` on `surface`, are already documented at 4.5, which is above the 3 that a non-text mark needs. No new pair is added.
- The glyph is 1em, so it follows the user's text size. The tap targets are unchanged: none of the three components is a control.

## User Stories

### Story 1: The files and where they come from

**As a** maintainer
**I want** the glyph files to be exact, labelled copies of one pinned release
**So that** their license is kept and a drift from the source is caught

**Acceptance criteria:**

- [ ] **AC-1.1** Given the repository When `app/assets/images/glyphs/` is listed Then it holds the fourteen Tabler files of D1 under their Tabler names, `LICENSE` and `SOURCE.txt`, and no other file
- [ ] **AC-1.2** Given `SOURCE.txt` When it is read Then it names the repository, the tag `v3.53.0` and the commit `999041dfbde45ad28e6da8af9d96b492461ffb59`, and has one line per file, the fourteen and `LICENSE`, with its source path (`icons/outline/<name>.svg`, or `LICENSE`) and its SHA-256
- [ ] **AC-1.3** Given each of the fourteen files and `LICENSE` When its SHA-256 is computed Then it equals the value in `SOURCE.txt`, and a spec fails if one file is changed without its line
- [ ] **AC-1.4** Given `LICENSE` in that folder When it is read Then it is the MIT License text for "Copyright (c) 2020-2026 Paweł Kuna"
- [ ] **AC-1.5** Given the fourteen files When they are read Then each parses as an SVG whose root has `stroke="currentColor"`, `fill="none"` and a `viewBox` of `0 0 24 24`, and none has a `script` element or an `href`, `style` or `id` attribute anywhere in its parsed tree
- [ ] **AC-1.6** *(review check)* Given the pull request When its files are listed Then no gem, package, font or Gemfile line is added, and `app/assets/images/icons/` is unchanged

### Story 2: The helper

**As a** developer of a screen
**I want** one call that draws a glyph by name
**So that** every glyph is drawn the same way and a wrong name cannot ship

**Acceptance criteria:**

- [ ] **AC-2.1** Given each of the fourteen names, as a symbol and as a string When `glyph(name)` is called Then it returns one inline `svg` element with `class` containing `glyph` and `glyph--<name>` (hyphenated), `aria-hidden="true"`, no `role` and no `aria-label`
- [ ] **AC-2.2** Given a name that is not one of the fourteen, `nil`, or a blank string When `glyph` is called Then it raises `ArgumentError` whose message starts with "unknown glyph"
- [ ] **AC-2.3** Given `glyph(:info, decorative: false, label: "Information")` When it is called Then the element has `role="img"` and `aria-label="Information"` and no `aria-hidden`
- [ ] **AC-2.4** Given `decorative: false` with no label, a `nil` label, or a blank label When `glyph` is called Then it raises `ArgumentError`
- [ ] **AC-2.5** Given `decorative: true` with a `label` When `glyph` is called Then it raises `ArgumentError`
- [ ] **AC-2.6** Given a label containing markup characters (`<b>"&`) When `glyph(:info, decorative: false, label: …)` is called Then the markup has them escaped and parses as one `svg` element with no `b` element in it
- [ ] **AC-2.7** Given any glyph When it is drawn Then its output has no HTML comment, no `title` element, no text node of any kind (not even whitespace), no `id` attribute, no `img` element and no `url(`
- [ ] **AC-2.8** Given the helper loaded When file reads are stubbed to raise and `glyph` is called for each name Then it still draws (it reads no file per call)
- [ ] **AC-2.9** Given `app/helpers/glyph_helper.rb` When the existing check in `spec/assets/icons_spec.rb` (no file in `app/views` or `app/helpers` other than the icon helper contains the literal text `<svg`) runs Then it passes unchanged, because the glyph helper draws the stored files and never contains that text, a comment included; and `unit_icon` and `supply_center_icon` are unchanged

### Story 3: Outcome tags

**As a** player reading the results
**I want** a glyph beside "Succeeded", "Bounced", "Support cut" and "Dislodged"
**So that** I can tell them apart without reading

**Acceptance criteria:**

- [ ] **AC-3.1** Given a result row with the tag kinds `succeeded`, `bounced`, `cut` and `dislodged` When `results/_outcome_tag` is rendered for each Then each `.outcome-tag` contains first a decorative glyph (`glyph--succeeded`, `glyph--bounced`, `glyph--cut`, `glyph--dislodged`) and then its word, with no whitespace or other text between them
- [ ] **AC-3.2** Given the kinds `no_route`, `held`, `given`, `unmatched`, `disrupted` and `void` When their tags are rendered Then they contain no glyph and their text is unchanged
- [ ] **AC-3.3** Given any tag When its text is read Then it equals, exactly, the word it had before this Issue (the glyph adds no text, not even whitespace), so the existing exact-text assertions on tags pass unedited
- [ ] **AC-3.4** Given the result rows on a seat's results page and on the host's reading view When the page is requested Then every `.outcome-tag` is written by `results/_outcome_tag` (the spec that makes it the only writer still passes) and each one with a glyph shows the one for its kind
- [ ] **AC-3.5** Given a row that is dislodged with another result When it is rendered Then its tags are, in the existing order, "Dislodged" with its glyph and then the result's tag with its own glyph if it has one

### Story 4: Seat states and banners

**As a** player and as a host
**I want** a glyph beside "Submitted" and "Not submitted", and beside every banner
**So that** I can scan a list of seats and notice a warning

**Acceptance criteria:**

- [ ] **AC-4.1** Given the seat-status list When `shared/_seat_status` is rendered with a submitted and a not-submitted seat Then the submitted row's `.seat-status__state` holds a decorative `glyph--submitted` and then "Submitted", and the other holds `glyph--not-submitted` and then "Not submitted", with no other text, and the row still has exactly two child elements (the badge and the state)
- [ ] **AC-4.2** Given the list in the live-update message that `Game` renders from the same partial When the message is rendered Then it carries the same glyphs as the page, so the page and the message cannot differ
- [ ] **AC-4.3** Given the app's views, partials and helpers When their sources are scanned Then no file outside `app/views/styleguide/` calls `glyph` with `absent`, and no `absent` glyph is in the response of any page the secrecy sweep requests other than `/styleguide`, which shows it (AC-7.1)
- [ ] **AC-4.4** Given a banner of kind `info`, `warning` and `danger` When `shared/_banner` is rendered Then the `.banner` holds a decorative glyph (`glyph--info`, `glyph--warning`, `glyph--error`) before its words, and keeps its role (`status` for info, `alert` for the others), its classes and its `data-` marker
- [ ] **AC-4.5** Given the warning and danger banners When their text is read Then it still starts with "Warning: " and "Error: " exactly (the glyph adds no text)
- [ ] **AC-4.6** Given a banner of any other kind When the partial is rendered Then it raises (Open Question 6)
- [ ] **AC-4.7** Given the banners written through the layout's flash, the step-in bar, the owner's notices, the about page, and the refusal pages When they are rendered Then each shows its glyph, because each goes through `shared/_banner` and no view writes `.banner` itself

### Story 5: Secrecy

**As the** maintainer
**I want** a glyph never to say more than its word
**So that** the playtest's secrecy rules still hold

**Acceptance criteria:**

- [ ] **AC-5.1** Given `results/_outcome_tag` rendered for each kind When two renders of the same kind are compared Then the markup is identical, and the glyph differs between kinds only as D7 says
- [ ] **AC-5.2** Given `shared/_seat_status` rendered for statuses that differ only in their saved orders (the same submitted flags) When both are rendered Then the markup is identical
- [ ] **AC-5.3** *(review check)* Given the three partials When the pull request is reviewed Then none gains a local, and the only values read to choose a glyph are the kind (tag, banner) and the submitted flag (seat state), already read for the word; the render specs call each partial with its existing locals only
- [ ] **AC-5.4** Given the secrecy specs When the suite runs Then the order-secrecy sweep, the route classification and every other secrecy spec pass unedited, and `spec/models/status_payload_secrecy_spec.rb` passes with only the edit of D10: its allowlist admits, in the state span, exactly one child that is byte for byte the glyph for the word beside it, and it checks digits with those two exact strings removed
- [ ] **AC-5.5** Given the edited allowlist When it is given a payload whose glyph does not match its word, a payload whose state span has a second child, and a payload whose glyph differs by one byte Then each is reported as a violation (the control cases of that spec)
- [ ] **AC-5.6** Given the seat-status stream in the quiet and busy runs of that spec When the payloads are compared Then they are identical, with the glyphs in them, so a glyph does not depend on any order

### Story 6: The notice

**As a** maintainer and as an operator
**I want** the credit and the license of the copies kept where the other third-party files' are
**So that** the MIT License's one requirement is met and the About page is complete

**Acceptance criteria:**

- [ ] **AC-6.1** Given `web/NOTICE` When it is read Then it has a "Glyphs" section that names Tabler Icons, the repository, the release `v3.53.0`, "(C) 2020-2026 Paweł Kuna", the MIT License, `app/assets/images/glyphs/LICENSE`, `SOURCE.txt`, and says the files are unchanged copies; and the existing "Artwork" and "Fonts" sections are unchanged
- [ ] **AC-6.2** Given the About page When it is requested Then its license list has a row "The interface glyphs (Tabler Icons)" with the license "MIT License, © 2020-2026 Paweł Kuna" and the file `web/app/assets/images/glyphs/LICENSE`, after the Plex row and in the order of `AboutHelper::LICENSES`, and, with the edits of D2 to `spec/docs/license_map_spec.rb` and `spec/requests/about_spec.rb` (six rows and six licenses), the specs confirm the row's strings are in the notice files and on the page
- [ ] **AC-6.3** *(hand-off)* Given the pull request description When it is read Then it states that the root `NOTICE` needs the sentence and the credit line of D2, and names the repository Issue the coordinator opened for it (#140), opened before this pull request merges
- [ ] **AC-6.4** Given `web/docs/design-system.md` When it is read Then it has a "Glyphs" section built from D1, D5, D7 and D11 (the table of names and Tabler files, the helper and its rules, the three components and the partials, the rule that the control carries the name), the three catalog rows (Banner, Seat status, Result row) keep their Issue numbers and the word "built" that `spec/docs/design_system_spec.rb` finds, gain the word "glyph" with "#82", and name `shared/_banner`, `shared/_seat_status` and `results/_outcome_tag`; and the old sentence "In the playtest these states use words alone" is gone

### Story 7: The style guide and the stylesheet

**As a** maintainer
**I want** every glyph on `/styleguide` and the stylesheet still inside its budget
**So that** the set is reviewed in one place and the app stays small

**Acceptance criteria:**

- [ ] **AC-7.1** Given `/styleguide` When it is requested Then it has a `section[data-component="glyph"]` that shows each of the fourteen names once with its glyph (a `.glyph` with the class `glyph--<name>`), grouped as in D9, and the page still has exactly the sections of `components` plus `glyph`
- [ ] **AC-7.2** Given `/styleguide` When it is requested Then its existing Banner, Results and Seat-status sections show the glyphs of D7 (they render through the partials), and the glyph section renders none of those components again (no second `ul.seat-status`, no repeated `id`)
- [ ] **AC-7.3** Given the stylesheets When their sizes are summed Then the total is at most 32,768 bytes and `styleguide.css` is at most 6,144
- [ ] **AC-7.4** Given `components.css` When the "Glyph (#82)" block is measured Then it is at most 200 bytes, it sets `width`, `height`, `margin-inline-end` and `vertical-align` only, and it uses no raw colour and no pixel size (its values are `1em`, `0.25em` and `-0.125em`)
- [ ] **AC-7.5** Given a page with a glyph in an outcome tag at tag size and one in the host's reading view When it is laid out in a phone-width viewport Then each glyph's box is as wide and as tall as its text's font size (within a pixel), the tag's height equals the height of a tag with no glyph (within a pixel), and the page has no sideways scroll
- [ ] **AC-7.6** Given a glyph in a `danger` outcome tag When its computed stroke colour is read Then it equals the tag's text colour
- [ ] **AC-7.7** *(review check)* Given the pull request When it is reviewed Then it changes no token and no documented contrast pair

## Functional Requirements

### FR-1: The set

**Must:**
- Hold exactly the fourteen glyphs of D1, from one release, unchanged, with the license text and the source record beside them.
- Resolve a glyph name to its file in one table, in the helper.

**Must not:**
- Edit a Tabler file, add a gem or package, fetch anything at run time or build time, or take any drawing of a unit, a power or a supply center from the set.

### FR-2: The helper

**Must:**
- Draw one glyph inline, by name, decorative by default, and raise `ArgumentError` for an unknown name, a non-decorative glyph without a label, and a label on a decorative one.
- Read the files once, when it loads.

**Must not:**
- Fall back to a blank or default glyph, read a file per call, write an `id`, a `<title>` or text, or let a label become markup.

### FR-3: The components

**Must:**
- Show the glyph before the word, decorative, in the one partial each component is rendered through, with the words unchanged.

**Must not:**
- Take a new input from a caller, change a role or a class, add a glyph to an outcome the Issue does not name, or render `absent`.

### FR-4: The notice and the documents

**Must:**
- Keep the MIT License text with the files, credit Tabler Icons in `web/NOTICE`, list it on the About page, and update `web/docs/design-system.md`.
- Write the root `NOTICE` wording into the spec and the pull request.

**Must not:**
- Change a root file, `web/LICENSE`, or the notice of the artwork or the font.

### FR-5: The style

**Must:**
- Size, space and align the glyph with `1em`, one margin and one vertical offset, colour it by `currentColor`, and stay within 200 bytes of CSS.

**Must not:**
- Raise the stylesheet cap, add a token or a pair, or add a rule per glyph.

## Non-Functional Requirements

### Performance

- A page that draws a glyph does no file access for it and makes no extra request. The fourteen files are about 7 KB together, read once at load.
- A page with many glyphs (the full results list of seven powers, each with several rows) stays one request; the markup grows by the size of the drawn glyphs (about 400 bytes each).

### Security

- Names and labels are never user input. A label is escaped. The files are static and contain no script, link, style or id (AC-1.5).
- No glyph reveals anything the word beside it did not (D10).

### Reliability

- A copy that differs from its recorded SHA-256, a missing file, or a name outside the table fails the suite, not a phone.
- The seat list, the outcome tag and the banner each keep one element holding the same text, so the live region and the stream's morph behave as before.

### Accessibility

- Decorative glyphs are hidden from assistive technology. Meaning never rests on colour. See D11.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| `glyph` is called with an unknown, `nil` or blank name | `ArgumentError`, "unknown glyph: …"; the suite catches it, and no page renders a placeholder |
| `glyph(…, decorative: false)` has no label, or a decorative glyph has one | `ArgumentError` |
| A banner is rendered with a kind other than `info`, `warning` or `danger` | The partial raises (a coding error; the flash is written only by the app) |
| An outcome kind has no glyph | Its tag shows its word alone, as today |
| A Tabler file is edited, replaced or removed | The SHA-256 spec fails, naming the file |
| An extra file is added to the glyphs folder | The folder spec fails |
| The stylesheet total passes 32,768 bytes, or the glyph block passes 200 bytes | The stylesheet spec fails; the plan stops and asks before any cap is raised |
| A glyph is added to a page by writing an `svg` element in a view | The existing "only the icon helper writes an `svg`" spec fails |

## Open Questions

All six were settled at Gate A as recommended: `v3.53.0`; six outcomes stay words; the CSS chevron stays; `decorative: true` is the default; the stroke is measured in the browser spec; an unknown banner kind raises.

1. **Release.** The spec recommends `v3.53.0` over the newest tag `v3.54.0` (hours old). Both carry the same fourteen filenames, and the choice has no effect on the design. Say if you would rather have the newest.
2. **Outcomes without a glyph.** Six outcome kinds (`no_route`, `held`, `given`, `unmatched`, `disrupted`, `void`) stay words alone, because the Issue names four. Recommendation: leave them. A later Issue can map them (D1 says how to add a drawing), with its own review of what each shape implies.
3. **The `.unit-row` chevron.** It is drawn by CSS today, and the catalog says so. Recommendation: leave it. Replacing it with the `chevron` glyph would change a built screen (#23), and the Issue's "Done when" does not list it. #83 or a later screen Issue can switch it, and will then also free a few bytes of CSS.
4. **Default of `decorative`.** The spec makes `decorative: true` the default, as the Issue writes the call, with a label required when it is false. The unit icons default the other way (labelled), because they can stand alone. Say if you would prefer no default, so every call states it.
5. **Thin strokes.** The outline set draws a 2-unit stroke on a 24-unit grid, which is about 1.2 pixels at 14 pixels. If the real-device check (#71) finds it too thin in an outcome tag, the fix is a larger tag glyph, a few bytes of CSS, or a different Tabler file; the plan measures it in the browser spec (AC-7.5) before it is accepted.
6. **A banner of an unknown kind.** Today `shared/_banner` renders any kind, with no lead word and `role="alert"`. With a glyph chosen by kind, the spec makes an unknown kind raise, which is stricter and is a behaviour change the Issue does not mention. The kind is always set by the app (a literal in a controller or a view), and the house style for a lookup that must be complete is to fail in the suite (`OutcomeHelper` reads its words with `fetch`). Recommendation: raise. The alternative is no glyph and no raise for an unknown kind, at the cost of a silent gap.

## Out of Scope (Future Considerations)

- Using `absent` (#48), and the chrome glyphs in screens (#83 and later).
- Glyphs for the eight outcomes without one, for the adjustment counter, the changed marker, the empty state and the callout (1.0 components).
- The map-only icons (1.x), which are original artwork and not taken from a set.
- Replacing the CSS chevron of `.unit-row`.
- Upgrading Tabler: a later pull request copies the files from a later tag, updates `SOURCE.txt` and `web/NOTICE`, and says so.
