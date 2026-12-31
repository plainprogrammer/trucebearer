# Feature 397: "Not joined" before the first reveal

**Type:** bounded
**Status:** Draft
**Version:** 1.0.0
**Created:** 2026-12-31
**Branch:** `web/397-not-joined-yet`

[NEEDS CLARIFICATION: the maintainer is ruling on the word and on when it shows (option A, assumed here), and on whether the turn block's words stay as they are (assumed: they stay).]

## Problem

In the first turn, "Who has submitted" reads "Absent" against every power nobody has taken. A player who has just joined can read that as people being away, when they have not joined yet. "Absent" is right once play is under way: nobody holds the power, and the rules' defaults apply to it.

## Words

- A power is **unheld** when no phone holds its seat: it has no seat, or a seat with no token that the host made by stepping in (`docs/behavior/phase-lifecycle.md`, "Absent powers").
- The **first turn** is the game's first phase, by its number. A host's edit of the board's date does not change which phase is first. The first turn lasts until it is revealed, and is the first turn again if the host reopens it.

## Acceptance Criteria

The status list, on the seat page and on the host page:

- [ ] **AC-1.1** Given the first turn and an unheld power with no seat, with something to order When a seat holder loads the seat page, or the host loads the host page Then that row reads "Not joined", with the `absent` glyph directly before the word and the muted color "Absent" has
- [ ] **AC-1.2** Given the first turn and a power the host stepped into (an unheld seat) that has not submitted When the list is drawn Then the row reads "Not joined"; once it has submitted, "Submitted"
- [ ] **AC-1.3** Given the first turn and a held seat that has not submitted When the list is drawn Then the row reads "Not submitted", as today
- [ ] **AC-1.4** Given the first turn and an open seat page showing "Not joined" for a power When a player takes that power Then the row changes to "Not submitted" on the open page without a reload
- [ ] **AC-1.5** Given the first turn and a host who has closed joining When the list is drawn Then an unheld power still reads "Not joined"
- [ ] **AC-1.6** Given any turn and a power with nothing to order When the list is drawn Then the row reads "Nothing to do", as today
- [ ] **AC-2.1** Given the first turn and an open page with an unheld power When the host reveals Then the row reads "Absent" on that open page without a reload, whether joining is open or closed
- [ ] **AC-2.2** Given any turn after the first and an unheld power with something to order When the list is drawn Then the row reads "Absent", as today
- [ ] **AC-2.3** Given the first turn was revealed When the host reopens it Then an unheld power reads "Not joined" again, on open pages without a reload

The reveal confirmation:

- [ ] **AC-3.1** Given the first turn and an unheld power that has not submitted When the host opens the reveal confirmation Then its line reads "Not joined: nobody holds it", with " (the host stepped in)" after it when a step-in was recorded for the phase
- [ ] **AC-3.2** Given any turn after the first When the host opens the reveal confirmation Then that line reads "Absent: nobody holds it", as today

What does not change:

- [ ] **AC-4.1** Given rows that read "Not joined" When the turn block is chosen Then those powers are not waited for, exactly as for "Absent": the same heading, words and button as today
- [ ] **AC-4.2** Given any game When a status message is sent or caught up Then it holds the seven rows and nothing else; each state is one of "Nothing to do", "Submitted", "Not joined", "Absent" and "Not submitted", with the glyph for that word; and it is the same whatever orders are saved
- [ ] **AC-4.3** Given a stranger, or a game that is over or retired When any page is asked for Then the response is the same as today

## Contracts

- **One rule for a row**, first match wins: "Nothing to do" (nothing to order), "Submitted", "Not joined" (unheld, first turn), "Absent" (unheld), "Not submitted".
- **Inputs.** The list reads what it reads today (seats, submissions, position) and whether the phase is the first one. A seat holder can already tell that: the header names the phase, and the history link appears only after a reveal. Joining open or closed is not read, so the list gives away nothing new.
- **Live updates.** No new stream, message, sender or channel. A join, a reveal and a reopening already send the list.
- **The style guide** shows a "Not joined" row beside its "Absent" sample.
- **System documents** that take the lasting rule: `docs/behavior/phase-lifecycle.md` ("Absent powers" and the reveal confirmation), `docs/behavior/live-updates.md` (the state words and the payload's inputs), `docs/behavior/orders.md` ("The turn block": which rows are not waited for), `docs/design-system.md` (the "Seat status" and "Absent seat state" rows and the `absent` glyph's use).
- **Changelog.** One line under "Unreleased" in `web/CHANGELOG.md`.

## Out of Scope

- The turn block's words. In the first turn a host who submits before anyone joins still reads "The table is waiting for you" and "No one is left to submit."
- The result notes ("Nobody held Austria."), the host's Seats list ("Open", "Nobody holds this seat") and the step-in pages. None says "Absent".
- Joining, closing joining and stepping in behave as today.
- `guide/`. It is another side. `guide/index.html` says "Powers nobody plays show as Absent", and its filmed clips of the first turn show "Absent". Both need an Issue for the guide once this is released.
