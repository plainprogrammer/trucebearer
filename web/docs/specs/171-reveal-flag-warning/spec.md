# Feature 171: Warn on the reveal screen when a board flag is open

**Status:** Draft
**Version:** 0.1.0
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #171 (follow-up to #49: spec 049, Open Question 1)
**Branch:** `web/171-reveal-flag-warning`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 0.1.0 | 2026-12-01 | First draft, for review and Gate A |

## Problem Statement

A player can flag that the app's board doesn't match the table (spec 049). The host sees one banner for each open flag on the host page, then taps "Reveal orders". The reveal screen is the last place to stop: after it, the phase is adjudicated against the board the app holds, and a wrong board gives a wrong result that is read aloud. Today the reveal screen says nothing about an open flag, so a host who opens it from a link, a second tab or memory can reveal against a board a player has said is wrong. Spec 049 left this as Open Question 1 and decided on a follow-up Issue; this is it.

The warning only warns. The table may have settled the matter aloud, or the host may know the board is right, so the reveal must still work with flags open.

## Goals

- The reveal screen names each open flag of the phase above the reveal button: the power, when it was raised and the player's note (D1).
- Each flag links to the position editor and has a Dismiss button, built from the component spec 049 already made, with no new CSS (D2).
- Dismiss pressed on the reveal screen brings the host back to the reveal screen (D3).
- The reveal works exactly as before with flags open, and a reveal never ends a flag (D4).
- The note stays on host-only pages, and the warning shows no order (D5).

## Non-Goals

- Blocking or delaying the reveal, asking for a second confirmation, or counting flags in the button.
- A flag warning anywhere else: the seat pages, the results pages and the reopening and draw confirmations are unchanged.
- A live push of a new flag to a reveal screen that is already open (D6).
- Any change to how a flag is raised, ended or recorded, to the position editor, or to the game history.
- A new component, color, glyph or token.

## Users and Context

**Primary user:** the host, on a phone about 360 pixels wide, about to read the orders aloud, who should hear "a player says the board is wrong" before the orders are final.
**Usage context:** the moment between "everyone has submitted" and the tap on "Reveal orders".
**User mental model:** "The app tells me someone flagged the board. I can fix it, dismiss it, or reveal anyway."

## Decisions

**D1. What the reveal screen shows.** When the open phase has at least one open flag (spec 049 D5), the confirmation page's body begins with one section, before the lead sentence about locking and before the list of powers that have not submitted, so it sits above the "Reveal orders" button.

- It has a heading, a lead sentence, and one `.drift-flag` block for each open flag, in power order (the host page's own reader, `BoardFlag.open_in`).
- With no open flag, or only flags that have ended, nothing is drawn and the page is exactly as before.
- The page is the open phase's only: for a revealed phase the page already redirects, and an over game has no open phase, so no flag shows there.

**D2. The block is spec 049's, reused.** Each flag is drawn by the partial `board_flags/_drift_flag`, which stays its only writer: the `warning` banner naming the power and the time, the note in quotation marks when there is one, the muted line saying what ends the flag, "Edit the board" (a link to the phase's position editor) and "Dismiss" (a button). The partial gains one optional local that says where Dismiss returns to (D3); with it unset the host page is drawn byte for byte as now. The section's heading and lead sentence are built from the existing heading and paragraph styles. **No new CSS:** the stylesheet total stays at 32,289 bytes.

**D3. Dismiss returns to the reveal screen.** (Decided by the maintainer's delegation, relayed by the coordinator.) The Dismiss button on the reveal screen sends one extra field, `return_to`, with the value `reveal`.

- The server honors only the exact value `reveal`. Any other value, an empty one or none is the answer spec 049 gives today (303 to the host page). The field never holds a URL and is never used to build one: the target is built by the server from the game's public id and the phase number it has already checked.
- It is honored for the two answers where the phase is still open and the page can be drawn again: the flag was dismissed ("Dismissed {Power}'s flag. The board is unchanged."), or it was already cleared ("That flag was already cleared."). The banner is the same, and shows on the reveal screen.
- Every other answer is unchanged and goes to the host page: a revealed phase ("That phase was already revealed."), a removed one ("That phase was taken back."), an over game, and the stranger response.
- The host page's own Dismiss sends no `return_to` and works as before.

**D4. It warns and doesn't block.** The reveal form, its route, its label ("Reveal orders") and its answer are unchanged. A flag open at the reveal stays unended (spec 049 D5: a reveal writes nothing to a flag), so the record shows it as left open when the phase was revealed. A flag raised after the page was drawn and before the tap doesn't stop the reveal either.

**D5. Words and secrecy.**

| Where | Text |
|---|---|
| Section heading | `The board may not match the table` |
| Lead | `Board flags are open for {phase title}. You can still reveal, but the results are worked out from the board as the app holds it, so check it first.` |
| Each flag | spec 049 D14, unchanged: the banner, `Note: "{note}"`, the hint, `Edit the board`, `Dismiss` |

- The section holds a power, a time and the player's note, and no order, province, count or submitted state, so it is the same whatever any seat has ordered.
- The note's reach (spec 049 D9) grows from two pages to three: the host page's banner, the flagging seat's own page, and this host-only reveal screen. It is drawn only by the partial, so the source scan of spec 049 AC-7.4 is unchanged.
- Because the page can now hold a note, it sends `Cache-Control: no-store`, set after the host check as the host page does (spec 025 D9). A seat, a stranger and another game's host get the stranger response, with no flag in it.
- Nothing is broadcast. The routes' classifications stay `shows: :none`, with their notes updated.

**D6. No live push.** The section is read when the page is drawn. A flag raised, or ended, while the page is open shows at the next load (spec 049 D15 gives the reason: there is no host-only stream).

## URLs

No route is new. `GET /games/:public_id/host/phases/:number/reveal` draws the section, and `POST /games/:public_id/host/phases/:number/board-flags/:id/dismiss` accepts the optional `return_to` field (D3).

## User Stories

### Story 1: The reveal screen names each open flag (the first test)

**As a** host **I want** the reveal screen to tell me a player flagged the board **So that** I don't reveal against a board I haven't checked.

- [ ] **AC-1.1** *(the first test, a request spec)* Given France's open flag with the note "My fleet is in Gascony" When the host requests the reveal page of the open phase Then it has the heading "The board may not match the table", the banner naming France with the flag's time, the note, the hint, an "Edit the board" link to that phase's position editor and a "Dismiss" button whose form posts to that flag's dismiss route with `return_to` = `reveal`, and all of it comes before the "Reveal orders" button in the page.
- [ ] **AC-1.2** Given open flags for France and England When the page is requested Then there are two blocks in power order and one heading.
- [ ] **AC-1.3** Given no flag, a flag ended by an edit and a flag ended by a dismissal When the page is requested Then no section is drawn, and the page is the one it was without this feature.
- [ ] **AC-1.4** Given a note that holds markup When the page is drawn Then it is escaped.
- [ ] **AC-1.5** *(secrecy)* Given two games with the same flag, one where France has saved and submitted orders and one where nobody has When each host requests the page Then the sections are identical.
- [ ] **AC-1.6** Given the reveal page of a game with an open flag When a seat, a stranger or another game's host requests it Then each gets the stranger response and the note is nowhere in it; and the host's response carries `Cache-Control: no-store`.

### Story 2: The reveal still works

**As a** host **I want** to reveal with a flag open **So that** a flag that has been settled aloud doesn't hold up the table.

- [ ] **AC-2.1** Given an open flag When the host posts the reveal Then the phase is revealed, the next phase opens, the answer is the same 303 to the host page with the same banner, and the flag row is unchanged (no ending written); and the next phase's reveal page and host page show no flag.
- [ ] **AC-2.2** Given an open flag When the reveal page is drawn Then its "Reveal orders" form posts to the same route as with no flag and sends no field a flag-free page doesn't.

### Story 3: Dismiss from the reveal screen

**As a** host **I want** to dismiss a flag without leaving the reveal screen **So that** I can go on to reveal.

- [ ] **AC-3.1** Given France's and England's open flags When the host posts France's dismissal with `return_to` = `reveal` Then France's flag ends as dismissed, the answer is a 303 to that phase's reveal page, the page shows "Dismissed France's flag. The board is unchanged." and England's block but not France's.
- [ ] **AC-3.2** Given one open flag When it is dismissed from the reveal screen Then the page that follows has no section and no flag text beyond the banner.
- [ ] **AC-3.3** Given `return_to` is absent, empty, `host`, an absolute URL, a path or any other value When the dismissal is posted Then the answer is the 303 to the host page, and no part of the value is in the `Location`.
- [ ] **AC-3.4** Given a flag an edit already ended When its dismissal is posted with `return_to` = `reveal` Then nothing is written and the answer is a 303 to the reveal page with "That flag was already cleared."
- [ ] **AC-3.5** Given `return_to` = `reveal` and a phase revealed in the meantime, a phase a reopening removed, or an over game When the dismissal is posted Then the answer is the one spec 049 gives (the host page, or the stranger response where it gives that) and nothing is written. Given a seat, a stranger or another game's host Then the stranger response and nothing is written.
- [ ] **AC-3.6** Given the host page's Dismiss When it is posted Then it behaves exactly as spec 049 AC-3.5 says (a 303 to the host page, the same banner).

### Story 4: The screen at 360 pixels

- [ ] **AC-4.1** *(a system spec)* At 360 pixels wide the reveal page with one open flag and with two has no sideways scroll, every control (the "Edit the board" link, "Dismiss", "Reveal orders", "Back") is at least 44 pixels tall and wide, and the section is above the "Reveal orders" button on the screen as well as in the page.
- [ ] **AC-4.2** *(a system spec)* Given an open flag When the host taps "Dismiss" on the reveal screen and then "Reveal orders" Then the host lands on the reveal page after the first tap, with the dismissal's banner and no section, and on the host page after the second, with the phase revealed.

### Story 5: The documents and the pull request

- [ ] **AC-5.1** Spec 049 (0.4.1 to 0.5.0) and spec 022 (1.19.0 to 1.20.0) each carry a changelog row for this change, and `spec/docs/spec_amendments_spec.rb` checks both rows. Spec 049's row records: Open Question 1 closed, D4's block drawn on the reveal screen, D5 and D9's return, D9's note reach and the URL table's `return_to`. Spec 022's row records the reveal confirmation page's section and `Cache-Control: no-store`.
- [ ] **AC-5.2** `docs/design-system.md`'s "Drift flag" row says the block is drawn on the host page and the reveal screen; the classifications of the reveal page and the dismissal in `spec/support/secrecy_routes.rb` say what they now show and do.
- [ ] **AC-5.3** The stylesheets' total is unchanged (32,289 bytes), and `web/CHANGELOG.md` has this feature's line under Unreleased.
- [ ] **AC-5.4** The pull request body shows phone-width screenshots of the warning with one flag and with two and a short GIF with its MP4 of a dismissal from the reveal screen and the reveal, published with `bin/pr-media`.

## Functional Requirements

### FR-1: The section
The reveal page of an open phase draws the section when, and only when, the phase has an open flag, and draws each flag with the one partial (D1, D2).

### FR-2: The return
A dismissal returns to the reveal page only for the literal `return_to` = `reveal` and only when the phase is still open (D3).

### FR-3: No effect on the reveal
Nothing here changes what a reveal does or writes (D4).

## Non-Functional Requirements

### Security
- `return_to` is a switch with one honored value, never a destination. The host check comes first for both routes; the stranger response is unchanged.
- The note is escaped by the framework and appears only in the partial.

### Accessibility and layout
- The section has a heading, every control is a real link or button of at least 44 pixels with a visible label, and the meaning of the warning is carried by its words and glyph, never color alone. The page fits 360 pixels with no sideways scroll.

## Error Scenarios

| Situation | What happens |
|---|---|
| A dismissal with an unknown `return_to` | the host page, as today |
| A dismissal of a flag already ended, `return_to` = `reveal` | the reveal page, "That flag was already cleared." |
| A dismissal in a revealed, removed or over phase | as spec 049 gives, whatever `return_to` says |
| A flag raised while the reveal page is open | not shown until the next load; the reveal is unaffected |

## Known limits

- The page doesn't update while open (D6).
- A flag about a dislodged unit can't be ended by an edit (spec 049 Known limits), so on a retreat phase's reveal screen it is cleared by Dismiss.

## Open Questions

None.

## Out of Scope (Future Considerations)

- Blocking the reveal, or a second confirmation, while a flag is open.
- A flag warning on the draw and reopening confirmations.
- A live push to an open reveal screen, if a host-only stream is ever added.
