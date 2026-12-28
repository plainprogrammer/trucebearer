# Feature 379: Clearer play

**Type:** architectural
**Status:** Approved
**Version:** 1.0.3
**Created:** 2026-12-28
**Last Updated:** 2026-12-28
**Branch:** `web/379-clearer-play`

The maintainer settled the product questions on 2026-12-28 ("Decisions").

---

## Problem Statement

In the maintainer's playtests players were not sure when they were meant to order or how, the screens felt crowded, and when every seat had submitted the host, who plays a seat too, did not know the table was waiting on them. The seat page never says whether the seat has submitted, its main button reads "Enter orders" even after it has, and nothing on it tells the host to reveal.

## Goals

- On every screen of a turn a seat can tell whether to order now, and how.
- A host who plays a seat learns from the seat page that no one is left to submit, with one tap to the host page.
- Each screen of a turn holds less that the player does not need at that moment.

## Non-Goals

- No phase clock, countdown, sound, vibration or push notification.
- No change to what an order is, how it is saved or submitted, or what a reveal does, except that a movement seat with no units has nothing to submit.
- No change to the order pickers' steps or choices.
- No new stream, channel, broadcast message or polling.
- No change in `mobile/` or `guide/`.

## Users and Context

**Primary users:** players at a physical table, each with a phone, and a host who plays a seat and also runs the game.
**Usage context:** phones are picked up and put down between negotiations. A player returns to whatever screen they left and must see at once what is asked of them.
**User mental model:** "Is it my turn? Am I done? What are we waiting for?"

## Discovery

### Method

A full turn was walked at 390 × 844 in headless Chrome, as a seat and as a host who holds a seat, through a movement, a retreat and an adjustment phase (37 screens, a throwaway system spec). The seven-agent playtest report was read for findings on the same screens. Two checklists were applied as reference text only: design-everyday-things (the seven stages of action, the gulfs of execution and evaluation, "remove false signals before adding true ones") and microinteractions (trigger, rules, feedback, states). `design:design-critique` and `design:ux-copy` guided the inventory and the words.

Page heights measured on the walk, in screens of 844 pixels: the seat page is about 2 screens at the first phase, 7.4 after a reveal with all seven powers, and the host page about 5 after a reveal.

### The turn walk

"Gulf of execution": the person cannot see what to do. "Gulf of evaluation": they cannot tell what happened or how things stand.

| Step | What the person wants to know | Where it fails | Gulf |
|---|---|---|---|
| Join | Which power is mine, what now | Lands on the seat page; "0 of 3 units ordered", a button, "Keep this page". Works, apart from no word on submitting | execution (slight) |
| A phase opens | Is it my turn to order | No state says so. After a reveal the page opens on the old phase's results; the count and "Enter orders" sit about 6 screens down behind "Skip to orders". The header names the new phase while the heading under it names the old one | evaluation |
| Enter orders | How do I give an order; is it done | The lead says to tap a unit; nothing says that Submit follows. "Saved" sits directly above "Not submitted" | execution, evaluation |
| Submit | Did it work; what now | A banner, "Saved" and "Submitted · 1 of 3 ordered" say it three times; none says what to do next. That a later change withdraws the submission is told nowhere | evaluation |
| Wait | Am I done; who are we waiting for | Back on the seat page, the only sign of having submitted is a row in the status list. "Enter orders" is still the primary button and "0 of 3 units ordered" still reads as unfinished | evaluation |
| All submitted (seat) | Why is nothing happening | Nothing says the table waits for the host | evaluation |
| All submitted (host, seat page) | Do I need to do anything | Nothing says so. "Host controls" is the last thing on the page, under the board check and the claim offer | both |
| Reveal (host page) | Where is Reveal; how do I get back to my seat | After phase 1 the status list and "Reveal orders" sit under the results; "Your own seat" is the last thing on the page | execution |
| Reveal while on the order screen | What now | The seat is sent to the results page: "Results", "Results: Fall 1901 · Adjustment", and "Your seat" at the bottom. No word that a new phase is open | both |
| Retreat or adjustment with nothing to order | Do I need to do anything | "None of your units was dislodged." appears below all the results | evaluation |

### Screen inventory

"Now" is whether a player needs the element at the moment they see the screen.

**Seat page** (`games#show`)

| Element | For | Now | Proposal |
|---|---|---|---|
| Header: app name, Sign in or Account | Home, account | rarely | keep (shared frame) |
| "You hold France", phase header, power badge | Where am I | yes | keep |
| Results, "Skip to orders" | Read the reveal, move the pieces | after a reveal | keep the results; remove "Skip to orders" |
| "Earlier results" | Look back | rarely | keep |
| "n of m units ordered" | Progress | when ordering | move into the turn block |
| Notices (step-in, reopened, board changed, adjustment skipped) | What changed | when present | keep, under the turn block |
| "Enter orders" | The one action | only until submitted | move into the turn block |
| Reasons for nothing to order | Why no button | yes | move into the turn block |
| "Keep this page. The host reveals…" | Orientation | no: the turn block says it in context | remove |
| "Who has submitted" (7 rows) | Who is waited for | while waiting | keep |
| "Game history" | Look back | rarely | keep |
| "Check the board" (text, units, centers, note field, hint, button) | Catch board drift | once a phase | fold behind one control |
| Claim callout | Keep the seat | once | keep |
| "Host controls" | The host's page | when all have submitted | keep, and add the turn block's button |
| Footer "About this instance" | Legal, operator | no | keep (shared frame) |

**Order screen:** heading, phase header (keep); up to five notices (drop "No adjustment phase this year", which is not about these orders); the lead sentence (add "then submit"); count and disband rule (keep); unit rows (keep); "Saved" and "Not submitted" (one line); shortfall (keep); "Submit orders, n of m ordered" (keep); "Back to your seat" (keep); "Submitted." banner (remove; the seat page says it).

**Picker step:** heading, header, draft, choices, "Saves when you pick", "Back". Each is needed. No change.

**Reveal confirmation:** needed as it is. No change.

**Host page:** name and start date, header (keep); latest results (keep); "Who has submitted" and "Reveal orders" (add the same signal above the results); "Edit the board", "Game history", draw, reopen, join code, seats, step-ins, retire (needed rarely; follow-up issue); "Your own seat" (move to the top).

**Results page:** "Results", the phase's results, "Game history", "Your seat". Add a block that says a new phase is open.

### Playtest findings on these screens

The playtest was at web-v0.3.3. Its findings on the back link, the fleet's coast, "needs a convoy", the disband note's rule number and the two removal sentences have since shipped. Still open: the number of taps for each order, convoy-only destinations among the reachable ones, "How does it get there?" for ordinary land moves, and "Absent" before the table has joined (follow-up issues below). Its note that banners sit tight against headings was seen again. Its countdown request stays a non-goal.

### What the checklists changed

- **Seven stages.** Walking "perceive, interpret, compare" for each step moved the main finding from "the button is hard to find" to "the page holds no statement of the seat's state at all", which also covers the nothing-to-order seat and the waiting player, not only the host.
- **Gulf of evaluation.** It added the results page reached from the order screen, and the unstated rule that a change withdraws a submission.
- **Remove false signals first.** It turned "add a waiting line" into first removing what claims work is left: the primary "Enter orders" after submitting, "0 of 3 units ordered" after an all-hold submission, "Saved" next to "Not submitted", and "Skip to orders". Only then is the true signal added.
- **Microinteractions.** "Settle every state" added the states the Issue did not name: nothing to order, submission withdrawn by the host, a phase reopened, a game over, and no JavaScript. "Use the least feedback that is noticed" chose one block that changes its words over a banner added to the existing elements.

## User Stories

### Story 1: Know whether to order

**As a** player
**I want** my seat page to say what is asked of me
**So that** I order when I should and stop worrying when I shouldn't

**Acceptance criteria:**

- [ ] **AC-1.1** Given an open phase where the seat has something to order and has not submitted When the seat opens its seat page Then a turn block directly under the phase header, before the results, is headed "Your turn to order", says what to do with the count of its orders, and holds the primary button "Enter orders"
- [ ] **AC-1.2** Given the seat has submitted and another row of the status list reads "Not submitted" When it opens its seat page Then the block is headed "Orders submitted", says it is waiting for the others and can change orders until the host reveals, and holds the secondary button "Change orders"
- [ ] **AC-1.3** Given no row reads "Not submitted" and the viewer is not the host When the seat page is shown to a seat that has submitted Then the block is headed "Everyone has submitted" and says it is waiting for the host
- [ ] **AC-1.4** Given a retreat or adjustment phase that gives the seat nothing to order When it opens its seat page Then the block is headed "Nothing to order", gives the reason, and holds no button
- [ ] **AC-1.5** Given the seat page is open When the rows of the status list change Then the turn block is redrawn from the server, with its count, reason and button matching the new state, and nothing else on the page changes: scroll position, a half-typed board note, the unfolded board check, focus and banners stay
- [ ] **AC-1.6** Given a game that is over or retired When the seat page is shown Then there is no turn block
- [ ] **AC-1.7** Given any load of the seat page Then the server draws exactly one state of the block, so a phone without JavaScript is correct as loaded
- [ ] **AC-1.8** Given any seat page of an open game Then it has no "Skip to orders" link, no "Keep this page" sentence and no separate "n of m units ordered" line
- [ ] **AC-1.9** Given the seat page of an open game When it loads Then the board check is folded behind a control labelled "Check the board", and it is unfolded when the seat's flag for the phase has something to say (open, dismissed or ended by an edit) or the board-changed notice shows
- [ ] **AC-1.10** Given a second change of the rows arrives while the block is being fetched Then the block ends in the state after the second change
- [ ] **AC-1.11** Given a movement phase and a seat with no units When the game is shown Then its row reads "Nothing to do", its block reads "Nothing to order" with the reason "You have no units.", it is not waited for, and a Submit from it is refused. A board edit that gives or takes a power's last unit in a movement phase tells the status list
- [ ] **AC-1.12** Given the fetch fails (no network, or any answer that holds no turn block of the same phase) Then the page stays exactly as it was, with no error page, and the next change tries again
- [ ] **AC-1.13** Given the player taps a link or sends a form while the block is being fetched Then the tap or the form goes through
- [ ] **AC-1.14** Given the block says the seat is waiting for others Then it links down to "Who has submitted"

### Story 2: Know how to order, and that it is done

**As a** player
**I want** the order screen to say how to finish
**So that** I don't leave with orders I never submitted

**Acceptance criteria:**

- [ ] **AC-2.1** Given an order screen with something to order Then its lead sentence, for each of the four kinds (movement, retreat, build, disband), says that submitting follows
- [ ] **AC-2.2** Given the seat has not submitted Then the submit bar shows one state line, "Saved, not submitted yet" ("Not saved, not submitted" after a refused save), the shortfall sentence when there is one, "Submit orders" with its count, and the way back
- [ ] **AC-2.3** Given the seat has submitted Then the bar shows "Submitted · n of m ordered. If you change an order, submit again.", the shortfall when there is one, and the way back, and no "Saved" line
- [ ] **AC-2.9** Given a submitted seat whose pick is refused (nothing stored, still submitted) Then the line reads "Not saved. Submitted · n of m ordered."
- [ ] **AC-2.4** Given a form is being sent from the order screen Then "Saving…" is shown in place of the whole state line. A picker step's "Saves when you pick" is unchanged
- [ ] **AC-2.5** Given a seat on its own order screen When its Submit is accepted Then it lands on its seat page, which shows the turn block for the new state; no "Submitted." banner is added
- [ ] **AC-2.6** Given the host stepped into another seat When it submits for that seat Then it stays on that seat's order screen with its "Submitted." banner, as today, because no seat page of that seat exists for the host
- [ ] **AC-2.7** Given a Submit that is refused Then the order screen is drawn again with the refusal, as today
- [ ] **AC-2.8** Given an order screen in a phase after a skipped adjustment Then it does not carry the "No adjustment phase this year" note; the seat page and host page still do

### Story 3: The host learns the table is waiting

**As a** host who holds a seat
**I want** my seat page to tell me when no one is left to submit
**So that** the table doesn't sit waiting on me

**Acceptance criteria:**

- [ ] **AC-3.1** Given no row of the status list reads "Not submitted" When the host opens their seat page Then the turn block is headed "The table is waiting for you", says no one is left to submit, and holds the primary button "Go to host controls", which opens the host page in one tap. A host with nothing to order also gets the reason (AC-1.4), above that sentence
- [ ] **AC-3.2** Given the host's seat page or host page is open while a seat still has to submit When the last one submits Then the block of AC-3.1 or AC-3.6 appears with no action by the host
- [ ] **AC-3.3** Given the host's phone was asleep when the last seat submitted When it wakes and reconnects Then the block shows AC-3.1
- [ ] **AC-3.4** Given AC-3.1 holds and the host has orders of their own Then the block also links to their own order screen in running text
- [ ] **AC-3.5** Given the block said the table was waiting When any row turns to "Not submitted" (a changed order, a board edit, a reissue, a join) Then the block stops saying so with no action by the host
- [ ] **AC-3.6** Given no row reads "Not submitted" When the host page is shown Then a block above the results is headed "The table is waiting for you" and its button "Review and reveal" opens the reveal confirmation; otherwise the host page has no such block
- [ ] **AC-3.7** Given a browser that holds the host's own seat When it opens the host page Then "Your own seat" is above the results, not at the foot of the page
- [ ] **AC-3.8** Given a viewer who is not the host Then no page they can read, the style guide aside, holds "The table is waiting" or a link to the host page
- [ ] **AC-3.9** Given exactly one row reads "Not submitted", it is the viewer's own, and another row reads "Submitted" Then the block is headed "Everyone else has submitted" (for the host, "The table is waiting for your orders") and holds "Enter orders"

### Story 4: Know what to do after a reveal

**Acceptance criteria:**

- [ ] **AC-4.1** Given a seat on one of its results pages (`/phases/<n>/results`) of a game with a phase open When the page loads Then a block above the results is headed "<Phase title> is open" and its button "Go to your seat" opens the seat page. The host's results pages and the replaced results do not carry it, and the page is not live, so the heading names the phase open when it loaded
- [ ] **AC-4.2** Given a game that is over or retired Then the results page has no such block
- [ ] **AC-4.3** Given a page with the layout's flash banner at 390 pixels wide Then the gap between the banner and the content below it is at least `--space-4`

## Functional Requirements

### FR-1: One definition of "no one is left to submit"

**Must:**
- Mean: the status list has no row that reads "Not submitted". "Absent" and "Nothing to do" rows are not waited for.
- Be read from the same seven statuses the list is drawn from, on load and after every change.

**Must not:**
- Count, name or imply any order.

### FR-2: The block follows the list

**Must:**
- Draw the block on the server, one state per load.
- When the rows of the list change on an open seat page or host page, fetch that page through its own authorized request and replace the turn block alone with the one in the answer. A catch-up that carries the same rows fetches nothing.
- Fetch again when the rows changed during a fetch, and apply an answer only to a page still showing the same phase.
- Say the block's heading to a screen reader when it changes.
- Fit the stylesheet folder under its 34,816-byte cap (34,012 today, so 804 to spend on the block, the fold and the banner gap). A design that cannot fit is raised with numbers.

**Must not:**
- Navigate, reload the page or show an error because of a fetch.
- Add a stream, a channel, a broadcast message, a route or a timer, or change the status message.
- Show two states at once.

## Design and Contracts

### The turn block and the host signal

- **Trigger.** A system trigger only: a page load, or the status list changing (which fetches the block again). The person does nothing.
- **Rules.** One state, chosen in this order: the game is over (no block); the host and no one left to submit (host waiting); nothing to order; only this seat left; not submitted; submitted with no one left; submitted.
- **Feedback.** The block's heading, one or two sentences and at most one button. No motion, colour change or sound.
- **Loops and modes.** None.
- **Why fetch the block.** Its count, its reason for nothing to order and its order link all come from the server. A board edit can change each of them and sends only the seven rows, so wording switched in the browser would be stale.
- **Why not reload the page.** A reload on every change can be dropped while another is in flight (leaving an old state for good), cancels a tap or a form the player has started, shows an error page when the network fails for a moment, and clears a half-typed board note. Fetching the page and taking only the block does none of these.
- **What stays as today.** A reveal, reopening, draw or retirement still refreshes the whole page. A seat that was reissued keeps its old page, because the answer it gets holds no block. A movement-phase board edit that changes no row redraws nothing, so a count can be stale until the next load, as the count line is today.
- **Cost.** One page request for each open seat and host page for each change of the rows, accepted for a table of seven phones.

| State | Who | Heading | Words | Button |
|---|---|---|---|---|
| Nothing submitted, or not this seat | seat | Your turn to order | "Order your units, then submit. 0 of 3 ordered." (retreat: "Order your dislodged units, then submit. …"; build: "Choose your builds, then submit. 0 of 1 chosen."; disband: "Choose your disbands, …") | Enter orders (primary) |
| Only this seat left | seat | Everyone else has submitted | the same words | Enter orders |
| Only this seat left | host, own seat | The table is waiting for your orders | the same words | Enter orders |
| Some submitted, this seat among them | seat | Orders submitted | "Waiting for the others. You can change your orders until the host reveals. See who has submitted." (the last sentence links down to the list) | Change orders |
| All submitted | seat, not host | Everyone has submitted | "Waiting for the host to reveal." | Change orders |
| Nothing to order | seat | Nothing to order | the reason, then "Wait for the host to reveal." | none |
| All submitted | host, seat page | The table is waiting for you | when the seat has nothing to order, the reason first; then "No one is left to submit. Reveal when you're ready." plus "Change your own orders" as a link when the seat has orders | Go to host controls (primary) |
| All submitted | host page | The table is waiting for you | "No one is left to submit." | Review and reveal (primary) |
| Host away | host | the sleeping phone is unchanged | on waking, the catch-up's rows differ and the block is redrawn | |
| Phase revealed | all | | the reveal's refresh draws the block for the new phase, above the new results | |
| Reopened | all | the state the kept submissions give, which may be "all submitted" | the reopening notice stays under the block | |
| Submission withdrawn | seat | Your turn to order | | Enter orders |

"Absent" rows are not waited for, though the reveal page still lists them under "These powers have not submitted", each as "Absent: nobody holds it".

### The submit bar

- **Trigger.** "Submit orders" (tap). It shows its count.
- **Rules.** Unchanged: all or nothing; fewer orders than units or builds is allowed; a later change withdraws the submission.
- **Feedback.** "Saving…" while sending; then the seat page's turn block. Refused: the order screen with the sentence and the "Not saved" line. No answer (offline): Turbo leaves the page as it was, so the line still reads "not submitted", which is the safe side.
- **States.** Not submitted, sending, submitted, refused (before or after submitting), nothing to order (no bar, only the way back).

### Mockups

Drawn on the real pages at 390 × 844 with the real stylesheet, in `web/tmp/379-mockups/` (git-ignored): `overview.png`, and `m1` to `m10` singly. Where a mockup's words differ from the state table ("Everyone who joined has submitted" in `m3` and `m6`, a sentence under the heading in `m8`), the table and AC-4.1 rule.

### Interface Contracts

- `PUT /games/<id>/phases/<n>/orders` with `submit=1`, accepted, on a seat's own URL: 303 to `/games/<id>`. Every other answer is unchanged: a save without submit and a stepped-in submit redirect to their order screen.
- No new route. The data model does not change.

## Non-Functional Requirements

### Performance

- A load of the seat or host page makes no more queries for the block than one reading of the seven statuses, which both already make.

### Security

- The block tells a seat only what its own page already shows: its own duties, its own submission and count, and the seven rows. The host's block says only that no row reads "Not submitted".
- One new sanctioned difference for the invariance sweep: another viewer's turn block and the host page's block can change when a seat's submitted state changes. The sweep gains a world in which every other seat has submitted, so England's submission is the last, and asserts that outside `#seat-status` only the block differs, between the fixed wordings of the state table.
- The results page's block holds only the open phase's title.

### Reliability

- Without JavaScript every state is correct on load.
- Two devices on one seat: each redraws its block when the seat's row changes. A change that leaves every row as it was (an order saved by an unsubmitted seat) redraws nothing, as today.
- A missed status message is repaired by the next one or by a reload, as for the list.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| The status message is missed | The page stays as it was; the next message or a reload corrects it |
| The fetch fails | The list shows the new rows and the block the old state until the next change, a reconnected stream or a reload |
| The host's account is signed out on the seat page | No host block; the seat's own states show |
| Submit after the reveal | The "already revealed" page, as today |
| Submit after the game is retired | The retired page, as today |
| The host submits for the last missing seat through a step-in | The order screen they stay on has no block; their seat page and host page show it when opened |
| A seat opens its seat page in a native shell | The same block; its button routes as any link |

## Documented rules this changes

The shipping pull request folds the new rules into: `orders.md` (the count line, "Saved", the submit bar, staying on the order screen, the 303 target, the lead), `phase-lifecycle.md` (the skipped note on the order screen; who is waited for), `results-and-history.md` (the skip link), `secrecy.md` (the sanctioned differences), `live-updates.md` (the block that is redrawn on a change of the list; the two paragraphs that say catching up needs no JavaScript and reject a script that reloads on a change; when a board edit tells the list), `board.md` (the fold), `design-system.md` (the turn block as a component of its own, with a style-guide sample; the submit bar), and the reasons in `spec/support/secrecy_routes.rb`.

## Decisions

The maintainer's choices, 2026-12-28:

1. The "when to order" cue is a block under the phase header on the seat page, above the results. No button is pinned in the action area.
2. An accepted Submit from a seat's own order screen lands on its seat page.
3. The host signal is that block, on the seat page and above the results on the host page. No banner on other pages.
4. The order screen's bar has one state line, no "Saved" once submitted and no "Submitted." banner (a stepped-in host, who stays on that screen, keeps the banner); the skipped-adjustment note leaves that screen; its lead says that submitting follows.
5. The seat page loses "Skip to orders", "Keep this page" and the count line, and the board check is folded. Results stay as they are.
6. Only rows that read "Not submitted" are waited for, while joining is open too.
7. The words are those of the state table above.
8. This pull request ships the four stories. The follow-ups below are filed when it is drafted.
9. A seat with no units in a movement phase reads "Nothing to do": it is not waited for and cannot submit.
10. When only one seat is left, its block says so.
11. The waiting block links down to "Who has submitted"; the list stays where it is.
12. The iOS shell check is filed as a `mobile` issue with the other follow-ups.

## Out of Scope (Future Considerations)

Follow-up issues, filed when the pull request is drafted:

1. `web`: the length of the seat and host pages after a reveal (folding results, own power first, the host page's rarely used controls).
2. `web`: what "Absent" says before the table has joined.
3. `web`: fewer screens for each order (taps, convoy-only destinations, "How does it get there?").
4. `guide`: re-film the player and host scenes that show the seat page and Submit, and reword the capture scripts and captions that read "Keep this page", "Enter orders" and "Submitted" (`guide/capture/scenes/`).

5. `mobile`: a check in the iOS shell that landing on the seat page after Submit pops back to it (the library's stack rule, `mobile/docs/navigation.md`), from the order screen and from the list drawn inside the picker's sheet after a refused pick, and that the block redraws under an open sheet.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-28 | Approved |
| 1.0.1 | 2026-12-28 | AC-3.9 also needs another row that reads "Submitted", so a table with one player is not told that everyone else has submitted |
| 1.0.2 | 2026-12-28 | A host with nothing to order keeps the reason in the waiting block (AC-3.1), which the state table had dropped against AC-1.4 |
| 1.0.3 | 2026-12-28 | A failed fetch is also made again when a stream reconnects, or a phone that woke after the last submission could keep the old block against AC-3.3 |
