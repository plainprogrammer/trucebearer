# Implementation Plan: Name a fleet's coast everywhere it is named

**Goal:** Every line that names a fleet on a split-coast province names its coast, from one shared piece of wording.
**Spec:** docs/specs/340-coast-everywhere/spec.md
**Created:** 2026-12-24

## Global Constraints

- Work in `web/` only. No gem, data, route or migration change.
- Coast words come from one shared piece, the one "Check the board" uses. No new copy of them.
- Armies and units on other provinces keep their words byte for byte.
- Do not change `move_words` or its convoy remarks; Issue #336 is editing them.
- Issue #336 also adds a keyword to `order_words`, edits `results/_row` and two doc bullets. To keep the merge small: append `supported_coast:` as the last keyword and add a new comment line without reflowing the old ones; put new examples at the end of `order_label_helper_spec.rb`; write the coast rules in the documents as new bullets, not inside the "A row" or "Order words" bullets. Where both edit `order_words`' signature or `_row`, keep both.
- Coasts are read from board positions, never from an order (except the destination and build coasts already read).
- Test first (RSpec). Never run two test runs at once in this worktree.
- Suite without a slot: `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` → 0 failures; `bundle exec rubocop` → no offenses. A full `bundle exec rspec` needs a slot from the coordinator.
- Commits: plain sentence subject ending `(#340)`, with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`. Comments give the reason or point at a document heading, never a spec number.

## Pending wording (spec, Open Questions)

The answers change one method each and its test strings. Commits of the two methods wait for the answer; everything else goes ahead.

- Point 1, support words: only `OrderLabelHelper#supported_words` (T2). Recommended (A) "Support Fleet in ..."; the coordinator recommends (B), without "Fleet in".
- Point 2, short or full form: only `DislodgedWordsHelper#unit_in_sentence` (T3).

## Review Focus

1. **A build row naming the coast of a fleet standing there.** A void build on an occupied split-coast province has a unit of the power in the starting position. Pinned in T4: "a build row names no coast".
2. **A support of an army, or of an empty province, gaining words.** Pinned in T2: "leaves a support of an army or of an empty province as before".
3. **A retreat row taking the attacker's province or coast.** Pinned in T4: "names the dislodged fleet's coast, not the unit now there".
4. **Replaced results reading today's board.** Pinned in T4: "reads coasts from the replaced position".
5. **A coast leaking another power's order.** Pinned in T5: "another power's support of a coast fleet changes no page of its owner".

## Wave 0: Contracts and Stubs

### Task T0: The shared place words

**Implements:** FR-1, FR-2
**Files:** `app/helpers/order_label_helper.rb`, `app/helpers/board_check_helper.rb`, `spec/helpers/order_label_helper_spec.rb`, `spec/helpers/board_check_helper_spec.rb`
**Interfaces:**
- Consumes: `OrderLabelHelper#province_label(id)`, `OrderLabelHelper::COASTS`.
- Produces: public (above `private`) `OrderLabelHelper#place_words(id, coast = nil) -> ActiveSupport::SafeBuffer` ("Spain (SPA), south coast"; with nil, exactly `province_label(id)`). `coast` may be a String or a Symbol (`COASTS.fetch(coast.to_s)`). `BoardCheckHelper#board_unit_words` calls it.

**Test cases:**
- `words a place with its coast` — Given each of the six coasts, when `place_words("spa", "sc")` etc. is drawn, then "Spain (SPA), south coast" and so on, html safe.
- `words a place with no coast as province_label does` — Given `place_words("spa")`, then the same HTML as `province_label("spa")`.
- `words a board unit's place with the shared helper` (board_check_helper_spec) — Given a coast fleet, when `board_unit_words` is drawn with `place_words` spied on, then it was called with the unit's province and coast.

**Depends on:** nothing
**Wave:** 0

```ruby
# spec/helpers/order_label_helper_spec.rb, inside the top describe
describe "place_words" do
  def text(html) = Nokogiri::HTML5.fragment(html).text

  it "words a place with its coast" do
    { %w[bul ec] => "Bulgaria (BUL), east coast", %w[bul sc] => "Bulgaria (BUL), south coast",
      %w[spa nc] => "Spain (SPA), north coast", %w[spa sc] => "Spain (SPA), south coast",
      %w[stp nc] => "St Petersburg (STP), north coast", %w[stp sc] => "St Petersburg (STP), south coast" }.each do |(province, coast), words|
      html = helper.place_words(province, coast)
      expect(text(html)).to eq(words)
      expect(html).to be_html_safe
    end
  end

  it "words a place with no coast as province_label does" do
    expect(helper.place_words("spa")).to eq(helper.province_label("spa"))
  end
end

# app/helpers/order_label_helper.rb, the stub
def place_words(id, coast = nil)
  raise NotImplementedError
end
```

Run `bundle exec rspec spec/helpers/order_label_helper_spec.rb` and confirm the new tests FAIL (and the spy example in `board_check_helper_spec.rb`), then implement and confirm both files pass. Commit: `Word a place and its coast in one helper (#340)`.

## Wave 1: The order screens

### Task T1: Picker choices and trail

**Files:**
- Modify: `app/models/order_choices.rb`, `app/views/order_pickers/_choice.html.erb`, `app/views/order_pickers/_draft.html.erb`
- Test: `spec/models/order_choices_spec.rb`, `spec/requests/fleet_coast_spec.rb`

**Interfaces:**
- Consumes: `place_words(id, coast)`.
- Produces: `OrderChoices::Choice(words, province, note, draft, save, coast)` and `OrderChoices::Trail(words, province, coast)`, `coast` a coast id String or nil, default nil through `def initialize(coast: nil, **rest) = super` on both (so the positional calls in `OrderChoices`, `BuildChoices` and the style guide stay as they are). The views draw `place_words(province, coast)` where they drew `province_label(province)`.

**Test cases:**
- `gives a supported fleet's choice and trail its coast` — Given a supporter and fleets on both coasts of Spain in turn, when the support steps are read, then the choice and the trail carry `"nc"` / `"sc"`.
- `gives an army, supported or convoyed, no coast` — Given an army on Spain supported, and one convoyed, then `coast` is nil on choice and trail.
- request: `names the supported fleet's coast on the choice and the trail` — Given both coasts of Spain, when the pages are drawn, then the choice reads "Fleet in Spain (SPA), south coast <Power>" and the trail "Support → Fleet in Spain (SPA), south coast"; an army on Spain reads "Army in Spain (SPA)".

**Implements:** FR-1, FR-2 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-5.4
**Depends on:** Wave 0
**Wave:** 1

### Task T2: Support words in the order list

**Files:**
- Modify: `app/helpers/order_label_helper.rb`, `app/models/phase_results.rb` (class method only), `app/views/seat_orders/_unit_row.html.erb`, `app/views/seat_orders/show.html.erb`
- Test: `spec/helpers/order_label_helper_spec.rb`, `spec/requests/fleet_coast_spec.rb`

**Interfaces:**
- Consumes: `place_words(id, coast)`.
- Produces:
  - `PhaseResults.supported_province(order_hash) -> String | nil` (`target` of a support hold, `from` of a support move, nil for every other type, convoy included).
  - `OrderLabelHelper#supported_coast(order, position) -> String | nil` (order: order object or nil; position: a position; the coast of the unit at the supported province).
  - `OrderLabelHelper#order_words(order, unit, convoyed: false, supported_coast: nil)`.
  - private `OrderLabelHelper#supported_words(id, coast)`: `province_label(id)` without a coast; with one, `"Fleet in "`, `place_words`, `","`. A support hold uses `place_words(target, coast)`.
  - `seat_orders/_unit_row` takes an optional local, read only as `local_assigns[:supported_coast]` (a bare name would call the helper, and the style guide renders the row without it); `show` passes `supported_coast(@stored[province], @phase.position)`.

**Test cases:**
- `words a support of a coast fleet with its coast` — Given `supported_coast: "sc"` / `"nc"`, then "Support Fleet in Spain (SPA), south coast, to Gulf of Lyon (GOL)" and "Support hold in Spain (SPA), south coast".
- `leaves a support of an army or of an empty province as before` — Given a position with an army on Spain, or no unit there, then `supported_coast` is nil and the words are today's.
- `never reads a coast for a convoy order` — Given a convoy whose `from` holds a coast fleet, then `supported_coast` is nil.
- request: `words the order list's support of another power's coast fleet, on own and stepped-in screens` — Given a saved support of a fleet on each coast of Spain, then the row's order line carries the coast.

**Implements:** FR-1, FR-2 | **Satisfies:** AC-2.1, AC-2.2, AC-2.3, AC-5.4
**Depends on:** Wave 0
**Wave:** 1

## Wave 2: Dislodged sentences

### Task T3: Banner and nowhere-to-retreat words

**Files:**
- Create: `app/helpers/dislodged_words_helper.rb`, `spec/helpers/dislodged_words_helper_spec.rb`
- Modify: `app/models/duties.rb`, `app/views/games/show.html.erb`, `app/views/seat_orders/show.html.erb`, `spec/models/duties_spec.rb`, `spec/requests/fleet_coast_spec.rb`, `spec/system/whole_game_spec.rb`

**Interfaces:**
- Consumes: `place_words(id, coast)`; `Duties#disband_only_units`, `#reasons`, `#idle?`.
- Produces:
  - `DislodgedWordsHelper#unit_in_sentence(type, province, coast) -> String` (safe): without a coast `"army in VIE"` (today's form); with one `"fleet in Spain (SPA), south coast,"`.
  - `#dislodged_banner_words(banner)` (responds to `power`, `unit_type`, `province`, `coast`): "<Power>'s <unit_in_sentence> was dislodged. It retreats or disbands in the next phase."
  - `#disband_note(unit)`: "Your <unit_in_sentence> has nowhere to retreat, so it will be disbanded."
  - `#disband_notes(duties) -> Array`, `#duty_reasons(duties) -> Array` (`duties.reasons`, or `disband_notes` for an idle power with none).
  - `Duties#disband_notes` is removed; `Duties#reasons` in a retreat phase is `["None of your units was dislodged."]` or `[]`.

**Test cases:**
- `words a coast fleet with nowhere to retreat` — Given dislodged fleets on both coasts of Spain, then the sentence names each coast and is html safe with the abbreviation in the mono span.
- `keeps an army's and another fleet's sentence as it was` — Given a dislodged army on Spain and one in VIE, then "Your army in SPA has nowhere to retreat, so it will be disbanded.".
- `words the banner for a coast fleet and for an army` — Given fleets on the north and on the south coast of Spain and an army on Spain, then the exact sentences of AC-3.4 and, for the army, today's.
- `gives an idle retreating power its disband notes as its reasons` — Given all dislodged units stranded, then `duty_reasons` is the notes; with none dislodged, "None of your units was dislodged.".
- request: `retreat_phase_pages_spec.rb` passes unchanged; new cases in `fleet_coast_spec.rb` read the line for a stranded coast fleet on the seat page and order screen (alone, so the power is idle) and on the own and stepped-in order screens beside a second dislodged unit that can retreat (the line under the list).
- `whole_game_spec.rb`: an idle power's page also shows one "has nowhere to retreat" line per `disband_only_units`. This is a guard only (the scripted game strands no unit); the coverage is `retreat_phase_pages_spec.rb` and the new cases.

**Implements:** FR-1, FR-2 | **Satisfies:** AC-4.1, AC-4.2, AC-5.4
**Depends on:** T2 (same view file)
**Wave:** 2

## Wave 3: Results

### Task T4: Result rows and the host's banner

**Files:**
- Modify: `app/models/phase_results.rb`, `app/helpers/outcome_helper.rb`, `app/views/results/_row.html.erb`, `app/views/results/_section.html.erb`
- Test: `spec/models/phase_results_spec.rb`, `spec/views/results_partials_spec.rb`, `spec/support/results_fixtures.rb` (a dislodged entry takes an optional coast)

**Interfaces:**
- Consumes: `place_words`, `PhaseResults.supported_province`, `order_words(..., supported_coast:)`, `dislodged_banner_words(banner)`.
- Produces: `PhaseResults::UnitRef(type:, coast: nil)` (with the `initialize` override); `Row(..., supported_coast: nil)` (added to its existing override); `Banner(power, unit_type, province, coast)`; `OutcomeHelper#result_place(row)` = `place_words(row.province, row.unit&.coast)`, with no coast for a build.

**Test cases:**
- `names each fleet's coast in its row` — Given fleets on both coasts of Spain and an army on Bulgaria, then "Fleet in Spain (SPA), south coast", "…north coast", "Army in Bulgaria (BUL)".
- `words a support row with the supported fleet's coast` — Given a support move and hold of each coast, then the order line carries it.
- `names the dislodged fleet's coast, not the unit now there` — retreat phase, over the real engine.
- `a build row names no coast` — Given a void build where a coast fleet of the power stands.
- `reads coasts from the replaced position` — Given a reopening record whose position has the fleet on the other coast, then `PhaseResults.new(phase, replaced:)` words the record's coast.
- `words the host's banner for a coast fleet` — fleets on the north and south coasts of Spain give the exact sentence of AC-3.4; an army on Spain is unchanged.
- `'Order for' rows are unchanged` — Given England's fleet on Spain's south coast and France's void order for `spa`, then the heading is "Order for Spain (SPA)".

**Implements:** FR-1, FR-2 | **Satisfies:** AC-2.4, AC-3.1, AC-3.2, AC-3.3, AC-3.4, AC-5.4
**Depends on:** T2, T3
**Wave:** 3

## Wave 4: Proof and documents

### Task T5: Secrecy, phone width and pull request media

**Files:**
- Modify: `spec/requests/fleet_coast_spec.rb`, `spec/system/fleet_coast_spec.rb`
- Create: `spec/system/coast_everywhere_media_spec.rb` (tagged `media: true`, screenshots at 360 pixels)

**Interfaces:**
- Consumes: the pages of T1 to T4; `ResultsFixtures#reveal_position!`, `#revealed_phase_with`; `sign_in_as_host`; `expect_nothing_cut_off(label, selectors)`.
- Produces: nothing.

**Test cases:**
- `another power's support of a coast fleet changes no page of its owner` — Given Russia's fleet on STP and England's fleet able to support it, when England saves the support without submitting (a submission changes the status list on purpose), then Russia's seat page, order screen and picker are the same as before once form tokens are normalized; and, as the positive control, England's own order screen shows the coast.
- system `fits the support row, the choice and the trail` — the strings of AC-5.1, measured.
- system `fits the host's banner and results row, and the nowhere-to-retreat line` — a real reveal that strands England's fleet on STP south coast (Russia F BOT to it, supported by A LVN; Russia A FIN holds), and a hand-built reading row with "Dislodged", "Support cut" and "Changed".

**Implements:** FR-1 | **Satisfies:** AC-5.1, AC-5.2
**Depends on:** T1, T2, T3, T4
**Wave:** 4

### Task T6: Documents and changelog

**Files:**
- Modify: `docs/behavior/orders.md`, `docs/behavior/results-and-history.md`, `docs/behavior/phase-lifecycle.md`, `docs/design-system.md`, `CHANGELOG.md`

**Interfaces:**
- Consumes: the final wording.
- Produces: nothing.

**Test cases:**
- `spec/docs` — Given the edited documents, then pointer and retired-spec checks pass.

**Implements:** FR-1, FR-2 | **Satisfies:** AC-5.3
**Depends on:** T1, T2, T3, T4
**Wave:** 4

## Wave 5: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 5

- Merge `origin/main` if #336 has landed (keep both changes).
- Run the suite without system specs and rubocop; ask for a slot, run the full suite, report "slot released".
- Check every acceptance criterion against evidence.
- Then, per the run's finish order: retire the spec folder into `docs/`, final Opus review, session wrap, draft pull request, media, CI, ready.
