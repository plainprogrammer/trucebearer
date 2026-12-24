# Implementation Plan: Reword four order and result notes

**Goal:** The four notes say what happened, with no change to any order, result or stored value.
**Spec:** docs/specs/333-reword-notes/spec.md (under `web/`)
**Created:** 2026-12-24

All paths are under `web/`.

## Global Constraints

- No change to adjudication, to the gem, or to what is stored. Work in `web/` only; never edit `adjudicator/`.
- Every gem call goes through `RulesEngine`; no other file names a gem constant.
- The convoy wording reads the phase's position and the acting seat's own saved orders, nothing else (`docs/behavior/secrecy.md`, "Order secrecy").
- The results reader (`PhaseResults`) stays hash-only; no results file names a saved order.
- Words are exactly those of the spec's "The words" section, which the maintainer chose.
- No rulebook or DATC text anywhere; the section number stays in a code comment.
- Test first. Targeted runs need no slot. `bundle exec rspec` (all, with `spec/system`) needs a suite slot from the coordinator; `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` and `bin/rubocop` do not. Expected: 0 failures, 0 offenses.
- One commit per task, subject ending `(#333)`, with the co-author trailer. One git operation per shell call.

## Review Focus

1. **Another power's convoy showing before the reveal.** Pinned in T3: "another power's convoy changes nothing on the seat's order screen".
2. **A void army move reading "convoy ordered".** Pinned in T3: "a move that is no longer legal is not carried".
3. **A replaced result worded from the phase's position now.** Pinned in T1: "the replaced results keep their own nowhere-to-retreat".
4. **"No order given" said of a unit whose order was void.** Pinned in T2: "a void own order marks the implied outcome".
5. **"Nowhere to retreat" disagreeing with the seat page.** Pinned in T1: "stranded provinces are the seat page's disband-only units".

## Wave 0: Contracts and Stubs

### Task T0: Contracts and stubs

**Implements:** FR-1, FR-2
**Files:** `app/models/duties.rb`, `app/models/own_convoys.rb` (new), `app/models/phase_results.rb`, `app/helpers/outcome_helper.rb`, `app/helpers/order_label_helper.rb`, `spec/models/duties_spec.rb`, `spec/models/own_convoys_spec.rb` (new)
**Interfaces:**
- Consumes: nothing.
- Produces:
  - `Duties.stranded_provinces(position) -> Set<String>`
  - `OwnConvoys.provinces(position, orders) -> Set<String>` (`orders`: Hash of province to order object, the acting seat's saved orders; `own_convoys.rb` never writes the seat method's name, which a source scan forbids)
  - `PhaseResults#position -> position object` (public; the replaced position for replaced results)
  - `PhaseResults::Row#voided -> Boolean` (keyword, default false, as `changed` is)
  - `OutcomeHelper#result_note(row, stranded: false) -> String or nil`
  - `OrderLabelHelper#order_words(order, unit, convoyed: false)`

**Test cases:**
- `stranded provinces are the seat page's disband-only units` — Given a retreat position with one dislodged unit that can retreat and one that cannot, when asked, then only the second's province.
- `one fleet of the seat's own carries the move` — Given England army LON ordered to NWY and fleet NTH ordered to convoy LON to NWY, then the set holds "lon".

**Depends on:** nothing
**Wave:** 0

```ruby
# app/models/duties.rb, beside for_all
  # The provinces of every dislodged unit that has nowhere to retreat; empty outside a retreat position.
  def self.stranded_provinces(position) = Set.new

# app/models/own_convoys.rb
# Where the seat's own saved orders, adjudicated alone, carry out or bounce a move, in a movement phase where one of them is
# a convoy. Every other unit holds, so no other seat's order can show (docs/behavior/secrecy.md, "Order secrecy"). The order
# list asks it only about a move that needs a convoy.
module OwnConvoys
  def self.provinces(position, orders) = Set.new
end

# app/helpers/outcome_helper.rb
  def result_note(row, stranded: false)

# app/helpers/order_label_helper.rb
  def order_words(order, unit, convoyed: false)

# spec/models/own_convoys_spec.rb
require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe OwnConvoys do
  include RulesHelpers

  let(:position) { rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ]) }
  let(:army) { move(:england, :lon, :nwy) }
  let(:fleet) { rules_order(:convoy, :england, :nth, from: "lon", to: "nwy") }

  it "one fleet of the seat's own carries the move" do
    expect(described_class.provinces(position, { "lon" => army, "nth" => fleet })).to eq(Set["lon"])
  end
end

# spec/models/duties_spec.rb, a new example in the file's own style
  it "stranded provinces are the seat page's disband-only units" do
    position = rules_position(phase: "retreat", units: [ [ :germany, :army, :vie ], [ :germany, :army, :gal ], [ :germany, :army, :tyr ], [ :germany, :army, :tri ], [ :germany, :army, :bud ] ],
                              dislodged: [ [ :austria, :army, :vie, :boh ], [ :russia, :army, :gal, :war ] ])

    expect(Duties.stranded_provinces(position)).to eq(Set["vie"])
  end
```

Run the two spec files and confirm the two new examples FAIL. Commit: `Add the contracts for the reworded notes (#333)`.

## Wave 1: Why a unit was removed

### Task T1: "Removed (nowhere to retreat)"

**Files:**
- Modify: `app/models/duties.rb`, `app/models/phase_results.rb`, `app/helpers/outcome_helper.rb`, `app/views/results/_section.html.erb`, `app/views/results/_group.html.erb`, `app/views/results/_row.html.erb`
- Test: `spec/helpers/outcome_helper_spec.rb`, `spec/views/results_partials_spec.rb`, `spec/requests/result_notes_spec.rb` (new), `spec/models/duties_spec.rb`

**Interfaces:**
- Consumes: T0's `Duties.stranded_provinces`, `PhaseResults#position`, `result_note(row, stranded:)`.
- Produces: `results/_group` and `results/_row` accept an optional `stranded` local (a set of provinces, empty by default, so the style guide needs no change). `_section` computes it once from `results.position`.

`Duties.stranded_provinces` returns an empty set unless the position is a retreat one (so other results cost nothing), and otherwise asks `for_all(position)` for each power's `disband_only_units`.

**Test cases:**
- `stranded provinces are the seat page's disband-only units` — from T0, now passing; a movement position gives an empty set.
- helper `removal notes` — Given an unsubmitted disband row, when `stranded: true` then "Removed (nowhere to retreat)", when false then "Removed (no order given)"; a bounced retreat "Bounced, so it was disbanded"; a submitted disband nil.
- view `a stranded unit says so and one that could retreat says no order was given` — Given a real retreat reveal with no orders, one unit boxed in and one not, then the two notes (AC-1.1, AC-1.2).
- request `an absent power's stranded unit reads nowhere to retreat on the seat, host and results pages` — AC-1.1.
- request `the replaced results keep their own nowhere-to-retreat` — Given a retreat phase revealed, reopened, its retreat destination filled, and revealed again, then the replaced page reads "Removed (no order given)" and the results page "Removed (nowhere to retreat)" (AC-1.6).
- Existing adjustment-phase and absent-power assertions of "Removed (no order given)" stay green unchanged (AC-1.3).

**Implements:** FR-1 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.5, AC-1.6
**Depends on:** Wave 0
**Wave:** 1

## Wave 2: Holding by default

### Task T2: No order against a void order

**Files:**
- Modify: `app/models/phase_results.rb` (class comment too), `app/helpers/outcome_helper.rb`
- Test: `spec/helpers/outcome_helper_spec.rb`, `spec/views/results_partials_spec.rb`

**Interfaces:**
- Consumes: T0's `Row#voided`; T1's removal note.
- Produces: `Row#voided` is true only on an implied (not submitted) outcome, in a movement or retreat starting position, whose power and province also have a submitted `void` outcome.

**Test cases:**
- helper `hold notes` — no order: "No order, so it held" / dislodged "No order given"; voided: "Not a legal order, so it held" / dislodged "Not a legal order" (AC-2.1, AC-2.2); a submitted row nil (AC-2.4).
- helper `a void retreat order` — unsubmitted disband, voided: "Removed (not a legal order)"; voided and stranded: "Removed (nowhere to retreat)".
- view `a void own order marks the implied outcome` — movement and retreat fixtures: the implied row carries the void words, the void row itself has no note (AC-1.4, AC-2.2).
- view `another power's void order leaves the owner's note as no order` — movement and retreat (AC-1.7, AC-2.3).
- view `an adjustment removal never reads as void` — a void build and an implied disband at one province: "Removed (no order given)".
- Change the existing expectations and example names in `results_partials_spec.rb` (the examples at lines 68 and 174): in the first, England's void move is at `edi`, so `edi` reads "Not a legal order, so it held" and `lon` "No order given"; the second reads "No order, so it held".

A void retreat, another power's void order and a void build cannot be saved through a seat: build them with `RulesEngine.adjudicate(position, [the illegal order])` and reveal with `revealed_phase_with_result(game, adjudication, position: position)`.

**Implements:** FR-1 | **Satisfies:** AC-1.4, AC-1.7, AC-2.1, AC-2.2, AC-2.3, AC-2.4
**Depends on:** T1
**Wave:** 2

## Wave 3: The seat's own convoy

### Task T3: "convoy ordered"

**Files:**
- Modify: `app/models/own_convoys.rb`, `app/helpers/order_label_helper.rb`, `app/controllers/seat_orders_controller.rb`, `app/views/seat_orders/show.html.erb`, `app/views/seat_orders/_unit_row.html.erb`
- Test: `spec/models/own_convoys_spec.rb`, `spec/helpers/order_label_helper_spec.rb`, `spec/requests/order_screen_spec.rb`, `spec/requests/step_in_spec.rb`

**Interfaces:**
- Consumes: T0's `OwnConvoys.provinces`, `order_words(order, unit, convoyed:)`; `RulesEngine.adjudicate(position, orders)`.
- Produces: `@convoyed` in `SeatOrdersController#load_page`; `_unit_row` takes an optional `convoyed` local, false by default. Results rows never pass it.

`OwnConvoys.provinces`: empty, with no adjudication, unless the position is a movement one and the orders include a convoy; otherwise the `at` of each submitted `move` outcome, in the adjudication's hash form, whose result is `bounced` or `succeeded`.

**Test cases:**
- model `one fleet of the seat's own carries the move` — from T0, now passing.
- model `a two-fleet chain carries it only when both are ordered` — LON to POR with ENG and MAO (AC-3.1, AC-3.2).
- model `a convoy for another destination or another army carries nothing` (AC-3.2).
- model `a move that is no longer legal is not carried` — an army move from a province where the seat has no army, with its convoy order (AC-3.7).
- model `a retreat or adjustment position carries nothing`.
- model `adjudicates only in a movement phase with a saved convoy` — a spy (`and_call_original`) sees no `adjudicate` call without a convoy order or in a retreat position.
- model `reports a fleet's own move and a walked move beside the carried one` — the set is by province; the helper decides which rows need a convoy.
- helper `marks a convoy-only move by whether it is carried` — "Move to Norway (NWY), convoy ordered" / "..., needs a convoy"; a walkable move with `convoyed: true` stays plain; a `nil` unit adds nothing.
- request `the order list says convoy ordered once the fleet is ordered, and needs a convoy when the order is replaced or cleared` (AC-3.1, AC-3.4).
- request `another power's convoy changes nothing on the seat's order screen` — Given England army LON, France fleet NTH, England's move saved, when France saves the convoy, then England's normalized response is identical and reads "needs a convoy" (AC-3.3).
- request `a stepped-in host reads the seat's own words` (AC-3.5).
- request `result rows still say needs a convoy` — after the reveal of a carried move, on the results page and in the history's linked results, and on the replaced page after a reopening (AC-3.6).

**Implements:** FR-2 | **Satisfies:** AC-3.1 to AC-3.7
**Depends on:** Wave 0
**Wave:** 3

## Wave 4: The disband note

### Task T4: Plain words for the default

**Files:**
- Modify: `app/helpers/order_label_helper.rb`
- Test: `spec/helpers/order_label_helper_spec.rb`, `spec/requests/adjustment_phase_pages_spec.rb`

**Interfaces:**
- Consumes: nothing new.
- Produces: `disband_default_words` returns the spec's note 4 sentence; its comment says the rule is DATC 6.J and quotes nothing.

**Test cases:**
- `says in the app's own words what is made of a disband not chosen` — the exact sentence, and no "DATC" or digit in it (AC-4.1).
- In `adjustment_phase_pages_spec.rb`, update both the sentence (line 135) and the `include("Disbands you don't choose")` check (line 138), which the new sentence no longer contains.

**Implements:** FR-3 | **Satisfies:** AC-4.1
**Depends on:** T3
**Wave:** 4

## Wave 5: The style guide

### Task T5: Samples of every new word

**Files:**
- Modify: `app/helpers/styleguide_helper.rb`, `app/views/styleguide/show.html.erb`
- Test: `spec/requests/styleguide_spec.rb`

**Interfaces:**
- Consumes: T1's `stranded` local, T2's `Row#voided`, T3's `convoyed` local.
- Produces: result rows for each new note (a stranded implied disband passed through `stranded`, a voided implied hold and disband) and one order-list unit row marked "convoy ordered".

**Test cases:**
- `shows each new note and the convoy-ordered row` — the six new notes and "convoy ordered" are on the style guide; the existing "Removed (no order given)" sample stays.

**Implements:** FR-3 | **Satisfies:** AC-1.1, AC-2.2, AC-3.1
**Depends on:** T4
**Wave:** 5

## Wave 6: Phones and pictures

### Task T6: 360 pixels and media

**Files:**
- Create: `spec/system/result_notes_spec.rb`, `spec/system/result_notes_media_spec.rb`

**Interfaces:**
- Consumes: everything above.
- Produces: `tmp/pr-media/` screenshots under `MEDIA=1`.

**Test cases:**
- `the new words fit a 360 pixel screen` — order list ("convoy ordered" and "needs a convoy"), disband screen, movement results ("Not a legal order, so it held" is the longest note), retreat results, and the host's reading view of each: document scroll width no more than client width, and each `.result-row__note` and `.unit-row__order` inside its row's box (AC-5.1).
- media spec (`media: true`): screenshots `order-list-convoy`, `disband-note`, `results-holds`, `results-retreat`, `host-reading-retreat`. No GIF: no interaction changes.

**Implements:** FR-1, FR-2, FR-3 | **Satisfies:** AC-5.1
**Depends on:** T5
**Wave:** 6

## Wave 7: Documents

### Task T7: Documents, changelog, retire the spec

**Files:**
- Modify: `docs/behavior/results-and-history.md`, `docs/behavior/orders.md`, `docs/gem-boundary.md`, `docs/design-system.md` (only if a line there is now wrong), `CHANGELOG.md`
- Delete: `docs/specs/333-reword-notes/`

**Interfaces:**
- Consumes: the shipped behavior.
- Produces: the lasting rules as present-tense facts: the note words and how each is chosen; the reader beside `PhaseResults`; the changed marker compares outcomes only; a note asks today's engine; "convoy ordered" and what it reads; the disband sentence and its unstated last tie (the province's English name); the corrected sentence about position edits.

**Test cases:**
- `spec/docs/` passes (pointers lead to headings; no retired-spec reference). A pointer to the notes cites "Results", which is a heading; "Notes under a row" is not one.

**Implements:** FR-3 | **Satisfies:** all
**Depends on:** T6
**Wave:** 7

## Wave 8: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** all earlier waves
**Wave:** 8

- Ask for a suite slot, run `bundle exec rspec`, report "slot released" with SHA and result; run `bin/rubocop` and `bin/brakeman`.
- Check every acceptance criterion against a named test.
- Read-only Opus review of the branch diff; session-wrap; draft PR; `bin/pr-media --only spec/system/result_notes_media_spec.rb <PR>`; CI green; ready.
