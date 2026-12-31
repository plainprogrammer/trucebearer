# Feature 397: "Not joined" before the first reveal

**Type:** bounded
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-31
**Branch:** `web/397-not-joined-yet`

## Problem

In the first turn, "Who has submitted" reads "Absent" against every power nobody has taken. A player who has just joined can read that as people being away, when they have not joined yet. "Absent" is right once play is under way: nobody holds the power, and the rules' defaults apply to it.

## Words

- A power is **unheld** when no phone holds its seat: it has no seat, or a seat with no token that the host made by stepping in (`docs/behavior/phase-lifecycle.md`, "Absent powers").
- The **first turn** is the game's first phase, by its number. A host's edit of the board's date does not change which phase is first. The first turn lasts until it is revealed.
- **A reopening of the first phase takes the first reveal back.** The first phase is open again, so it is the first turn again: an unheld power reads "Not joined" in the list and on the reveal confirmation, until the host reveals once more. This holds even if someone saw "Absent" in between, because the results that applied the rules' defaults are taken back with the reveal.

## Acceptance Criteria

The status list, on the seat page and on the host page:

- [ ] **AC-1.1** Given the first turn and an unheld power with no seat, with something to order When a seat holder loads the seat page, or the host loads the host page Then that row reads "Not joined", with the `absent` glyph directly before the word and the `seat-status__absent` class (the muted color "Absent" has)
- [ ] **AC-1.2** Given the first turn and a power the host stepped into (an unheld seat) that has not submitted When the list is drawn Then the row reads "Not joined"; once it has submitted, "Submitted"
- [ ] **AC-1.3** Given the first turn and a held seat that has not submitted When the list is drawn Then the row reads "Not submitted", as today
- [ ] **AC-1.4** Given the first turn and an open seat page showing "Not joined" for a power When a player takes that power Then the row changes to "Not submitted" on the open page without a reload
- [ ] **AC-1.5** Given the first turn and a host who has closed joining When the list is drawn Then an unheld power still reads "Not joined"
- [ ] **AC-1.6** Given any turn and a power with nothing to order When the list is drawn Then the row reads "Nothing to do", as today
- [ ] **AC-1.7** Given the first turn and a power that reads "Not joined" or "Submitted" from an unheld seat When the host reissues that seat Then the row reads "Not submitted", on open pages without a reload
- [ ] **AC-2.1** Given the first turn, an open page with an unheld power, and a reveal that opens a phase in which that power has something to order When the host reveals Then the row reads "Absent" on that open page without a reload, whether joining is open or closed
- [ ] **AC-2.2** Given any turn after the first and an unheld power with something to order When the list is drawn Then the row reads "Absent", as today
- [ ] **AC-2.3** Given the first turn was revealed When the host reopens it Then an unheld power reads "Not joined" again, on open pages without a reload

The reveal confirmation:

- [ ] **AC-3.1** Given the first turn and an unheld power that has not submitted When the host opens the reveal confirmation Then its line reads "Not joined: nobody holds it", with " (the host stepped in)" after it when a step-in was recorded for the phase
- [ ] **AC-3.2** Given any turn after the first When the host opens the reveal confirmation Then that line reads "Absent: nobody holds it", as today

What does not change:

- [ ] **AC-4.1** Given rows that read "Not joined" When the turn block is chosen Then those powers are not waited for, exactly as for "Absent": the same heading, words and button as today
- [ ] **AC-4.2** Given any game When a status message is sent or caught up Then it holds the seven rows and nothing else; the `absent` glyph and the `seat-status__absent` class are on exactly the "Absent" and "Not joined" rows; each state is one of "Nothing to do", "Submitted", "Not joined", "Absent" and "Not submitted", with the glyph for that word; and it is the same whatever orders are saved
- [ ] **AC-4.3** Given a stranger, or a game that is over or retired When any page is asked for Then the response is the same as today

## Contracts

- **One rule for a row**, first match wins: "Nothing to do" (nothing to order), "Submitted", "Not joined" (unheld, first turn), "Absent" (unheld), "Not submitted".
- **Inputs.** The list reads what it reads today (seats, submissions, position) and the phase's number, only to ask whether it is the first. Joining open or closed is not read.
- **What it gives away.** A seat holder and the host learn nothing new: their pages already carry the phase number (in the turn block's place and the order link). A holder of a leaked status-stream name (`docs/behavior/live-updates.md`, "Live status") learns one new fact, that a game with a "Not joined" row has not had its first reveal.
- **Live updates.** No new stream, message, sender or channel. A join, a reissue, a reveal and a reopening already send the list.
- **Screen readers.** The word is the only text, because the glyph is hidden. At the first reveal the polite live list now announces the rows that turn from "Not joined" to "Absent", which it did not before; this is accepted.
- **The style guide** shows a "Not joined" row beside its "Absent" sample, and its prose names both words.
- **System documents** that take the lasting rule: `docs/behavior/phase-lifecycle.md` ("Absent powers" and the reveal confirmation), `docs/behavior/live-updates.md` (the state words and the payload's inputs), `docs/behavior/orders.md` ("The turn block": which rows are not waited for), `docs/design-system.md` (the "Seat status" and "Absent seat state" rows, which count the states, and the `absent` glyph's table row and notes). `docs/behavior/secrecy.md` needs no change.
- **Proofs that list the words** and so change with them: the route table's reasons (`spec/support/secrecy_routes.rb`), the status payload allowlist and the design document's state count (`spec/docs/design_system_spec.rb`).
- **Changelog.** One line under "Unreleased" in `web/CHANGELOG.md`.

## Out of Scope

- The turn block's words, which have an Issue of their own (#408). In the first turn, above rows that say "Not joined", a host who submits before anyone joins still reads "The table is waiting for you" and "No one is left to submit.", and once every joined player has submitted a seat reads "Everyone has submitted" (and the last one waited for, "Everyone else has submitted").
- The result notes ("Nobody held Austria."), the host's Seats list ("Open", "Nobody holds this seat") and the step-in pages. None says "Absent". On the host page a power can read "Not joined" in the list and "Open" or "Nobody holds this seat" in the Seats list (the second once joining is closed or after a step-in), and after the first turn "Absent" beside "Open" while joining is open, as today. Each pair is true at once.
- Joining, closing joining and stepping in behave as today.
- `guide/`. It is another side. `guide/index.html` says "Powers nobody plays show as Absent", and its filmed clips of the first turn show "Absent". Both need an Issue for the guide once this is released.
