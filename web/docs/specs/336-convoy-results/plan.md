# Implementation Plan: Result rows say "by convoy" for a move that went by sea

**Goal:** A result row of an army's sea move says "by convoy" instead of "needs a convoy" once the order was legal.
**Spec:** docs/specs/336-convoy-results/spec.md
**Created:** 2026-12-24

## Global Constraints

- Work in `web/` only; run every command from `web/`. Never edit `adjudicator/`.
- Change only the convoy part of the order words: Issue #340 edits the same helper and partial for coasts.
- The words come from the row's own stored outcome. No fleet order, power or saved order is read.
- The order list, picker, reveal pages, stored results, tags and notes do not change.
- No comment or test description cites a spec or criterion number (`spec/docs/retired_specs_spec.rb`).
- Targeted run: `bundle exec rspec <files>`; fast suite: `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'`; lint: `bin/rubocop`. All pass with 0 failures and 0 offenses.
- A full `bundle exec rspec` (with system specs) needs a slot from the coordinator first.
- The `no_route` wording awaits the maintainer. Option 1 is planned; options 2 or 3 change only the helper's `no_route` entry, the T0 loop, the three "No route" cases of T1 and one document sentence. Option 4 reads fleet rows and would be planned again.
- Merging with Issue #340: add a new comment line rather than reflowing the helper's comment, and leave the `case` lines other than `"move"` alone.

## Review Focus

1. **A `void` move claiming a convoy.** An illegal order went by no route. Pinned in T0: "says by convoy for a sea move's result, except a void one".
2. **The order list changing.** It passes no result and must read as before. Pinned in T0: the existing examples of `order_words` without `result:`.
3. **A sea move by another power's fleet only.** Pinned in T1: "says by convoy whoever's fleet carried the army".
4. **A disrupted convoy reading as never ordered.** Pinned in T1: "says by convoy beside No route when the convoy was disrupted".
5. **Replaced results taking the new outcome's words.** Pinned in T1: "words replaced results from their own outcomes".

## Wave 0: Contracts and Stubs

### Task T0: The helper's contract

**Implements:** FR-1
**Files:**
- Modify: `app/helpers/order_label_helper.rb` (signature only)
- Modify: `spec/helpers/order_label_helper_spec.rb`

**Interfaces:**
- Consumes: nothing.
- Produces: `order_words(order, unit, convoyed: false, result: nil)`, `result` being a stored outcome symbol as text, nil on the order list.

**Test cases:**
- `says by convoy for a sea move's result, except a void one` — Given England's army in London and the move to Norway, when the words are asked with `result:` "succeeded", "bounced", "no_route", then each reads "Move to Norway (NWY) by convoy"; with "void" or an unknown symbol, "Move to Norway (NWY), needs a convoy".
- `adds nothing to a walk, a fleet or an absent unit` — Given `result: "succeeded"`, then a walk reads "Move to Yorkshire (YOR)", a fleet's move and a move with no unit read "Move to Norway (NWY)"; and a move via convoy given `result: "no_route"` reads "Move to Yorkshire (YOR) by convoy".

**Depends on:** nothing
**Wave:** 0

```ruby
# app/helpers/order_label_helper.rb: the stub accepts the argument and ignores it.
def order_words(order, unit, convoyed: false, result: nil)

# spec/helpers/order_label_helper_spec.rb, inside describe "an army's move by sea"
it "says by convoy for a sea move's result, except a void one" do
  army = position.units.first

  %w[succeeded bounced no_route].each do |result|
    expect(words(move(:england, :lon, :nwy), army, result: result)).to eq("Move to Norway (NWY) by convoy"), result
  end
  %w[void mystery].each do |result|
    expect(words(move(:england, :lon, :nwy), army, result: result)).to eq("Move to Norway (NWY), needs a convoy"), result
  end
end

it "adds nothing to a walk, a fleet or an absent unit" do
  army = position.units.first
  fleet = rules_position(units: [ [ :england, :fleet, :nth ] ]).units.first

  expect(words(move(:england, :lon, :yor), army, result: "succeeded")).to eq("Move to Yorkshire (YOR)")
  expect(words(move(:england, :nth, :nwy), fleet, result: "succeeded")).to eq("Move to Norway (NWY)")
  expect(words(move(:england, :lon, :nwy), nil, result: "succeeded")).to eq("Move to Norway (NWY)")
  expect(words(rules_order(:move_via_convoy, :england, :lon, to: "yor"), army, result: "no_route")).to eq("Move to Yorkshire (YOR) by convoy")
end
```

First commit the spec, plan and progress log: `Add the spec and plan for the convoy result words (#336)`. Then run `bundle exec rspec spec/helpers/order_label_helper_spec.rb`: the first new example fails. Commit: `Set the contract for a result row's convoy words (#336)`.

## Wave 1: The words

### Task T1: Result rows read "by convoy"

**Files:**
- Modify: `app/helpers/order_label_helper.rb`
- Modify: `app/views/results/_row.html.erb`
- Create: `spec/requests/convoy_results_spec.rb`
- Modify: `spec/requests/result_notes_spec.rb` (remove the example that pins "needs a convoy" on result rows; the new file replaces it)

**Interfaces:**
- Consumes: `order_words(order, unit, convoyed: false, result: nil)`; `PhaseResults::Row#result` (String); `ResultsFixtures#reveal_position!` and `#revealed_phase_with_result`.
- Produces: `_row.html.erb` calls `order_words(row.order, row.unit, result: row.result)`; a private `convoy_words(convoyed, result)` returns " by convoy" for "succeeded", "bounced" or "no_route", else ", convoy ordered" or ", needs a convoy" as before. The comment above `order_words` says so.

Every case is adjudicated by the real engine and read over HTTP from the seat page, host page and both results pages.

**Test cases:**
- `says by convoy whoever's fleet carried the army` — Given England's army London to Norway with England's fleet, and again with France's fleet alone, when results are read, then the row reads "Move to Norway (NWY) by convoy" and "Succeeded".
- `says by convoy beside Bounced, dislodged or not` — Given a Russian army holding Norway, then "by convoy" and "Bounced"; given also German units dislodging the army in London, then "Dislodged" and "Bounced".
- `says by convoy beside No route when no convoy was ordered` — Given a fleet in NTH with no order, then "by convoy" and "No route".
- `says by convoy beside No route when the convoy was disrupted` — Given German fleets dislodging NTH, then "by convoy" and "No route", and NTH reads "Dislodged", "Convoy disrupted".
- `says by convoy beside No route when the paradox rule set the fleet aside` — Given the Brest to London paradox board of `real_results_spec.rb`, then Brest's row reads "Move to London (LON) by convoy" and "No route".
- `keeps needs a convoy on a void move` — Given no fleet at sea and the move handed to the engine directly, then the rows of London read `["Move to Norway (NWY), needs a convoy", "Hold"]`, the tags of the first are "Not a legal order", and the hold's note is "Not a legal order, so it held".
- `words replaced results from their own outcomes` — Given a carried move, reopened, the position edited to drop the fleet and revealed again (the move is then void), then London's current rows read `["Move to Norway (NWY), needs a convoy", "Hold"]` and the replaced results `["Move to Norway (NWY) by convoy"]`.

**Implements:** FR-1 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4, AC-2.1, AC-2.2, AC-2.3, AC-2.4, AC-3.1, AC-3.2, AC-3.3
**Depends on:** Wave 0
**Wave:** 1

Write the request spec first and watch it fail, then implement. The helper comment and the new spec's header point at `(docs/behavior/results-and-history.md, "Results")`, the heading ("A row" is a bullet). Run the helper, view and request specs and `spec/requests/{order_screen,step_in,real_results,styleguide}_spec.rb`. Commit: `Say "by convoy" on a result row once a move could go by sea (#336)`.

## Wave 2: Documents and media

### Task T2: Documents, changelog, media spec

**Files:**
- Modify: `docs/behavior/results-and-history.md` (under "Results", the "A row" bullet)
- Modify: `docs/behavior/orders.md` (under "Order pickers": the "By convoy" sentence is about the picker; the "Order words" bullet's remarks are the order list's)
- Modify: `docs/gem-boundary.md` (the adjacency query also marks a result row "by convoy")
- Modify: `CHANGELOG.md` ("Unreleased", "Changed")
- Create: `spec/system/convoy_results_media_spec.rb`

**Interfaces:**
- Consumes: the words T1 draws; `media.screenshot(name)` and `with_viewport(360, 740)`.
- Produces: screenshots `results-convoy-carried` and `results-convoy-failed`.

**Test cases:**
- `captures sea moves in the results` (tagged `media: true`) — Given two revealed phases of one game, a carried sea move in the first and a disrupted convoy in the second, when `/phases/1/results` and `/phases/2/results` are visited at 360 px, then each row is on its page and captured. No fit check: the new words are shorter than ", needs a convoy".
- Document guards — Given the edited documents, when `spec/docs/` runs, then it passes.

**Implements:** FR-1 | **Satisfies:** AC-4.1, AC-4.2
**Depends on:** T1
**Wave:** 2

Run `MEDIA=1 bundle exec rspec spec/system/convoy_results_media_spec.rb` and look at the pictures. Commit: `Document the convoy words of a result row (#336)` and `Capture the convoy result rows for the pull request (#336)`.

## Wave 3: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 3

- Fast suite and `bin/rubocop`; then ask for a slot and run `bundle exec rspec`; release the slot with the SHA and result.
- Check every acceptance criterion against evidence.
- Once the wording answer is in: delete `docs/specs/336-convoy-results/` (its rules are in `docs/behavior/` by T2), keeping a copy outside the repository for the final review. Commit: `Retire the convoy results spec (#336)`.
- Final read-only review of the branch, then draft pull request, `bin/pr-media --only spec/system/convoy_results_media_spec.rb <number>`, CI, ready, assign.
