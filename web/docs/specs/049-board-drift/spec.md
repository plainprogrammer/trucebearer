# Feature 049: Notice and fix board drift

**Status:** Approved
**Version:** 0.5.0
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #49 (decision #35, recorded in `docs/architecture.md`, "Board drift")
**Branch:** `web/49-board-drift`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 0.5.0 | 2026-12-01 | Amended by #171 (the reveal screen's warning).<br>• **Open Question 1 and the Non-Goals line:** the warning is built by #171, on the reveal confirmation page.<br>• **D4:** the `.drift-flag` block is also drawn there, for each open flag of the open phase, under a heading and a sentence of its own.<br>• **D5 and D9:** a dismissal can return to the reveal screen: the Dismiss button on that screen sends `return_to` with the value `reveal`, and the server honors only that value, only while the phase is open; every other answer is as D9 says.<br>• **D9, the note's reach:** three pages, the host page's banner, the host's reveal screen and the flagging seat's own page. The reveal screen is `no-store` with the Turbo no-cache meta.<br>• **AC-3.4:** the host's reveal page is no longer among the pages that show no flag.<br>• **URLs:** the dismissal takes the optional `return_to` field. No other change |
| 0.4.1 | 2026-12-01 | Amended by spec 043 (host accounts, #43). Where this spec says "the host cookie" or "the host link", the host is now the signed-in account that hosts the game (spec 043 D9). No behaviour changes. |
| 0.4.0 | 2026-12-01 | Amended by spec 050 (the game history and ending a game, #50). **D11 and AC-6.4:** the reader #49 left for #50 is now a source of the history page: `Game::HISTORY_SOURCES` lists `board_flag_history`, so `host_history` holds one `:board_flag` row for each flag (a power, a time, how it ended, never the note), and a removed phase's flags show in the host-only lines. `seat_history` and the host page's own list are as before (the host page has no History list: it moved to the history page). No other change |
| 0.3.3 | 2026-12-01 | Patch after the implementation review: the section's counts are of the units on the board, and a dislodged unit is listed apart and not counted (D1); AC-5.3a says an older reopening row is *read* as before (D10 already requires the key of every new row) |
| 0.3.2 | 2026-12-01 | The host banner's hint reads "Fixing a unit or supply center of {Power} clears this flag." (D4, D14, AC-3.1): the app has no adjective for a power, and "a France unit" reads wrongly. Approved by the coordinator with Gate B |
| 0.3.1 | 2026-12-01 | D11 takes the entry shape #50 sent: `kind`, `created_at`, `phase`, `id`, `power`, `note` (always nil here), `host_only?` (false); the note stays out of the history reader. No other change |
| 0.3.0 | 2026-12-01 | Approved at Gate A by the coordinator under the maintainer's delegation, with two adjustments, taken.<br>• **Live push:** no host-only stream exists (both cable streams are game-wide and their signed names are drawn on every seat page), so the push is deferred and named in Known limits (D15).<br>• **D11:** `Game#board_flag_history` stays, but its entry shape is #50's: the reader is matched to the shape the coordinator passes, and nothing is added to the History list. The reveal-screen warning is a follow-up Issue named in the pull request |
| 0.2.1 | 2026-12-01 | Minor fixes from the second Fable review (approved with minor fixes): the error table, the security wording and the two-endings wording match D3 to D5; a dismissal in an over game follows `game_over!`; the snapshot rule for old rows is plain; two false asides struck |
| 0.2.0 | 2026-12-01 | Changed after the first Fable review (verdict: changes required, 4 blocking, 11 non-blocking, all taken).<br>• **B1, B2:** the answers to a flag for a revealed, removed or over phase are written out as a 303 to the seat page with a banner of their own, not the order save's 409 page (D3, D14, AC-2.5).<br>• **B3:** a dismissal is addressed by the flag's id, so a stale banner cannot dismiss a newer flag (D9, URLs, AC-3.6, AC-3.8).<br>• **B4:** the note's parameter is filtered from the log (D2, D9, AC-2.10, AC-7.4).<br>• **Non-blocking:** two endings and a derived "not open" (D5, D10); the reopening snapshot's key, shape and touch points (D10); the unique index's answer and the stale-phone case (D7); the long-note refusal (D2); the dislodged-unit limit (D1, Known limits); the record is stored for #50 and shown nowhere before it (D4, D11); the citations and acceptance criteria corrected |
| 0.1.0 | 2026-12-01 | First draft, for review and Gate A |

## Problem Statement

The app holds a board (every unit, every supply center) and the table holds the real one. During the playtest the host moves pieces by hand and the app's copy is fixed by hand too (spec 027), so the two can drift apart: a missed retreat, a build entered on the wrong coast, a center that changed hands on the table and not in the app. An order entered against a board that is wrong adjudicates wrongly, and nobody finds out until the results are read aloud. Today a player has no way to see what the app thinks the board is, and no way to say "that is wrong" except to interrupt the table.

The maintainer decided on 30 November 2026 (#35): every seat page lists that power's units and supply centers as the app holds them for the open phase, so each player can check their own pieces against the table, and nothing secret is shown because the board is public. A "This doesn't match the table" flag is one tap from the seat page, with an optional one-line note. The host page shows a banner naming the power, with the note. The host fixes the board with the position editor (#27), which records every edit. A full read-only board page, a per-phase host checklist and any photo comparison are not in 1.0.

The decision leaves four things to this spec: when a flag ends, whether the player learns the host acted, how repeat flags are limited, and whether the host's own seat can flag. It also has to say what a reopening (#47) does to a flag, and, at the coordinator's request, store flags so the game history (#50) can list them.

## Goals

- Each seat's page lists that power's units and supply centers as the app holds them for the open phase, in every phase type (D1).
- A seat can raise one flag, one tap from its page, with an optional one-line note (D2, D3).
- The host page shows one banner for each open flag, naming the power and holding the note, with a way into the position editor and a way to dismiss it (D4).
- A flag ends by a board edit or a dismissal, or stops being open when its phase is revealed. Each ending is recorded and told to the flagging seat in words (D5, D6).
- A flag is limited by the table's own shape, with no timer and no counter (D7). The host's own seat can flag like any seat (D8).
- A reopening does what spec 047's principle says it does to flags, and loses nothing the game history needs (D10).
- Flags and how they ended are stored in a table #50 can read (D9, D11).
- Nothing secret is shown or newly pushed over the cable, every new route is classified in the secrecy table, and the new components are in `/styleguide` and the design-system catalog (D12, D13).

## Non-Goals

- A full read-only board page for everyone, a per-phase host checklist, any photo comparison, any rendered map. All are outside 1.0 (decision #35).
- The game history screen (#50). This spec records flags and their endings and offers a reader; it draws no history row (D11).
- Absent players (#48). An unheld seat has no phone and so no flag; nothing here changes how absence is shown.
- Changing the position editor's forms or its clearing of saved orders (spec 027). Only what an edit does to open flags is added (D5).
- A live push of a new flag to the host's phone (D15).
- Telling the host a flag is open on the reveal screen: built by #171 (Open Question 1).
- Accounts, any change to `adjudicator/`, `.github/` or the root files.

## Users and Context

**Primary users:** a player at the table, on a phone about 360 pixels wide, with the real board a metre away, who wants to be sure the app has their pieces where the table has them before they order. And the host, who is asked to fix it.
**Secondary users:** the other players, who see nothing of another seat's flag.
**Usage context:** most often right after a reveal and a round of retreats and builds, before orders are entered.
**User mental model:** "Here is where the app thinks my pieces are. If it's wrong I tap once, the host is told, and I see when they've dealt with it."

## Decisions

Gate A asks about D5, D6, D7, D8, D10 and D11, each with a recommendation. D11 answers the coordinator's request that flags be recorded for #50; neither Issue #49 nor decision #35 asks for it.

**D1. What the seat page lists.** A section headed "Check the board" on the seat page of an open phase (not in an over game, not on a stepped-in page, which is the host's view of another seat).

- It is read from the open phase's `position` and nothing else, when the page is drawn, so it is always the board as the app holds it now. It reads no saved order, no submission and no flag, and the page's secrecy is unchanged: the board is public (decision #35).
- **What it holds, for the seat's power only:** a sentence with the counts ("5 units and 4 supply centers."), of the units on the board: a dislodged unit is listed apart and not counted; the power's units, each a `.unit-row` with `unit_icon` showing the type, the province's full name with its abbreviation and the coast when the unit is on one ("Fleet in Spain (SPA), south coast"); and its supply centers (`supply_center_icon`, then the centers by full name with the abbreviation, "Brest (BRE), Marseilles (MAR), Paris (PAR)", because players read this list). The rows are not links: nothing opens from them.
- **By phase type.** A movement phase lists units and centers. A retreat phase also lists the power's dislodged units, each marked "dislodged", because the table's board has those pieces too; they are read from the position's dislodged units, through the reader `Duties` already has (its `dislodged` list, made public; the plan says so). An adjustment phase lists units and centers (the counts sentence is the useful line there). A power with nothing says so: "You have no units." and "You own no supply centers."
- **Placement.** Below the status list and above the host section, so the flag form is the last thing a player reads.
- **Reuse.** `.unit-row` (its body, icon and unit line), `.list`, `unit_icon`, `supply_center_icon` and the existing helpers `units_of` and `centers_of` (spec 027), which read the position's units and owners only. The plan says in its component table whether `.unit-row` needs a modifier for a row that is not a link; the budget in D13 binds.

**D2. The flag: one form on the seat page, no new page.** The "This doesn't match the table" button is in the "Check the board" section, with an optional note field in the same form, so it is one tap from the seat page with or without a note. It works without JavaScript and needs no Stimulus controller.

- **The note** is one line of at most 140 characters, trimmed, with runs of whitespace (and so any newline) squeezed to one space. A blank note is no note. A longer one is refused with "Keep the note to 140 characters." and nothing is written. The field's `maxlength` stops it in the browser; the server checks it too. A refusal is a 303 to the seat page with a danger banner in the flash, which loses the typed text (acceptable given `maxlength`); the note is never put in the flash. The note's parameter is `flag[note]`, and `:note` is added to the app's `filter_parameters`, so a note never reaches the log: the player may type an order into it despite the hint, and Rails logs parameters at `info`. The field's hint says "One line, up to 140 characters. Don't write your orders here." The note is plain text, escaped wherever it is drawn.
- **The route** is `POST /games/:public_id/phases/:number/board-flag`, seat only (the cookie's own seat, never a stepped-in seat), addressed to a phase number as an order save is, so a stale form can never flag a later phase (D3).
- A successful flag redirects (303) to the seat page, which then shows the flag's state (D6).

**D3. Writing a flag: the phase lock decides.** `Game#flag_board!(seat, number, note)` runs in one transaction whose first statement takes the phase lock, as a save, a reissue and a position edit do, and reads the open phase under it. What it does, and the answer, a 303 to the seat page that draws the sentence in a banner (never the order save's 409 page, whose words are about orders):

| Situation | Answer |
|---|---|
| The number is not a plain number, or is above the game's latest phase, or names no phase | the stranger response, nothing written |
| The number is a revealed phase, or the game is over (`Game::Over` under the lock; in an over game every number is a revealed one) | "That phase was already revealed. Nothing was sent to the host." |
| The lock finds the number above the open phase's (a reopening removed the phase between the check and the lock, `Phase::Gone`) | "That phase was taken back. Nothing was sent to the host." |
| The seat has an open flag | "You already told the host at {time}." (D7) |
| Otherwise | the row is written, and the seat page shows the flag's state (D6) |

The row is the only thing written. A phone whose seat was reissued between the cookie check and the lock can still flag: a flag is about the board and not the person (D7), so this is accepted and needs no `Stale` check.

**D4. The host page: a banner for each open flag.** In power order, above the host section's controls and below the phase header and notices, one block for each flag that is open (D5): a `warning` banner built from `shared/banner` that names the power and the time ("France says the board doesn't match the table (flagged at 8:42 PM UTC)."), the note in quotation marks on its own line when there is one, a muted line saying what ends it ("Fixing a unit or supply center of France clears this flag. Dismiss it if the board is right."), and two controls: "Edit the board" (a link to the position editor of the phase) and "Dismiss" (a button). The block is the new `.drift-flag` component; it is drawn by one partial, which is its only writer.

- The same block is drawn on the reveal confirmation page for each open flag of the open phase (#171), with `return_to` set so Dismiss comes back there.
- A flag that is not open draws nothing on the host page. Its record is stored for #50 (D11) and shown nowhere before it.
- The host page of an over game shows no flag: an over game has no open phase.

**D5. When a flag ends. (Gate A)** A flag is **open** while it has no ending and its phase is the game's open phase. It has two endings, and a third thing that only makes it not open:

1. **A board edit touches that power** (the position editor, spec 027). An edit touches a power when it adds, moves or removes one of that power's units, or sets a supply center's owner from or to that power. An edit of the season and year touches no power. This is the normal case: the host looked, found the fault, and fixed it. The ending is recorded as `edit`, with the same instant as the edit's own record.
2. **The host dismisses it** with the "Dismiss" button on the banner: the host looked and the board is right, or the fix was one the editor does not make (Known limits). Recorded as `dismissed`.
3. **The phase is revealed.** This is **not an ending**: nothing is written. The flag's phase is no longer the open phase, so the flag is no longer open, and the record shows a flag with no ending in a revealed phase as "left open when the phase was revealed" (D11). That is derived, and it can revert: a reopening makes the phase open again (D10).

- **Why an edit clears, and why only for the power it touches.** The host fixes a board in several edits and a flag is about one power. If any edit cleared every flag, an edit for England would silently close France's flag and France's player would believe it was dealt with. If only a dismissal could clear a flag the host would have to do the same job twice, once in the editor and once on the banner. The rule "an edit that touches that power" is the one the table can say aloud, and the seat is told what happened and asked to check again (D6), so a flag closed by a partial fix costs the player one glance and a second tap.
- **Why not leave a flag until the reveal.** A flag left open until the reveal would keep a fixed board looking wrong all phase, and the reveal is the moment it matters least: the orders are already in.
- **Why a dismissal needs no confirmation page.** Dismissing hides a complaint, but it is stored, told to the player, and the player can flag again (D7).
- **An edit that is refused, or changes nothing, ends no flag.** The ending is written in the edit's own transaction, after the edit's record, so the two stand or fall together.

**D6. Does the flagging seat see that the host acted? (Gate A)** Yes, in words, on the seat page, and not before the host has acted. The seat page shows its latest flag of the open phase in one of three states:

- **Open:** "You told the host at 8:42 PM UTC that this doesn't match the table." with the note in quotation marks when there was one. The flag form is not shown, so a second flag cannot be raised (D7).
- **Ended by an edit:** "The host changed the board at 8:50 PM UTC, after your flag. Check the list again." The form is shown again, so a flag that is still true is one tap away.
- **Ended by a dismissal:** "The host looked at your flag at 8:50 PM UTC and left the board as it is. If it still doesn't match, tell the host." The form is shown again.

The app does **not** record or show that the host has merely looked at the page. Recording a look would be a write on a GET, which prefetching and caching can fire without the host, and "seen" without an action tells the player nothing they can use. The seat learns something when the host does something. The state is read when the page is drawn, like the rest of the seat page. A phone on the page sees an ending at its next load; there is no live push (D15).

**D7. Rate limit: one open flag for a seat, structurally. (Gate A)** A seat has at most one open flag for a phase. The table enforces it, with a partial unique index on the seat and the phase where the flag has no ending, and `flag_board!` checks it first, in the same transaction as its insert and after the phase lock (so on SQLite the writes are already one at a time, and the index is the backstop); `ActiveRecord::RecordNotUnique` is answered as the refusal below and never as a 500. There is no timer and no counter. A second flag while one is open is refused with "You already told the host at 8:42 PM UTC." (303 to the seat page; nothing written), which is also the answer to a double tap, a retried request and a forged repeat. The form is not drawn while a flag is open, so a person never meets this sentence by tapping.

- **A player cannot spend the host's attention in a loop.** A new flag needs the previous one to have ended, and both endings are the host's act (an edit or a dismissal); the only other way a flag stops being open is the end of its phase. Flag, dismiss, flag is host-paced.
- **Not chosen:** a per-seat count for the phase, or a cool-down. They need a number nobody has asked for and a sentence to explain it; the structural rule already bounds the cost to one banner for a seat.
- **A reissue (spec 026 D10)** deletes a seat's saved orders and submission and nothing else. Its flag stays: a flag is a fact about the board, not about the person holding the phone.

**D8. The host's own seat can flag. (Gate A)** A host who is also a player (the game's first seat) flags from its own seat page exactly as any seat does, and sees the banner on its own host page. It is not special-cased. The host could simply fix the board without flagging, but forbidding the flag would need a rule, a sentence and a test, and would stop a host who is a player from leaving a record that the table disagreed with the app, which is stored for #50 (D11). It can dismiss its own flag like any.

**D9. The record: a `board_flags` table.**

| Table | Columns | Keys and checks |
|---|---|---|
| `board_flags` (model `BoardFlag`) | `phase_id`, `seat_id`, `note` (string, nullable, at most 140), `created_at`, `cleared_at` (nullable), `cleared_by` (nullable: `edit` or `dismissed`) | `phase_id` and `seat_id` are foreign keys, indexed. No `updated_at`. `cleared_at` and `cleared_by` are both null or both set (a check). "Ending" means these two columns; a reveal never sets them (D5). A unique partial index on (`seat_id`, `phase_id`) where `cleared_at` is null (D7) |

- **Append-only, with one allowed change.** A row is never deleted by the app, and the only change to a row is setting `cleared_at` and `cleared_by` once, from null. The model refuses every other update and any change to a row that has already ended. (A reopening that removes a phase moves its rows into its own record first, D10, as it does for the other append-only tables.)
- **What it holds.** The seat (and so the power), the phase, the time, the note the player typed, and how and when it ended. No order, no count of orders, nobody's submitted state.
- **The note's reach.** The note is the player's own words, read on exactly three pages: the host page's banner, the host's reveal screen (#171) and the flagging seat's own page. It is not in the history reader (D11), not in the reopening's snapshot (D10), not over the cable, not in the log (D2) and not in any other seat's page. The hint tells the player not to write orders in it; it cannot stop a player who does, which is why its reach is that narrow.
- **Why a table of its own and not a new `kind` on an existing table.** A flag has a lifecycle (open, ended) that a step-in, a reissue and a position edit lack, and specs 026 D10 and 027 D4 give the reasons against folding unlike things into one table (spec 047 D5 does the same for the reopening).
- **Written in the transaction that causes it.** A flag is written by `flag_board!` (D3). An ending by an edit is written by `edit_position!` in its own transaction (D5). An ending by a dismissal is written by `Game#dismiss_board_flag!(number, id)`, which takes the phase lock, reads the open phase under it and compares the number as D3 does (a revealed phase: "That phase was already revealed."; a removed one: "That phase was taken back."; both as a banner on a 303 to the host page, as the position editor gives them; an over game is `game_over!`, a 303 to the host page with no banner, as the editor and the reveal give it, spec 046 AC-7.5), then ends the flag **only if** that row, by its id, belongs to the locked open phase and has no ending. Otherwise it writes nothing and the host page says "That flag was already cleared." A flag is dismissed by its id and not by its power, so a stale banner can never end a newer flag of the same seat that the host has not seen (AC-3.8).

**D10. What a reopening (#47) does to flags. (Gate A)** Reopening phase N undoes the reveal of N and removes N + 1 (spec 047 D1, D2). Flags follow the same two rules those decisions give the other records.

- **A flag on the phase that is reopened (N) is left as it is.** Spec 047 D1 says reopening "undoes the reveal and nothing the players did before it". A flag raised in N, and its ending if it had one, are things the table did, so neither changes. A flag that was open when N was revealed is open again when N is reopened, because its phase is the open phase again: it shows again on the host page and on its seat's page, and the host deals with it as before. A flag that had ended stays ended. Nothing is written by the reopening for this, because "open" is read from the phase (D5): the reveal never set an ending, so there is none to undo.
- **A flag on the phase that is removed (N + 1) is moved into the reopening's record and its rows removed,** as step-ins, reissues and position edits are (spec 047 D2): the row cannot point at a phase that no longer exists. The snapshot gains a fifth key, `drift_flags` (not the table's name, which the boundary scans read for, `reopening.rb`), in `reopenings.discarded`: for each flag, the power, the time it was raised, and when and how it ended (or null for both), and **never the note**. Spec 047 D2's rule that the snapshot holds no order and no count is kept. This touches three places the plan lists: `Reopening#discarded_has_its_shape` (every new row must carry `drift_flags` as an array; rows already written lack it, so a reader treats a missing key as empty), the over-game snapshot literal in `Game#reopen_latest!`, and `Game#discard_phase!`. It amends spec 047's D2 and D5 (the shape of `discarded`) and D12 (the sentence that says what the History's reopening row lists: the snapshot's flags are kept, and the row does not draw them until #50 does, D11).
- **The reopening's warning does not count flags.** Spec 047 D4's sentence ("It holds 3 saved orders, 1 step-in and 2 board changes.") is unchanged. A flag is a complaint, not work a host would hate to lose, and keeping the sentence unchanged keeps its tests and its meaning. The record is lossless without it.
- **A flag raised from a page the reopening removed** (a phone on the seat page of N + 1 that sends its form after the reopening) names a number above the game's latest phase once the reopening has committed: the stranger response, saving nothing, as spec 047 D7 gives for a PUT. A form that was already past that check is the "taken back" answer of D3.
- **A reopening gives no flag an ending.** A seat's flag on N is seen again after the host reopens, whatever the reason for the reopening. The host can dismiss it.

**D11. The record is for #50; this spec draws no history row, and until #50 the host sees none. (Gate A)**

- `Game#board_flag_history` reads every flag of the game, oldest first, through the phases and with no `through:` association, as the other histories do, and reads every column but the note. **The entry's shape is #50's** (it owns the history page), as #50 sent it: `kind` (`:board_flag`), `created_at` (when the flag was raised), `phase` (the phase it was raised in), `id`, `power` (the power's id, a string), `note` and `host_only?`. This reader answers that shape and adds three facts #50 may use for a second line: `cleared_at`, `cleared_by` and `left_open?` (no ending and a revealed phase). **`note` is always nil and `host_only?` is false**: the reader never selects the note column, so the entry is safe for every viewer, and a history that shows notes to the host alone would read them through a separate, host-only reader added by a later spec. #50 will send the exact names it wires in after its Gate B; the reader follows them. The History list's partial and its sort order are #50's: this spec adds nothing to either.
- **It is not merged into `seat_history` or `host_history` here.** Those lists are drawn by `step_ins/_history`, which #50 is rebuilding. A new `kind` in the merge without a branch in that partial would draw the wrong row, so this spec adds the reader and leaves the History list unchanged. Open Question 2 records that it is left to #50.
- **Why a reader at all.** Nothing in this feature needs it; it keeps the table usable by #50 without #50 touching this feature's model. The coordinator kept it at Gate A.
- **The raising and the ending are two facts** (a flag raised at one time, ended at another by an edit or a dismissal, or never ended and so not open once its phase is revealed), so #50 can list both from the one row.

**D12. Secrecy.**

- The "Check the board" section is drawn from the position only and so is the same for a seat that has ordered and one that has not (the invariance sweep of spec 022 FR-9 covers the seat page).
- A flag is a fact about the board, not an order, and no flag depends on any order. The banner exists for the host on the host page, which already needs the host cookie.
- The flag's note is read only where D9 says. No other seat's page, no results page and no status message contains it. The seat status stream, the results refresh and every cable message are unchanged: **nothing new is broadcast**, and `spec/models/status_broadcast_scan_spec.rb` stays as it is.
- Every new route is classified in `spec/support/secrecy_routes.rb` with `shows: :none`.
- Everything stays inside the boundary: nothing here names a gem class or constant outside `RulesEngine`, and nothing outside `Phase` and `Seat` names the saved-orders model (spec 022 FR-9). `BoardFlag` reads no order and no submission.

**D13. The components, the catalog and the stylesheet budget.** The Issue builds the drift check's components and adds them to `web/docs/design-system.md` ("Drift check", replacing its "designed with decision #35" row) and `/styleguide`:

| Component | What it is |
|---|---|
| `.board-check` | The seat page's section: heading, the counts sentence, the units as `.unit-row`s, the centers, and either the flag form or the flag's state. Built from `.list`, `.unit-row`, `.field`, `.control`, `.button` and `.banner`; a new rule only where the plan shows none exists |
| `.drift-flag` | The host page's block for one open flag: a `warning` banner, the note, a muted line, the two controls. Built from `.banner`, `.button` and `.stack`; a new rule only where the plan shows none exists |

- **No new color, no new glyph, no new token.** The banner glyphs are the existing `info` and `warning`; the unit and center icons are `unit_icon` and `supply_center_icon`, the only way to draw them (`docs/architecture.md`, "Units").
- **Budget.** The stylesheets are capped at 34,816 bytes in total (spec 020, as amended). `main` stood at 33,833 bytes when this spec was written, so about 980 bytes remain, and #48 adds a rule of its own. This feature's new rules, in `components.css` and `styleguide.css` together, must fit in **400 bytes**, and the plan measures the headroom after `main` is merged. If they cannot fit, the plan stops and asks for a ruling with the numbers; it does not raise the cap.

**D14. Words.** Every sentence is original wording for this app and cites no rulebook. `{Power}` is the power's name, `{time}` the table's time (spec 026 D6, "8:42 PM UTC"), `{n}` a count with its noun ("1 unit", "5 units").

| Where | Text |
|---|---|
| Seat page, heading | `Check the board` |
| Seat page, lead | `This is where {Power}'s pieces stand in the app for {phase title}. Compare it with the table.` |
| Seat page, counts | `{n} units and {n} supply centers.` (each count with its own noun: `1 unit`, `1 supply center`) |
| Seat page, rows | `{Army or Fleet} in {Province} ({ABC})`, then `, {north/south/east} coast` for a fleet on a coast, then `, dislodged` for a dislodged unit |
| Seat page, centers | `Supply centers: {Province} ({ABC}), {Province} ({ABC})` in the abbreviations' order |
| Seat page, empty | `You have no units.` / `You own no supply centers.` |
| Flag form | label `What looks wrong? (optional)`; hint `One line, up to 140 characters. Don't write your orders here.`; button `This doesn't match the table` |
| Flag, open | `You told the host at {time} that this doesn't match the table.` then `Your note: "{note}"` when there is one |
| Flag, ended by an edit | `The host changed the board at {time}, after your flag. Check the list again.` |
| Flag, dismissed | `The host looked at your flag at {time} and left the board as it is. If it still doesn't match, tell the host.` |
| Refusal, long note | `Keep the note to 140 characters.` |
| Refusal, repeat flag | `You already told the host at {time}.` |
| Refusal, revealed phase | `That phase was already revealed. Nothing was sent to the host.` |
| Refusal, removed phase | `That phase was taken back. Nothing was sent to the host.` |
| Host banner | `{Power} says the board doesn't match the table (flagged at {time}).` then `Note: "{note}"` when there is one |
| Host banner, hint | `Fixing a unit or supply center of {Power} clears this flag. Dismiss it if the board is right.` |
| Host banner, controls | `Edit the board` / `Dismiss` |
| After a dismissal (info banner) | `Dismissed {Power}'s flag. The board is unchanged.` |
| Dismissing a flag already ended | `That flag was already cleared.` |
| Dismissing in a revealed or removed phase | `That phase was already revealed.` / `That phase was taken back.` |

**D15. No live push of a flag, and why. (Gate A)** A flag shows on the host page at its next load. The app has exactly two cable streams, `seat_status:<id>` and `results:<id>`. Each stream's name is game-wide and its signed name is drawn on every seat's page (`phases/_status`, `results/_live`), and each channel accepts any holder of the name (`SeatStatusChannel`, `ResultsChannel`), so a seat can subscribe to either. There is no host-only stream. A flag message on either would reach every phone, and the note (or even the fact that France flagged) would leave the host's page. Adding a host-only stream is a new channel, a new capability and a new secrecy rule (spec 024 D4); it is not part of this feature. Revisit if the playtest shows the banner is missed. The reveal-screen warning (Open Question 1) was built by #171.

## URLs

| Route | Method | Who | What it does |
|---|---|---|---|
| `/games/:public_id/phases/:number/board-flag` | POST | the seat (its own cookie) | Raises the seat's flag for the open phase (D2, D3, D7) |
| `/games/:public_id/host/phases/:number/board-flags/:id/dismiss` | POST | the host | Ends the flag with that id as dismissed, if it is open in the open phase (D5, D9). `:id` is digits; anything else is the stranger response. The optional field `return_to` = `reveal` (the reveal screen's Dismiss) sends the host back to the reveal page instead of the host page (#171) |

No page is new. The section is on the seat page, the banners on the host page, and both routes redirect to those pages (a dismissal sent from the reveal screen, with `return_to` = `reveal`, redirects to the reveal page, #171). Each is a normal form post with a meaningful URL (Hotwire Native, `web/AGENTS.md`); no JavaScript is added.

## User Stories

### Story 1: The seat page lists the power's pieces (the first test)

**As a** player **I want** to see where the app has my units and centers **So that** I can check them against the table.

- [ ] **AC-1.1** *(the first test, a request spec)* Given a new game with France seated in its first movement phase When France's seat requests its page Then a "Check the board" section lists France's three units (army in Paris, army in Marseilles, fleet in Brest, each with its province's full name and abbreviation) and its three supply centers, and names no other power's unit or center, and says "3 units and 3 supply centers."
- [ ] **AC-1.2** Given the host has added a French army in Burgundy When France's page is requested Then the list shows it, because the list is read from the open phase's position when the page is drawn.
- [ ] **AC-1.3** Given a fleet on a coast When the page is drawn Then its row says which coast, in the app's coast words (`OrderLabelHelper::COASTS`).
- [ ] **AC-1.4** Given a retreat phase with a dislodged French army and an adjustment phase with builds due When France's page is requested Then the retreat page lists the dislodged army marked "dislodged" and the adjustment page lists the units and centers and the counts, and neither lists another power's piece.
- [ ] **AC-1.5** Given a power with no units and no centers When its page is requested Then it reads "You have no units." and "You own no supply centers.", and the page does not fail.
- [ ] **AC-1.6** Given an over game When a seat's page is requested Then it does not draw the section.
- [ ] **AC-1.7** *(secrecy)* Given two seats of one state, one that has saved and submitted orders and one that has saved none, with the same pieces When each requests its page Then the "Check the board" sections are identical, and the partial reads no saved order, submission or flag.
- [ ] **AC-1.8** The section's unit rows are `.unit-row`s that draw their icon with `unit_icon`, and its centers draw theirs with `supply_center_icon`; the section draws no icon any other way.

### Story 2: A seat flags the board

**As a** player **I want** to say the board doesn't match the table, in one tap **So that** the host can fix it before orders are read.

- [ ] **AC-2.1** *(a request spec)* Given France's seat page When France POSTs the flag with the note "My fleet is in Gascony" Then one `board_flags` row exists for France's seat and the open phase with that note and no ending, the answer is a 303 to the seat page, and the page now says "You told the host at {time} that this doesn't match the table." with the note, and no flag form.
- [ ] **AC-2.2** Given no note, a note of spaces, or a note with newlines When the flag is raised Then the row has no note for the first two and a single-spaced one-line note for the third.
- [ ] **AC-2.3** Given a note of 141 characters When the flag is raised Then a 303 to the seat page shows "Keep the note to 140 characters." in a danger banner, nothing is written and the typed text is not in the page or the flash. Given exactly 140 characters, the flag is raised.
- [ ] **AC-2.4** Given an open flag When the same seat POSTs again, whether from a double tap, a retried request or a forged form Then nothing is written, the answer is a 303 to the seat page, and the page says "You already told the host at {time}." Given the flag has ended, the same POST raises a new flag.
- [ ] **AC-2.5** Given a phase revealed since the page was drawn When the stale form is posted Then a 303 to the seat page shows "That phase was already revealed. Nothing was sent to the host." and nothing is written; given an over game, the same answer (the seat page then draws "Game over"). Given a phase a reopening removed after the check and before the lock (driven by a hook in the spec) Then "That phase was taken back. Nothing was sent to the host." and nothing is written. Given a number above the game's latest phase, an unknown one or a malformed one Then the stranger response answers and nothing is written.
- [ ] **AC-2.6** Given a stranger, a host browser with no seat, another game's seat, and a stepped-in host on a foreign seat's page When each POSTs Then each gets the stranger response (or the existing step-in redirect for the last) and nothing is written.
- [ ] **AC-2.7** Given a flag with a note that holds markup When any page draws it Then it is escaped.
- [ ] **AC-2.8** Given two requests at the same instant for one seat When both run Then one row exists, by the lock and the index (D7).
- [ ] **AC-2.9** Given the host's own seat When it posts the flag Then it is raised like any seat's (D8).
- [ ] **AC-2.10** Given a flag posted with a note When the request is logged Then the log line shows the note's parameter as `[FILTERED]` and the note's text is nowhere in the log.
- [ ] **AC-2.11** Given an index violation (a second open row forced past the check) When it is raised Then the seat gets "You already told the host at {time}." and not a 500.

### Story 3: The host sees the flag and can dismiss it

**As a** host **I want** a banner naming the power **So that** I know whose board to check.

- [ ] **AC-3.1** *(a request spec)* Given France's open flag with a note When the host requests the host page Then a banner names France with the flag's time, shows the note, says "Fixing a unit or supply center of France clears this flag. Dismiss it if the board is right.", and offers "Edit the board" (to the phase's position editor) and "Dismiss".
- [ ] **AC-3.2** Given open flags for France and England When the host page is drawn Then there are two banners, in power order.
- [ ] **AC-3.3** Given no flag, or only an ended one When the host page is drawn Then no banner is drawn.
- [ ] **AC-3.4** Given a flag When any other seat's page, any results page or any status message is drawn Then none contains the power's flag or its note. (A seat sees only its own flag, D6; the host's reveal page shows the flag since #171, and it is a host-only page.)
- [ ] **AC-3.5** Given an open flag When the host POSTs "Dismiss" Then the flag ends as `dismissed` at that time, the host page says "Dismissed France's flag. The board is unchanged.", the banner is gone, the board and every saved order are unchanged, and France's page says the host "looked at your flag … and left the board as it is." with the form back.
- [ ] **AC-3.6** Given a flag an edit already ended When "Dismiss" is posted from a stale page Then nothing is written and the host page says "That flag was already cleared."; and given an id that names no flag of this game Then the same answer.
- [ ] **AC-3.7** Given a seat, a stranger or another game's host When each POSTs a dismissal Then each gets the stranger response and nothing is written; likewise a number or an id that is not digits. Given an over game Then a 303 to the host page with no banner and nothing written. Given a phase revealed in the meantime Then "That phase was already revealed.", and given a phase a reopening removed Then "That phase was taken back.", each a 303 to the host page with nothing written.
- [ ] **AC-3.8** *(the stale banner)* Given France's flag A on the host's page, an edit that ends A, and France's new flag B When the host posts "Dismiss" for A's id Then B is still open, A is unchanged, nothing is written, and the host page says "That flag was already cleared."

### Story 4: Fixing the board ends the flag

**As a** player **I want** to see that the host changed the board after my flag **So that** I check again.

- [ ] **AC-4.1** *(a request spec)* Given France's open flag When the host moves a French army (and again: adds one, removes one) Then the flag ends as `edit` with `cleared_at` equal to the edit record's time, the banner is gone, and France's page says "The host changed the board at {time}, after your flag. Check the list again." with the form back.
- [ ] **AC-4.2** Given France's and England's open flags When the host gives a supply center from England to France Then both flags end, and When the host sets a center to nobody Then only the previous owner's flag ends.
- [ ] **AC-4.3** Given France's open flag When the host moves an English unit, or sets the season and year Then France's flag stays open and its banner stays.
- [ ] **AC-4.4** Given France's open flag When an edit is refused (422), or changes nothing ("That is already the position.") Then the flag stays open.
- [ ] **AC-4.5** Given an edit whose record fails to write When the transaction rolls back Then the flag is still open and the position is unchanged.
- [ ] **AC-4.6** Given an edit that ends a flag When the seat's saved orders are cleared as spec 027 D3 and spec 046 D16 say Then they are cleared exactly as before: a flag's ending changes nothing else the edit does, and the status broadcast is as before.
- [ ] **AC-4.7** Given a flag ended by an edit When the seat flags again Then a new row is written and the old row is unchanged.

### Story 5: The reveal and the reopening

**As a** host **I want** flags to behave predictably across a reveal and a reopening **So that** none is lost and none is stale.

- [ ] **AC-5.1** Given France's open flag When the host reveals the phase Then no `board_flags` row is written, the next phase's seat pages show no flag state and its host page no banner, and `board_flag_history` reports the row as left open.
- [ ] **AC-5.2** Given a phase revealed with France's flag open When the host reopens it Then the flag is open again: the host page shows its banner and France's page shows the open state; and given a flag that had ended, it stays ended.
- [ ] **AC-5.3** Given a reopening that removes a next phase holding two flags, one ended by a dismissal and one open When it runs Then both rows are removed and the reopening's `discarded` holds `drift_flags` with, for each, the power, its raised time, its ending and time (or null), and no note, and nothing else about the game changes.
- [ ] **AC-5.3a** Given a reopening row written before this feature (no `drift_flags` key) and a reopening of a game that is over (no removed phase) When each is read or written Then the old row is read and its History row draws as before, a new row without the key is refused, and the over game's row carries an empty `drift_flags`.
- [ ] **AC-5.4** Given that reopening When its confirmation page is drawn Then its sentence of what will be discarded is exactly spec 047's, with no mention of flags.
- [ ] **AC-5.5** Given a phone on the seat page of the removed phase When it posts the flag Then the stranger response answers and nothing is written.
- [ ] **AC-5.6** Given the reopening's History row When the host page is drawn Then it is unchanged by this spec (D10).

### Story 6: The record

**As the** history screen (#50) **I want** every flag and its ending **So that** I can list them.

- [ ] **AC-6.1** `board_flags` has the columns of D9; a row with only one of `cleared_at` and `cleared_by`, a `cleared_by` that is not `edit` or `dismissed`, or a note over 140 characters is refused.
- [ ] **AC-6.2** A written row can't be deleted by the model and can be changed once: its `cleared_at` and `cleared_by` from null. Any other update, and any second ending, raises.
- [ ] **AC-6.3** `Game#board_flag_history` returns every flag of the game, oldest first (by time, then id), whatever the phase, each entry answering `kind` (`:board_flag`), `created_at`, `phase`, `id`, `power` (a string), `note` (nil), `host_only?` (false), `cleared_at`, `cleared_by` and `left_open?`, and with the note's text nowhere in what it returns (the column is not even selected, so reading it would raise).
- [ ] **AC-6.4** The host page's History list and `seat_history` and `host_history` are unchanged: no flag row is drawn there (D11).
- [ ] **AC-6.5** Reading the history reads no saved order and no submission.

### Story 7: Secrecy and the boundary

- [ ] **AC-7.1** Both routes are classified in `spec/support/secrecy_routes.rb` as `shows: :none`, and the seat page's classification and sweep cover the new section.
- [ ] **AC-7.2** The seat status stream, the results refresh and every cable message are unchanged: the status-broadcast scan still finds exactly its two broadcast places, and a flag, a dismissal and an edit that ends a flag send nothing new.
- [ ] **AC-7.3** `spec/models/rules_engine_boundary_spec.rb` and `saved_order_boundary_spec.rb` pass unchanged: `BoardFlag` and the views name no gem class and no saved-orders model.
- [ ] **AC-7.4** A source scan of `app/` for a read of the flag's note (`\.note\b` or `["note"]` on a flag) finds it only in the host banner partial, the seat page's flag-state partial, `BoardFlag` and `Game#flag_board!`; the style-guide samples build their flags from literals. The plan fixes the exact pattern and the list of files.

### Story 8: The screens at 360 pixels

- [ ] **AC-8.1** *(a system spec)* At 360 pixels the seat page with the section (no flag, an open flag, an ended flag) and the host page with one and with two banners have no sideways scroll, every control is at least 44 pixels tall and wide, the note field has its label, and the keyboard order is the note, then the button.
- [ ] **AC-8.2** The screens are in the pull request: the seat page with the list and the form, the open flag, the ended flag, the host banner, and a short GIF of the whole loop (a seat flags, the host sees the banner and fixes the board, the seat sees the host acted), published with `bin/pr-media`.

### Story 9: The documents

- [ ] **AC-9.1** `/styleguide` shows `.board-check` in its three states (form, open, ended) and `.drift-flag` with and without a note, and `docs/design-system.md` lists both as built, with the "Drift check" row replaced.
- [ ] **AC-9.2** The new rules fit D13's budget, and `spec/styles/stylesheet_rules_spec.rb` has a measure of them, under comments of their own.
- [ ] **AC-9.3** The specs this one amends carry a changelog row each, and `spec/docs/spec_amendments_spec.rb` checks them: spec 022 (the seat page and host page gain the section and the banners; the route table), spec 027 (D3: an edit also ends the open flags of the powers it touches, in its transaction), spec 047 (D2, D5, D12: the snapshot's `drift_flags`).
- [ ] **AC-9.4** `web/CHANGELOG.md` has this feature's lines under Unreleased.

## Functional Requirements

### FR-1: Reading the board
The section is drawn from the open phase's position alone and is the same for a seat whatever it has ordered (D1, AC-1.7).

### FR-2: Raising and ending a flag
A flag is raised by `Game#flag_board!`, ended by `edit_position!` (an edit that touches the power) or by `Game#dismiss_board_flag!`, each under the phase lock, and no longer open once its phase is revealed (D3, D5, D9).

### FR-3: The pages
A section on the seat page, a banner for each open flag on the host page, and nothing else is drawn (D1, D4, D6).

### FR-4: The record
`board_flags` rows are append-only with one allowed ending; `Game#board_flag_history` reads them with no note (D9, D11).

### FR-5: Reopening
Flags of the reopened phase are untouched; flags of the removed phase are snapshotted as `drift_flags`, without their notes (D10).

### FR-6: Secrecy
Nothing here reads an order or sends anything over the cable (D12).

## Non-Functional Requirements

### Security
- Both routes check the cookie first and give the stranger response to anyone else (spec 021 D4). A flag is addressed by the cookie's seat, never by a seat or power in the request, so a seat cannot flag for another. A dismissal names a flag id and acts only for the host cookie of that game, and only on a flag of that game's open phase.
- The note is escaped by the framework everywhere it is drawn, is at most 140 characters, and has no markup path.
- Every page carries what the pages around them carry: `Cache-Control: no-store`, the Turbo no-cache meta and `Referrer-Policy: no-referrer` for the seat page and the host page; the host's reveal page carries `no-store` and the Turbo meta too (#171).

### Reliability
- A flag, a dismissal and an edit that ends a flag are each one transaction under the phase lock; a failed write leaves everything as it was.
- A reveal and a reopening never fail because of a flag, and a flag never blocks either.

### Accessibility and layout
- Every control is a real button or link of at least 44 pixels, with a visible label. The form has a label and a hint tied to the field. A banner's meaning is carried by its words and glyph, never color alone.
- Every screen fits 360 pixels with no sideways scroll.

## Error Scenarios

| Situation | What happens |
|---|---|
| A note over 140 characters | "Keep the note to 140 characters.", nothing written |
| A second flag while one is open | "You already told the host at {time}.", nothing written |
| A flag for a revealed phase, or in an over game | 303 to the seat page, "That phase was already revealed. Nothing was sent to the host.", nothing written |
| A flag for a phase a reopening removed after the check | 303 to the seat page, "That phase was taken back. Nothing was sent to the host.", nothing written |
| A flag for a number above the latest phase, an unknown or a malformed one | the stranger response |
| A dismissal of a flag already ended, or an id that names no flag of the game | "That flag was already cleared.", nothing written |
| A dismissal for a revealed phase, or a removed one | 303 to the host page, "That phase was already revealed." / "That phase was taken back.", nothing written |
| A dismissal in an over game | `game_over!`: 303 to the host page with no banner, as the editor and the reveal answer (spec 046 AC-7.5), nothing written |
| A dismissal by a non-host, or with a number or id that is not digits | the stranger response |
| An edit that is refused or changes nothing | no flag ends |
| The edit's record cannot be written | the edit and the flag's ending roll back together |

## Known limits

- **A dislodged unit can't be fixed in the editor.** Spec 046 D16 keeps dislodged units and standoffs out of the position editor. A retreat-phase flag about a dislodged unit is therefore ended by a dismissal, not by an edit, and the banner's hint ("Fixing a unit or supply center of France clears this flag") does not apply to it. The seat page still lists the dislodged unit so the player can say what is wrong in the note.
- **A partial fix reads as a full one.** An edit that touches the power ends its flag even if the board still differs elsewhere. The seat is told to check again and the form comes back (D5, D6).
- **The host learns of a flag at the next load** (D15), and until #50 nobody sees a dismissed or ended flag's record (D11).

## Open Questions

1. **A warning on the reveal screen when a flag is open.** The reveal is the moment a wrong board costs the most. **Decided at Gate A:** a follow-up Issue, named in the pull request. It edits spec 022's reveal screen, and this spec stays on the seat page and the host page. **Built by #171**, whose spec 171 holds the decisions.
2. **Flag rows in the host page's History list.** **Decided at Gate A:** left to #50, which owns the page and the event shape (D11).

## Out of Scope (Future Considerations)

- A read-only board page for everyone, a host checklist and photo comparison (decision #35).
- Flags on a revealed phase, or on a phase other than the open one.
- A flag from a stepped-in host on the seat's behalf. A step-in enters orders; the player who is not there has nothing to compare.
- Counting flags, a cool-down, or a per-game switch.
- Notifying a flagging seat by any channel but its own page.
