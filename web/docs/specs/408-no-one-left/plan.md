# Implementation Plan: What the turn block says before the table has joined

**Goal:** While a row reads "Not joined", the turn block stops saying that everyone is in.
**Spec:** web/docs/specs/408-no-one-left/spec.md
**Created:** 2027-01-01

## Global Constraints

- "Still filling" is decided in one place, from the seven statuses only; the seat page and the host page both ask it.
- No second way to tell the first turn, no read of whether joining is open, and no new query, stream, message, route or timer.
- The reveal, its buttons and each block button's target and look do not change.
- The change stays inside the turn block: no page layout and no order screen (#396, #398).
- The words are exactly those of the spec's "Words" table.
- Merge `origin/main` before writing code. Commands run in `web/`: `mise x -- bundle exec rspec <files>` (0 failures) and `mise x -- bundle exec rubocop` (no offenses). The full suite and all of `spec/system` wait for the slot.

## Review Focus

1. **The host keeps "waiting for your orders".** Only a player's "Everyone else has submitted" goes. Pinned in T0: "the last seat, filling".
2. **Nothing to order.** A player still reads "Nothing to order"; an idle host reads the reason, then the sentences. Pinned in T1: "idle host, filling".
3. **Only "Not joined" rows count.** "Absent" rows in a later turn change nothing; a reopened first turn gets the new words. Pinned in T0 ("later turn") and T1 ("reopened first turn").
4. **Open phones.** The last join empties the host page's block and redraws both seat pages without a reload. Pinned in T2: "the last power joins".
5. **Secrecy.** The block's words stay equal across games with different orders. Pinned in T1: the order secrecy sweep.

## Wave 0: Contracts and Stubs

### Task T0: Contracts and stubs

**Implements:** Words, Contracts
**Files:** `web/app/models/turn_block.rb`, `web/spec/models/turn_block_spec.rb`
**Interfaces:**
- Consumes: `Phase::Status#absent`, `Phase::Status#first_turn`.
- Produces: `TurnBlock.still_filling?(statuses) -> Boolean`; new states `:table_filling` (the host) and `:joined_in` (a player who has submitted).

**Test cases:** in the block below. The helper `statuses` gains `first_turn:` (default false, so today's cases stand).

**Depends on:** nothing
**Wave:** 0

```ruby
# turn_block.rb, stub
def self.still_filling?(statuses) = false

# turn_block_spec.rb: statuses(first_turn: false, **rows) passes first_turn to each Status; state(rows, idle:, host:, first_turn:)
it "is still filling only with an absent row in the first turn" do
  expect(TurnBlock.still_filling?(statuses(first_turn: true, england: :sub))).to be(true)
  expect(TurnBlock.still_filling?(statuses(england: :sub))).to be(false)
end

it "tells the host and a player apart when a filling table has no one left" do
  rows = { england: :sub, france: :sub }
  expect(state(rows, first_turn: true, host: true)).to eq(:table_filling)
  expect(state(rows, first_turn: true)).to eq(:joined_in)
  expect(state({ england: :nil, france: :sub }, first_turn: true, idle: true, host: true)).to eq(:table_filling)
  expect(state({ england: :nil, france: :sub }, first_turn: true, idle: true)).to eq(:idle)
end

it "the last seat, filling: a player is told it is their turn, the host that the table waits" do
  rows = { england: :out, france: :sub }
  expect(state(rows, first_turn: true)).to eq(:turn)
  expect(state(rows, first_turn: true, host: true)).to eq(:last)
end

it "later turn: absent rows change no state" do
  expect(state({ england: :sub }, host: true)).to eq(:table_waiting)
  expect(state({ england: :sub })).to eq(:all_in)
  expect(state({ england: :out, france: :sub })).to eq(:last)
end

it "says today's states in a first turn with every seat joined" do
  full = RulesEngine.powers.to_h { |power| [ power.id.to_sym, :sub ] }
  expect(state(full, first_turn: true)).to eq(:all_in)
  expect(state(full, first_turn: true, host: true)).to eq(:table_waiting)
end
```

Run the model spec: the first three new cases FAIL; the last two are guards and pass already. Commit: `test(408): add contract tests`.

## Wave 1: The words

### Task T1: Choose and write the words

**Files:**
- Modify: `web/app/models/turn_block.rb`, `web/app/helpers/turn_block_helper.rb`, `web/app/views/hosts/show.html.erb` (the one `host_turn_words` call)
- Test: `web/spec/requests/turn_block_spec.rb`, `web/spec/requests/order_secrecy_spec.rb`, `web/spec/requests/orders_spec.rb`

**Interfaces:**
- Consumes: T0.
- Produces: `TurnBlockHelper#host_turn_words(game:, phase:, statuses:) -> Hash`.

**Test cases:** only four existing cases say words that now need a full table ("everyone has submitted", "everyone else", "tells the host the table is waiting" and the non-host sweep): they seat and submit all seven, which pins AC-3.1. The others stay on three seats and pin AC-3.3 and AC-2.3. The idle-host case stays as it is: its board leaves the unheld powers no units, so no row reads "Not joined", and an idle seat cannot submit. New cases, on the three-seat table (a power with no unit on a rewritten board reads "Nothing to do", not "Not joined"):
- "host page, filling": Given all three submitted, when the host page loads, then the heading, the one sentence pair and "Review and reveal" of AC-1.1.
- "host seat, filling": same table, then AC-1.2 with the "Change your own orders" link.
- "idle host, filling": Given the host's units edited away and a unit kept for Austria, which nobody holds, then the reason, the sentences, no link (AC-1.3).
- "player submitted, filling": then AC-2.1 with the secondary "Change orders".
- "player last, filling": then "Your turn to order" (AC-2.2); the host in the same place reads AC-2.3.
- "reopened first turn": Given phase 1 revealed and reopened, then AC-1.1 again (AC-1.4).
- "later turn": Given the starting board revealed (`phase.reveal!`, so the unheld powers keep their units and read "Absent") and all in, then today's host and player words (AC-3.2).
- "closed joining": Given joining closed, then the host page and player words are unchanged (AC-4.3).
- Secrecy sweep and `orders_spec`: pinned strings take the new words where the table is not full.

**Implements:** Words, Contracts | **Satisfies:** AC-1.1 to AC-1.4, AC-2.1 to AC-2.3, AC-3.1 to AC-3.3, AC-4.3
**Depends on:** Wave 0
**Wave:** 1

## Wave 2: Open phones and documents

### Task T2: Live redraw and pull request media

**Files:**
- Modify: `web/spec/system/turn_block_live_spec.rb`, `web/spec/system/clearer_play_media_spec.rb`
- Create: `web/spec/system/not_everyone_joined_media_spec.rb`

**Interfaces:**
- Consumes: T1's words.
- Produces: nothing.

**Test cases:** existing live cases that wait on "everyone" words seat and submit all seven. Two stay on three seats: "fits the block", so the longer new words are measured at 320 pixels, and "ends in the state after several changes", whose board edit would withdraw the extra submissions (its comment on the held answer changes). New:
- "the last power joins": Given six seats submitted and the host page, host seat page and a player page open, when the seventh is taken, then the host block empties and both seat pages read "Orders submitted" with "Waiting for the others." (AC-4.1).
- "the last joined seat submits": Given the three pages open with one seat still to submit, when it submits, then each reads its row of "Words" (AC-4.2).
- Media: phone pictures of the host page, host seat and player seat, and a short clip of the last join.

**Implements:** Words | **Satisfies:** AC-4.1, AC-4.2
**Depends on:** T1
**Wave:** 2

### Task T3: Documents

**Files:**
- Modify: `web/docs/behavior/orders.md` ("The turn block": the four rows, the host page paragraph and the three "Rules that follow"), `web/CHANGELOG.md` ("Unreleased")

**Interfaces:**
- Consumes: T1's words.
- Produces: nothing.

**Test cases:**
- "documents": Given the edits, when `spec/docs` runs, then 0 failures.

**Implements:** Contracts | **Satisfies:** AC-1.1, AC-2.1
**Depends on:** T1
**Wave:** 2

## Wave 3: Integration Verification

**Implements:** Words, Contracts | **Satisfies:** AC-1.1 to AC-4.3
**Depends on:** All earlier waves
**Wave:** 3

- Targeted specs and rubocop; run both media specs once with `MEDIA=1`, since the suite skips them; then ask for the slot and run the full suite.
- Opus implementation review.
- Fold nothing more than T3, delete `web/docs/specs/408-no-one-left/`, push, draft pull request, `bin/pr-media`.
