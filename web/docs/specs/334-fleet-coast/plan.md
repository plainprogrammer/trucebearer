# Implementation Plan: Name a fleet's coast in the order list

**Goal:** The order list and the picker's unit line name a fleet's coast in the words of "Check the board".
**Spec:** web/docs/specs/334-fleet-coast/spec.md
**Created:** 2026-12-24

## Global Constraints

- Work in `web/` only; paths below are relative to `web/`.
- "The words come from one place: the helper that words "Check the board" (`BoardCheckHelper#board_unit_words`, without its dislodged mark). No view writes the coast wording again."
- "No change to orders, routes, stored data, JavaScript, stylesheets (unless AC-3.1 needs one) or the rules engine boundary."
- `app/views/seat_orders/show.html.erb` (#335) and `app/helpers/order_label_helper.rb` (#333) are not touched.
- Test first. Run one test run at a time. Checks without a slot: `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` (0 failures), `bin/rubocop` (no offenses), and targeted runs of the system spec files this branch changes. The full `bundle exec rspec` (0 failures) needs a slot from the coordinator.

## Review Focus

1. **A coast fleet's row drifts from "Check the board".** Pinned in T0: "names each coast fleet's row in the words of Check the board".
2. **A dislodged fleet (retreat rows) loses the coast or gains ", dislodged".** Pinned in T1: "names a dislodged fleet's coast without the dislodged mark".
3. **The whole-game specs find rows by exact words and fail on coast fleets.** Pinned in T1: the two examples of `spec/system/whole_game_spec.rb`.
4. **The longest row is clipped at 360 pixels without the page scrolling (`.list` hides overflow).** Pinned in T2: "fits the longest unit line at 360 pixels".

## Wave 0: Contracts and Stubs

### Task T0: Failing contract test

**Implements:** order list | **Satisfies:** AC-1.1
**Files:** `spec/requests/fleet_coast_spec.rb` (new; a file of its own keeps sibling merges clean)
**Interfaces:**
- Consumes: `BoardCheckHelper#board_unit_words(unit, dislodged: false) -> ActiveSupport::SafeBuffer` (exists).
- Produces: the spec file's readers `rows` (order screen `.unit-row__unit` texts) and `board` (seat page `section.board-check .unit-row__unit` texts).

**Test cases:**
- `names each coast fleet's row in the words of Check the board` — Given France with fleets on spa/nc, bul/ec and stp/nc, then on spa/sc, bul/sc and stp/sc, when the order screen and the seat page are drawn, then both list the same words, each ending in its coast.

**Depends on:** nothing
**Wave:** 0

```ruby
require "rails_helper"
require_relative "../support/rules_helpers"

# A fleet on a split-coast province is named with its coast where its order is given (docs/behavior/orders.md, "Order pickers").
RSpec.describe "A fleet's coast on the order screens", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "france") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phone) { created.session }

  def get_page(path)
    phone.get path
    Nokogiri::HTML5(phone.response.body)
  end

  def place(units, **position) = game.current_phase.update_columns(position: rules_position(units: units, **position))

  def rows = get_page("/games/#{id}/phases/1/orders").css(".unit-row__unit").map { |unit| unit.text.squish }

  def board = get_page("/games/#{id}").css("section.board-check .unit-row__unit").map { |unit| unit.text.squish }

  { "north and east" => [ %w[spa nc north], %w[bul ec east], %w[stp nc north] ],
    "south" => [ %w[spa sc south], %w[bul sc south], %w[stp sc south] ] }.each do |name, fleets|
    it "names each coast fleet's row in the words of Check the board (#{name} coasts)" do
      place(fleets.map { |province, coast, _| [ :france, :fleet, province, coast ] })

      expect(rows).to eq(board)
      expect(rows.map { |row| row[/, \w+ coast\z/] }).to match_array(fleets.map { |_, _, word| ", #{word} coast" })
    end
  end
end
```

Run `bundle exec rspec spec/requests/fleet_coast_spec.rb`: both examples FAIL (rows lack the coast). No commit until T1 turns them green.

## Wave 1: The row and the picker

### Task T1: Share the helper

**Files:**
- Modify: `app/views/seat_orders/_unit_row.html.erb`, `app/views/order_pickers/_draft.html.erb` (unit words become `board_unit_words(unit)`), `app/helpers/board_check_helper.rb` (comments only)
- Modify: `spec/requests/fleet_coast_spec.rb`, `spec/helpers/board_check_helper_spec.rb`, `spec/support/rules_helpers.rb` (a dislodged entry takes an optional fifth element, its coast)
- Modify: `spec/support/whole_game.rb` (`Step` gains `from_coast`, the unit's own coast read by `parse_line`; `legal_for` raises when it differs from the unit's coast, so a wrong line fails before any tap), `spec/system/whole_game_spec.rb` (the row's words include it)

**Interfaces:**
- Consumes: `board_unit_words(unit, dislodged: false)` from all views (Rails includes every helper).
- Produces: no new signature. The request spec reads the picker's unit line as `.picker__unit` with the icon's `svg` removed, then squished (the icon's initial is text), and compares it exactly.

**Test cases:**
- `words a fleet on each of the six coasts, and an army with none` (helper spec) — Given each coast, then "Fleet in <name> (<ABB>), <coast> coast"; given armies in bul, spa, stp, then no coast.
- `leaves an army in a split-coast province without a coast` — Given armies in bul, spa, stp, when the order screen and a picker step are drawn, then "Army in Spain (SPA)" and likewise.
- `names the coast on every picker step of a coast fleet` — Given a fleet on spa/sc with a move and support options, when the action, move and support steps are drawn, then `.picker__unit` reads "Fleet in Spain (SPA), south coast".
- `names a dislodged fleet's coast without the dislodged mark` — Given a retreat phase with a fleet dislodged from spa/sc, when the order screen and the picker are drawn, then both name the south coast and neither says "dislodged" in the unit words.
- `names the coast on a disband row` — Given an adjustment phase with a disband due and a fleet on stp/sc, then its row and its picker step name the south coast.
- `names the coast on a stepped-in screen and picker` — Given the host stepped into a power nobody holds with a fleet on stp/nc, then both name the north coast.

**Implements:** order list, picker | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4, AC-2.1, AC-2.2
**Depends on:** T0
**Wave:** 1

Run `bundle exec rspec spec/system/whole_game_spec.rb`, then commit: `Name a fleet's coast on its order row and picker step (#334)`.

## Wave 2: Phone width, media and documents

### Task T2: 360 pixel spec and pull request media

**Files:** Create: `spec/system/fleet_coast_spec.rb`, `spec/system/fleet_coast_media_spec.rb`
**Interfaces:**
- Consumes: T1's views; `with_viewport(width)`, `media.screenshot(name)`.
- Produces: screenshots `check-the-board`, `order-list`, `picker`.

**Test cases:**
- `fits the longest unit line at 360 pixels` — Given Russia with fleets on stp/sc and in bot, the first with the saved order "Support Gulf of Bothnia (BOT) to Livonia (LVN)", when the order screen and its picker step are drawn, then the coast words are shown, the page does not scroll sideways, `.unit-row`, `.unit-row__unit` and `.picker__unit` each have `scrollWidth <= clientWidth`, and none has hidden overflow or an ellipsis.
- `captures the coast on Check the board, the order list and the picker` (`media: true`).

**Implements:** fit | **Satisfies:** AC-3.1
**Depends on:** T1
**Wave:** 2

Commit: `Check the longest order row at phone width (#334)`.

### Task T3: Documents and changelog

**Files:** Modify: `docs/behavior/orders.md` ("Order pickers", "Order words"), `docs/design-system.md` ("Unit row"), `CHANGELOG.md` ("Unreleased", "Changed")
**Interfaces:**
- Consumes: T1's behavior.
- Produces: no new signature.

**Test cases:**
- `doc pointers and retired specs` — Given the edited documents, when `bundle exec rspec spec/docs` runs, then 0 failures.

**Implements:** contracts | **Satisfies:** AC-1.1, AC-2.1
**Depends on:** T1
**Wave:** 2

Commit: `Record where a fleet's coast is named (#334)`.

## Wave 3: Integration Verification

**Implements:** all | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4, AC-2.1, AC-2.2, AC-3.1
**Depends on:** all earlier waves
**Wave:** 3

- Rubocop, the non-system suite, the targeted system specs (`fleet_coast_spec.rb`, `whole_game_spec.rb`, `order_pickers_spec.rb`); then ask for a slot and run `bundle exec rspec`.
- Delete `docs/specs/334-fleet-coast/`; run `spec/docs` again. Commit: `Retire the fleet coast spec and plan (#334)`.
- Read-only Opus review of the branch diff, findings recorded in the pull request; session-wrap; draft pull request; media; CI; mark ready.
