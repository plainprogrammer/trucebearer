# Feature 408: What the turn block says before the table has joined

**Type:** bounded
**Status:** Approved
**Version:** 1.0.0
**Created:** 2027-01-01
**Branch:** `web/408-no-one-left`

## Problem

In the first turn, a power nobody holds is not waited for, so the turn block says "No one is left to submit" or "Everyone has submitted" while players have simply not sat down. A new host is led to reveal, and the first turn then plays without those players.

## Words

A table is **still filling** when some row of "Who has submitted" reads "Not joined". That row is read from the same seven statuses as the list (`docs/behavior/phase-lifecycle.md`, "Absent powers"), so it can only happen in the first turn. "The host" means the viewer is the host, as in `docs/behavior/orders.md`, "The turn block": a browser that holds the host's seat but is not signed in to the host's account reads the player's words.

| Who and when, in a table still filling | Heading | Words | Button |
|---|---|---|---|
| Host, no row reads "Not submitted", host page | Not everyone has joined | "Everyone who has joined has submitted. If you reveal now, the first turn plays without the rest." | Review and reveal |
| Host, no row reads "Not submitted", seat page | Not everyone has joined | the same sentences, with "Change your own orders" as a link after them when the seat has something to order, or with the reason it has nothing to order before them | Go to host controls |
| Not the host, submitted, no row reads "Not submitted" | Orders submitted | "Everyone who has joined has submitted. Waiting for the host to reveal." | Change orders |
| Not the host, only this seat reads "Not submitted" and another reads "Submitted" | Your turn to order | what to do, with the count, as today | Enter orders |

Each button keeps its target and its primary or secondary look.

The order in which a state is chosen does not change: the host's "no row reads Not submitted" comes before "Nothing to order", and a player with nothing to order reads "Nothing to order" whether the table is still filling or not. Every state outside the four rows above keeps today's heading, words and button.

## Rules that follow

- **Closed joining changes no word.** A host who closed joining with powers not joined reads the same words, which stay true. Words that depended on joining would go stale on an open phone, because closing sends no status message.
- **"Submitted" counts a power with nothing to order as done,** since the table does not wait for it. In the first turn that needs an edit of the board; where the edit leaves no joined power with anything to order, the sentence is shown though nothing was submitted.
- **"Without the rest" means the players.** A power the host stepped into and saved orders for, without submitting, still reads "Not joined", and the reveal carries those orders out, as it does today.

## Acceptance Criteria

In each, "first turn" is the game's first phase, unrevealed, in a game that is not over.

### Story 1: the host is not led to reveal early

- [ ] **AC-1.1** Given the first turn, a row reading "Not joined" and no row reading "Not submitted" When the host opens the host page Then the block is headed "Not everyone has joined", reads "Everyone who has joined has submitted. If you reveal now, the first turn plays without the rest." and has the primary button "Review and reveal", which opens the reveal confirmation.
- [ ] **AC-1.2** Given the same table and a host seat with something to order When the host opens their seat page Then the block has the same heading and sentences, followed by the link "Change your own orders", and the primary button "Go to host controls".
- [ ] **AC-1.3** Given the same table and a host seat with nothing to order When the host opens their seat page Then the block reads the reason first, then the same sentences, and has no link to orders.
- [ ] **AC-1.4** Given a revealed first turn that the host then reopened, with a row reading "Not joined" and none reading "Not submitted" When the host opens the host page Then the block reads as in AC-1.1.

### Story 2: a player is not told everyone is in

- [ ] **AC-2.1** Given the first turn, a row reading "Not joined", no row reading "Not submitted" and a viewer who is not the host, whose seat has submitted When the seat page is opened Then the block is headed "Orders submitted", reads "Everyone who has joined has submitted. Waiting for the host to reveal." and has the secondary button "Change orders".
- [ ] **AC-2.2** Given the first turn, a row reading "Not joined", and a viewer who is not the host, whose seat is the only one reading "Not submitted" while another reads "Submitted" When the seat page is opened Then the block is headed "Your turn to order", with the count and the button "Enter orders".
- [ ] **AC-2.3** Given the same table where that last seat is the host's When the host opens their seat page Then the block is headed "The table is waiting for your orders", as today.

### Story 3: nothing else changes

- [ ] **AC-3.1** Given the first turn with no row reading "Not joined" (every power is held, has been submitted for through a step-in, or has nothing to order) When any seat page or the host page is opened Then the block says what it says today.
- [ ] **AC-3.2** Given a later turn with rows reading "Absent" When any seat page or the host page is opened Then the block says what it says today.
- [ ] **AC-3.3** Given the first turn and a row reading "Not joined" When a seat is in a state outside the four rows of "Words" (not submitted while another is not either, or while no other row reads "Submitted"; submitted while another is not; a player with nothing to order) Then the block says what it says today.

### Story 4: the words stay true on an open phone

- [ ] **AC-4.1** Given the host page, the host's seat page and another seat's page open, both seats with something to order and submitted, and one power not joined When that power is joined Then without a reload the host page's block empties, and both seat pages read "Orders submitted" with "Waiting for the others."
- [ ] **AC-4.2** Given the host page, the host's seat page and another seat's page open with a power not joined and one seat still to submit When that seat submits Then without a reload each reads its row of "Words".
- [ ] **AC-4.3** Given a table still filling When the host closes joining and the pages of AC-1.1 and AC-2.1 are loaded again Then each reads the same heading and words as before.

## Contracts

- "Still filling" is decided in one place, from the seven statuses only, using the "first turn" and "nobody holds it" facts the list already uses. The seat page and the host page both ask it. There is no second way to tell the first turn, no read of whether joining is open, and no new query, stream, message, route or timer.
- The block stays a function of the viewer's own seat and of what the list on the same page shows, so the secrecy rules and their proof are unchanged. The sweep that pins the block's words takes the new words.
- `docs/behavior/orders.md`, "The turn block", says when each message shows, the rules above included. `CHANGELOG.md` has a line under "Unreleased".

## Out of Scope

- The reveal: whether it is offered, its buttons, the confirmation page and what a reveal does.
- The status list and its words.
- Page layout (#396) and the order screens (#398).
- The guide, which quotes today's words and films first turns with three and four seats. The coordinator files its Issue.
