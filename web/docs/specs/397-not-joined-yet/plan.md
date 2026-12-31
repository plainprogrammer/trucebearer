# Implementation Plan: "Not joined" before the first reveal

**Goal:** In the first turn an unheld power reads "Not joined" in the status list and on the reveal confirmation; after it, "Absent" as today.
**Spec:** web/docs/specs/397-not-joined-yet/spec.md
**Created:** 2026-12-31

All paths are under `web/`. No route, column, channel, broadcast sender or dependency is added.

## Global Constraints

- One rule for a row, first match wins: "Nothing to do", "Submitted", "Not joined" (unheld, first turn), "Absent" (unheld), "Not submitted".
- The first turn is the phase with number 1. Joining open or closed is not read.
- The `absent` glyph and `seat-status__absent` class are on exactly the "Absent" and "Not joined" rows.
- View edits are limited to the word and its row (other work is redesigning the seat and host pages).
- Never cite a spec number in code, tests or system documents.
- Tests: `mise -C <worktree>/web x -- bundle exec rspec <files>`, expected 0 failures; `bundle exec rubocop` with no offenses. The full suite runs in CI on the draft pull request.

## Review Focus

1. **A reopened first phase.** "Not joined" must come back, on the list and on the confirmation. Pinned in T0: "reads Not joined again when the first reveal is taken back".
2. **A stepped-in unheld seat** must not read "Not submitted" or "Absent" in the first turn. Pinned in T0: "reads Not joined for a power the host stepped into and has not submitted".
3. **Turn block unchanged.** "Not joined" rows must not be waited for. Pinned in T0: "does not wait for a Not joined row".
4. **Glyph, class and word agree** on every broadcast. Pinned in T2: the status payload allowlist.
5. **The two places the word is written** (list and confirmation) must not drift. Pinned in T1: both call `unheld_word`.

## Wave 0: Contracts and failing tests

### Task T0: The rule, as failing tests

**Implements:** Words and the row rule
**Files:** `spec/models/first_turn_status_spec.rb`
**Interfaces:**
- Consumes: `Game.start!`, `Game#take_seat!`, `Game#close_joining!`, `Game#step_in!(phase, power, unheld:)`, `Game#reopen_latest!(number)`, `Phase#reveal!`, `Phase#seat_statuses`.
- Produces: `Phase#first?` → Boolean; `Phase::Status#first_turn` → Boolean (default false); `SeatStatusHelper#unheld_word(first_turn)` → "Not joined" or "Absent"; `seat_status_word(status)` unchanged.

**Test cases:**
- `reads Not joined for an unheld power in the first turn, joining open or closed` — Given a new game, when the statuses are read before and after `close_joining!`, then the word is "Not joined".
- `reads Not joined for a power the host stepped into and has not submitted` — Given a step-in into Turkey, then "Not joined".
- `reads Not submitted once the power is taken` — Given `take_seat!("france")`, then "Not submitted".
- `reads Absent after the first reveal` — Given joining open in one game and closed in another, when phase 1 is revealed, then "Absent" in phase 2. (This one and "Not submitted once the power is taken" pass already, as guards.)
- `reads Not joined again when the first reveal is taken back` — Given `reopen_latest!(1)`, then "Not joined".
- `does not wait for a Not joined row` — Given a first-turn unheld status, then `waited?` is false.

**Depends on:** nothing
**Wave:** 0

```ruby
require "rails_helper"

# What a power nobody holds reads, before and after the first reveal (docs/behavior/phase-lifecycle.md, "Absent powers").
RSpec.describe "An unheld power's row by turn", type: :model do
  include SeatStatusHelper

  let(:game) { Game.start!(host: host_account, power: "england").game }

  def status_of(power) = game.open_phase.seat_statuses.find { |status| status.power == power }
  def word_of(power) = seat_status_word(status_of(power))

  it "reads Not joined for an unheld power in the first turn, joining open or closed" do
    expect(word_of("turkey")).to eq("Not joined")
    game.close_joining!
    expect(word_of("turkey")).to eq("Not joined")
  end

  it "reads Not joined for a power the host stepped into and has not submitted" do
    game.step_in!(game.open_phase, "turkey", unheld: true)

    expect(word_of("turkey")).to eq("Not joined")
  end

  it "reads Not submitted once the power is taken" do
    game.take_seat!("france")

    expect(word_of("france")).to eq("Not submitted")
  end

  [ false, true ].each do |closed|
    it "reads Absent after the first reveal, joining #{closed ? 'closed' : 'open'}" do
      game.close_joining! if closed
      game.open_phase.reveal!

      expect(word_of("turkey")).to eq("Absent")
    end
  end

  it "reads Not joined again when the first reveal is taken back" do
    game.open_phase.reveal!
    game.reopen_latest!(1)

    expect(word_of("turkey")).to eq("Not joined")
  end

  it "does not wait for a Not joined row" do
    expect(status_of("turkey")).to have_attributes(absent: true, first_turn: true, waited?: false)
  end
end
```

Run the file and confirm that 4 of its 7 examples fail. Commit: `Add failing tests for the first-turn word (#397)`.

## Wave 1: The word

### Task T1: Model, helper and the two views

**Files:**
- Modify: `app/models/phase.rb`, `app/helpers/seat_status_helper.rb`, `app/views/shared/_seat_status.html.erb`, `app/views/reveals/show.html.erb`, `app/views/styleguide/show.html.erb`
- Test: `spec/requests/absent_reveal_spec.rb`, `spec/requests/absent_status_spec.rb`, `spec/requests/styleguide_spec.rb`, `spec/helpers/seat_status_helper_spec.rb`, `spec/views/glyph_partials_spec.rb`

**Interfaces:**
- Consumes: T0's signatures.
- Produces: the same; the style guide list `#sg-seat-status-not-joined`. The comments on `Phase::Status` and `Phase#seat_statuses` name the new state and the phase number.

**Test cases:**
- `says Not joined with the glyph and class, on the seat page and the host page` — Given the first turn, then both pages' unheld rows read "Not joined".
- `lists an unheld power as Not joined: nobody holds it in the first turn` — and with " (the host stepped in)" after a step-in.
- `lists it as Absent: nobody holds it in a later phase` — the existing retreat and adjustment contexts of `absent_reveal_spec.rb`, moved to a phase after the first (their hard-coded `/phases/1/` paths move too); its movement context, and `absent_status_spec.rb`'s first-turn retreat case, expect "Not joined".
- `gives Not joined the glyph and class of Absent` — helper and partial, for `absent: true, first_turn: true`.
- `shows a Not joined row on the style guide` — `#sg-seat-status-not-joined`; six lists in all.

**Implements:** the row rule, the confirmation, the style guide | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.5, AC-1.6, AC-2.2, AC-3.1, AC-3.2, AC-4.1
**Depends on:** Wave 0
**Wave:** 1

## Wave 2: Proofs and live behaviour

### Task T2: Specs that name the words, and the browser proof

**Files:**
- Modify: `spec/models/status_payload_secrecy_spec.rb`, `spec/channels/seat_status_subscription_spec.rb`, `spec/requests/glyph_pages_spec.rb`, `spec/requests/reveal_spec.rb`, `spec/requests/phase_pages_spec.rb`, `spec/requests/seat_status_pages_spec.rb`, `spec/system/absent_players_spec.rb` (its "host stepped in" negative check moves to "Not joined"), `spec/system/whole_game_spec.rb` (also expects no "Not joined"), `spec/models/seat_status_broadcast_spec.rb`, `spec/support/secrecy_routes.rb` (the four reasons that list the words, and the inputs in the seat page's and the cable's)
- Create: `spec/system/not_joined_spec.rb`, `spec/system/not_joined_media_spec.rb`

**Interfaces:**
- Consumes: T1's words and classes.
- Produces: nothing.

**Test cases:**
- `says only five states, with the absent glyph and class only on an Absent or Not joined row` — the payload allowlist. It also takes a payload from a revealed game, so "Absent" stays proven, and runs the leak controls on both words.
- `changes an open seat page as a player joins, the host reveals and the host reopens` — Given an open seat page at 360 pixels, then France goes "Not joined" → "Not submitted", Turkey "Not joined" → "Absent" → "Not joined", with no visit by the spec.
- `turns a stepped-in power from Not joined, or Submitted, to Not submitted at a reissue` — the status payload before and after `reissue_seat!`, both starts.
- `sends Not joined again when the first reveal is taken back` — the payload after `reopen_latest!(1)`, which the page refresh would otherwise hide.
- `captures the list and the confirmation` (media) — first-turn seat and host pages, the confirmation, and a clip of the list turning to "Absent" at the reveal.

**Implements:** live updates and secrecy | **Satisfies:** AC-1.4, AC-1.7, AC-2.1, AC-2.3, AC-4.2, AC-4.3
**Depends on:** T1
**Wave:** 2

## Wave 3: Documents

### Task T3: Fold the rule into the system documents and delete the spec

**Files:**
- Modify: `docs/behavior/phase-lifecycle.md`, `docs/behavior/live-updates.md`, `docs/behavior/orders.md`, `docs/design-system.md`, `spec/docs/design_system_spec.rb`, `CHANGELOG.md`
- Delete: `docs/specs/397-not-joined-yet/` (in Wave 4, after the criteria are checked and the implementation review)

**Interfaces:**
- Consumes: T1's words.
- Produces: nothing.

**Test cases:**
- `lists the absent seat state … with five states in the seat status row` — `design_system_spec.rb`; the row names "Not joined" and "Absent".
- `spec/docs/doc_pointers_spec.rb` and `spec/docs/retired_specs_spec.rb` pass after the folder is deleted.

**Implements:** the lasting rules | **Satisfies:** all, as documentation
**Depends on:** T2
**Wave:** 3

## Wave 4: Integration Verification

**Implements:** all | **Satisfies:** all
**Depends on:** all earlier waves
**Wave:** 4

- Run the non-system suite and the touched system specs; let CI run the full suite on the draft pull request.
- Check every acceptance criterion against a named passing test, take the implementation review, then delete the spec folder.
