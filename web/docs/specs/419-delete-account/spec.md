# Feature 419: Delete an account without losing any game

**Type:** architectural
**Status:** Approved
**Version:** 1.1.4
**Created:** 2027-01-01
**Last Updated:** 2027-01-01
**Branch:** `web/419-delete-account`, then `web/419-delete-account-pages`

---

## Problem Statement

A person can't delete their account. Anyone who opens an instance to the public needs it, privacy law in many places asks for it, and Apple requires it in an app that lets a person make an account. The rules of what goes and what stays are decided (`docs/architecture.md`, "Accounts and sign-in", "Deleting an account").

## Goals

- A person deletes their own account, at once, from the account page.
- After it, no column of the app's database holds their email address.
- No game loses a seat, order, result or history, and no other player's seat changes.
- A game left without a host can be claimed by nobody and offers host controls to nobody.
- An operator can do the same for a person who asks by email.

## Non-Goals

- A general way to hand over a game. Hand-over happens only as part of a deletion.
- A grace period, an undo, or expiry of unused accounts.
- Removing game names or board-flag notes a person typed.
- New command words or output for `games:assign`. Its write changes (host right, below); the task does not.
- Stylesheet, `guide/`, `docs/`, footer, About, sign-in or join page changes.

## Users and Context

**Primary users:** a person with an account, on their phone.
**Secondary users:** the other players of their games, the person who takes a game over, the operator.
**Usage context:** rarely; sometimes with a game still on the table.
**User mental model:** "remove me". The games belong to the table and go on.

**Words.** A game is *still going* when it is not retired and has an unrevealed phase. It is *over* otherwise. A *candidate* is a seat of a game claimed by an account other than the one being deleted: this is what "another of its players who has an account" means with today's data. The *host's own seat* is the seat the app treats as the host's, which no step-in is needed for.

## Delivery

Two pull requests, one spec.

1. **Data** (Stories 1 to 4 and 6): the migrations, the deletion, the hand-over record, the host's own seat, the host-write guard, the host-right rule, the admin pages' wording, what others see after a hand-over, closing cable connections, the rake task. It is safe to release alone.
2. **Pages** (Stories 5 and 7): the account page's entry, the confirmation, the emailed code, the native sheet rules. This one closes #419 and retires the spec.

Because one spec covers both, its folder is on `main` between the two pull requests.

## User Stories

### Story 1: Everything of mine goes, every game stays

**As a** person with an account **I want** my data removed **so that** nothing of me stays but the games the table played.

- [ ] **AC-1.1** Given an account with a name, two passkeys, two sessions, a passkey challenge, sign-in links, claimed seats, an invitation it accepted and invitations sent to its address When it is deleted Then at the commit no column of any table of the database holds its address, and its account, passkey, session and challenge rows are gone.
- [ ] **AC-1.2** Given a finished game and a game still going in which the account holds a seat (not as host) with saved orders, results and history When the account is deleted Then each game's seats (but for the cleared claim), orders, submissions, phases and history are the same as before.
- [ ] **AC-1.3** Given a claimed seat and the phone holding its cookie When the account is deleted Then that phone still opens the seat, and a request without the cookie does not.
- [ ] **AC-1.4** Given a deleted address When it signs in again Then a new account with no games, seats, passkeys or rights is made.
- [ ] **AC-1.5** Given an admin who sent one pending, one used, one expired and one withdrawn invitation When they are deleted (another admin exists) Then the three unused ones are gone, the used one stays with no sender, and the invitations page lists it as "Sent by a deleted account".
- [ ] **AC-1.6** Given a used invitation that holds the account's address and was used by another account When the account is deleted Then the row stays with no address.
- [ ] **AC-1.7** Given the instance's only admin When deletion is asked for Then it is refused and nothing changes.
- [ ] **AC-1.8** Given a deletion at the log level `debug` When it runs Then no log line holds the address.
- [ ] **AC-1.9** Given a file database with enough rows to split pages When the account is deleted Then no byte of the database file or its write-ahead log holds the address or the name; a reader that keeps the log from being emptied neither stops nor undoes the deletion, and the log line says so without the address.
- [ ] **AC-1.10** Given a row deleted before deleted rows were overwritten When the database is migrated Then no byte of the file holds it; a busy database does not stop the migration, which says to run `bin/rails accounts:wipe`.

### Story 2: A game left without a host is safe

**As a** player **I want** a game whose host left **so that** I can still read it and nobody can seize it.

- [ ] **AC-2.1** Given finished and retired games the account hosts When it is deleted Then each has no host account and no host link digest, and `claimable?` is false.
- [ ] **AC-2.2** Given such a game and any visitor (a stranger, a seat, another account, an admin, a browser with an old `host_` cookie or host link) When they ask any host route Then they get the stranger response and nothing is written.
- [ ] **AC-2.3** Given such a game When its seat, history, results and board pages are opened by a seat Then each answers 200 with no host control.
- [ ] **AC-2.4** Given a finished game still open to joining When its host is deleted Then joining is closed and its code answers as an unknown one.
- [ ] **AC-2.5** Given a hostless game When an admin opens the games list Then it reads "No host"; a playtest game nobody claimed still reads "No host yet".
- [ ] **AC-2.6** Given a host request already past its host check When the deletion commits before its write (a reveal, reopening, draw, retirement, close of joining, reissue, step-in, board edit, flag dismissal or stepped-in save) Then nothing is written and the answer is the stranger response, also when the deletion retired the game.

### Story 3: A game still going is handed over or retired

**As a** host **I want** my running game to go on with a player **so that** the table doesn't lose it.

- [ ] **AC-3.1** Given a running hosted game and no choice for it When deletion is asked for Then it is refused and no account, game, seat or invitation changes.
- [ ] **AC-3.2** Given a choice to hand a game to a candidate When the account is deleted Then that seat's account hosts it, the game is marked as taken over, one hand-over record names the seat, and no phase, order, submission, seat or joining state changes.
- [ ] **AC-3.3** Given a choice to retire When the account is deleted Then the game is in the state the host's own retirement leaves it in, with no host.
- [ ] **AC-3.4** Given a choice naming a power that is not a candidate (no claim, no seat, the deleted account's own) When deletion is asked for Then it is refused and nothing changes.
- [ ] **AC-3.5** Given a handed-over game and the new host, signed in When they open their own seat page Then it opens with no step-in, their host page opens, and the former host's power is in the step-in list.
- [ ] **AC-3.6** Given a handed-over game and the invariance sweep with a new-host viewer and a former-host viewer When another seat changes its orders Then no page either reads without a step-in changes, beyond what the sweep already allows a host.
- [ ] **AC-3.7** Given the former host's phone with their seat cookie and an old step-in cookie When it opens the game after the deletion Then it is an ordinary guest seat with no host control and no step-in.
- [ ] **AC-3.8** Given a browser that holds the former host's step-in cookie When the new host signs in on it Then no step-in is active, and reading that seat's orders needs a new confirmation.
- [ ] **AC-3.9** Given an invite-only instance and an account with no host right When it takes a game over Then it still may not create a game, during or after.
- [ ] **AC-3.10** Given an account that took a game over When `games:assign` moves the game on Then the account is not marked as having hosted; and the account the operator assigns to has host right.
- [ ] **AC-3.11** Given an account that took a game over and was invited When an admin removes its host right Then it is removed.

### Story 4: The operator does it for someone

**As an** operator **I want** a task **so that** I can honour a request that came by email.

- [ ] **AC-4.1** Given an account with no running hosted game When `accounts:delete EMAIL=<address>` runs, the address in any capitalisation with spaces around it, Then the account is deleted as above and the output holds no address.
- [ ] **AC-4.2** Given running hosted games and no choices When the task runs Then it exits non-zero, lists each game's public id and candidate powers, and changes nothing.
- [ ] **AC-4.3** Given `HAND=<id>:<power>,…` and `RETIRE=1` (retire every running game not named in `HAND`) When the task runs Then each game is handed or retired and the account deleted.
- [ ] **AC-4.4** Given the only admin When the task runs Then it exits non-zero, says to add another admin first, and changes nothing.
- [ ] **AC-4.5** Given an address with no account but with invitations or sign-in links When the task runs Then those are removed or cleared and it says how many.
- [ ] **AC-4.6** Given no `EMAIL`, text that is not an address, a malformed `HAND`, or a `HAND` naming a game the account does not host or that is over, or a power that is no candidate When the task runs Then it exits non-zero and changes nothing.

### Story 5: Delete from my phone

**As a** person **I want** to see what happens and prove it is me **so that** nobody else at the table deletes my account.

- [ ] **AC-5.1** Given a signed-in account page When "Delete my account" is tapped Then `/account/delete` says what goes, what stays, which seats stay as guest seats, what happens to each hosted game, and writes nothing.
- [ ] **AC-5.2** Given running hosted games When the page is drawn Then each offers one choice per candidate, named by power only, and "Retire it", none chosen; with no candidate it offers retire alone and says why.
- [ ] **AC-5.3** Given a running game with no choice made When "Email me a code" is sent Then the page says to choose, nothing changes and no code is sent.
- [ ] **AC-5.4** Given an account with passkeys When it opens the page Then the emailed code is the only way offered to delete.
- [ ] **AC-5.5** Given choices made on the page When the person asks for a code and enters it within 15 minutes Then the account is deleted in that request with those choices.
- [ ] **AC-5.6** Given no code, a wrong, used or expired code, another account's code, a sign-in code, a passkey assertion or a signed-in session alone When deletion is sent Then nothing changes.
- [ ] **AC-5.7** Given the only admin When they open the page Then it says why and offers no way to delete.
- [ ] **AC-5.8** Given a deletion that succeeds Then the browser is signed out, keeps its seat cookies, lands on the home page with the goodbye banner, and Back shows no account page from the snapshot cache.
- [ ] **AC-5.9** Given a right code and choices that no longer stand When deletion is sent Then nothing changes, the page is drawn again, and the code still works.

### Story 6: Others find out

**As a** player **I want** to know the host changed **so that** I know who reveals and who can step in.

- [ ] **AC-6.1** Given a handed-over game, its seat still claimed by the host account When that seat's page is drawn before the next reveal Then it says they host now; signed out, it says to sign in to run it. A reissued or released seat, a retired or finished game and a later hand-over's other seats show no such line.
- [ ] **AC-6.2** Given a handed-over game When a seat or the host reads the history Then a section outside the phase timeline says which power took over as host and when, also during an open phase and in a retired game. It tells a past event, so it stays true after a later reassignment.
- [ ] **AC-6.3** Given open seat and host pages of a hosted game that was not already retired When the deletion commits Then each is sent a refresh and the former host's host routes answer the stranger response from the commit. The operator's task does not wait before closing the account's connections, so the person's own page may stay as it was until it loads another.
- [ ] **AC-6.4** Given the deleted account's open cable connections When the deletion commits Then they are closed, and a reconnect is admitted to no host stream.

### Story 7: In the native shells

- [ ] **AC-7.1** Given the path configuration When `/account/delete` and its code page are classified Then both are sheets.

## Functional Requirements

### FR-1: One write, all or nothing
**Must:** run the whole deletion (last-admin check, running games, choices, every removal) in one write transaction, reading each guard afresh under the lock, past the request's query cache; send refreshes and close connections only after the commit; answer a second request for a deleted account as signed out.
**Must not:** leave a partial deletion, call a mail server inside the transaction, or trust anything the confirmation page was drawn from.

### FR-2: Every host write asks again who the host is
**Must:** each write a host route makes reads, inside its own transaction and past the query cache, that the account making the request is still the game's host; if not, write nothing and give the stranger response. This guard comes before the retired-game one. Without it, a reopening in flight would leave a running game with no host.

### FR-3: Races
Each has a spec that goes through a request with the query cache on (`phase-lifecycle.md`, "Revealing a phase").

| Other action | If it commits first | If the deletion commits first |
|---|---|---|
| Create a game | Deletion is refused: a running game with no choice | Nothing written, signed out |
| Claim a seat | The claim is cleared | Nothing written, signed out |
| Claim a playtest game | Refused if the game is still going; a finished one becomes hostless | Nothing written, signed out |
| `games:assign` to the account | The same | The task says there is no account |
| Accept an invitation | The row is removed with the account | Nothing written, signed out |
| An admin sends an invitation while deleting themself | The row is deleted | No row is made |
| Passkey sign-in or registration | Its rows go with the account | Refused as an unknown passkey is |
| Sign-in link or code | The session goes with the account | The link is gone: "didn't work" |
| The chosen candidate releases or is reissued | Deletion is refused, page drawn again | The release applies and the account keeps hosting; the reissue is refused (FR-2) |
| The chosen candidate deletes their account | Deletion is refused, page drawn again | Their deletion is refused until they choose for this game |
| A reveal, draw or reopening | The choice is checked against the state under the lock | FR-2 |
| The other admin is removed or deletes | The second is refused as the only admin | — |
| The same deletion twice | — | The second answers signed out |

**Must not:** answer any of these with a 500.

### FR-4: The host's own seat
**Must:** be the seat of the game's latest hand-over record, and with none the game's first seat, as today. Every reader (the step-in list and its guard, the foreign-seat redirect, the seat link, "your own seat", resumable games) uses that one definition. The home page's query count does not grow with its games.
**Must not:** change when a seat is claimed, released or reissued.

### FR-5: Step-ins end at a hand-over
**Must:** a step-in made at or before the game's latest hand-over is never active; the equal instant counts as before, so the former host's can never carry over. Its record and the notice to that seat's player stay.

### FR-6: The former host's seat
Stays as it is: held, with its orders, its cookie and its link. Its claim ends with the account. To the new host it is another player's seat: seeing its orders needs a recorded step-in, and a reissue deletes its saved orders first.

### FR-7: What the new host gains
Reveal, reopen, draw, retire, close joining, reissue, step-in, board editor, flag dismissal: everything any host has, each recorded as now. No order is shown without a recorded step-in or a reveal.

## Design and Contracts

### Data Model
- `games`: the check becomes "not both a host account and a host link digest" (was "exactly one"). New `host_by_handover`, boolean, not null, default false: true after a hand-over, false after `games:assign` or for a game the account made.
- `invitations.sent_by_id`: may be null. Nothing creates a row without a sender.
- `handovers` (new): `seat_id` (not null, foreign key), `created_at`. Append-only. No account, no name. No phase, so a reopening or draw that removes a phase keeps the record.
- `deletion_codes` (new, second pull request): `account_id` (foreign key, removed with the account), HMAC of the code, expiry, wrong tries, created time. No address.

### Invitations, in this order
1. Delete rows the account used (the right they gave goes with the account).
2. Delete unused rows it sent; clear the sender of used ones.
3. Delete unused rows holding its address; clear the address of used ones.

Also delete every sign-in link for the address and every passkey challenge of the account.

### Host right
A game taken over gives no right to create others, because only admins invite hosts and a host cannot invite another. A hosted game counts only when `host_by_handover` is false. Readers, changed together: `host_right?` through `has_hosted?` (so `may_create_games?`, `removable_host_right?`, the invitation page's "already able"), `with_host_right` (the admin Hosts list), `remove_host_right` (its guard), and `assign_host!` (marks the previous host only for a game that counted, and clears the mark on the game). The Hosts list still shows every game a listed account hosts.

`docs/architecture.md`, "Creating a game", says an account that "has already hosted a game" may create one. #422 records the exception there, outside this side's pull requests.

### Who reads an account, and what it does when the account is gone

| Place | When gone |
|---|---|
| `GameAccess#host?`, `#require_host` and every host controller, `ReadingAccess`, step-ins | No host: false, the stranger response |
| `Game#hosted_by?` (`HostFlagsChannel`) | Rejects |
| `Game#claimable?`, `claim!`, claim proof, "Claim your games" | Not claimable: no digest. `claim!` racing a deletion: foreign-key error, answered signed out |
| `GameAccess#seat_of`, `ResumableGames`, `SeatsHelper`, claim callout | The claim is cleared: a guest seat |
| `Seat#claim_by`, `Game.start!`, `Session.start`, passkey registration | Foreign-key error in a race: answered as above |
| `Invitation#accept!` (`account.reload`) | Raises in a race today: answered signed out |
| `InvitationAcceptancesController` `redeemed_by_id` check | Never matches; the row is deleted |
| `Account#retired_games?`, account page "Your seats" and "Retired games", `SeatReleasesController` | Only for the signed-in account: nobody |
| Reissue page's "An account has claimed this seat" | Not shown |
| `Invitation belongs_to :sent_by` | Becomes optional |
| Admin invitations `sent_by.email` | "Sent by a deleted account" (would raise today) |
| Admin invitations `redeemed_by.email` | Such rows are deleted |
| Admin games `host_account&.email` | "No host" (was "No host yet") |
| Admin hosts list and removal | Not listed; a removal for a gone id is the stranger response |
| Cable connection `account_id` | Connection closed |
| Lost-seat line, "ask the host" | Unchanged; nobody can reissue |

### Words

| Where | Words |
|---|---|
| Account page | "Delete your account" / "Your email address, name and passkeys are removed. Games keep their history." / button "Delete my account" |
| Confirmation | "Delete your account?" / "This happens at once. It can't be undone." |
| What goes | "Your email address, name and passkeys. Every phone and computer signed in to this account is signed out." |
| What stays | "Games keep every order and result. Game names and the notes on board flags stay too." |
| Your seats | "<Power> in <game>. The seat stays. A phone that already holds it keeps playing. You can't open it on a new phone." |
| Games you host | "A game that's still going needs a host. Choose what happens to each." / "Hand it to <Power>" / "Retire it", "Ends for everyone, with no winner." |
| Under the choices | "The new host can reveal, step in for a seat and change the board, each recorded as now. Your own seat stays and plays on from a phone that holds it. Only players who claimed their seat are listed." |
| No candidate | "No other player has an account, so you can only retire <game> here. To keep it going, go back and ask a player to claim their seat." |
| Games that are over | "1 game you hosted that's over stays, with no host." (plural: "games", "are over", "stay") |
| Check | "We'll email a code to <address> to check it's you." / "Email me a code" / "Back" |
| Check with no mail server | "This server sends no email. The person who runs it can give you a code." / "Get a code" / "Back" |
| Code page | "Check your email" / "We sent an 8-digit code to <address>. It works once, for 15 minutes." / "Code" / "Typing it and pressing the button deletes your account." / "Delete my account" / "Send again" / "Back" |
| Wrong code | "That code didn't work.", as signing in says |
| Only admin | "You're the only admin of this server. Someone else must be made an admin first. The person who runs the server can do it." |
| Refused | "Something changed. Check your choices." / "Choose what happens to each game." |
| New host | "You host this game now. The last host deleted their account." with "Go to the host page"; signed out: "Your account hosts this game now. Sign in to run it." |
| History | "<Power> took over as host at <time> on <date>." |
| Code page with no mail server | Heading "Enter your code"; "This server sends no email. Ask the person who runs it for the code." in place of the "We sent" sentence; "Get a new code" in place of "Send again" |
| Goodbye | "Your account is deleted. If your phone saved a passkey for this server, you can remove it in the phone's settings." |
| Admin | "No host" / "Sent by a deleted account" |

### Interface Contracts
- **Task:** `bin/rails accounts:delete EMAIL=<address> [HAND=<public id>:<power>,…] [RETIRE=1]`. Prints public ids, powers and counts only. Exit 0 on success (an address with no account included), non-zero on every refusal.
- **`GET /account/delete`:** signed in only; `no-store` and the Turbo no-cache tag; writes nothing. It shows game names and claimed powers, so the secrecy route table and the name sweep list it.
- **Deletion requests:** carry `choice[<public id>]` = a power or `retire`, and the code. Asking for a code carries the choices to the code page, which sends them with the code; the server stores none. A choice for a game that is no longer running and hosted is ignored. Every deletion form carries `data-session-change`. Exact paths are the plan's.
- **Order of checks:** choices are checked before a code is sent or spent, and again under the lock. A right code is spent only by a deletion that happens; a wrong one counts as a try.
- **Code:** 8 digits, 15 minutes, one use, sent only to the account's address, in an email with no link. It deletes and never signs in. Limits: 5 per 15 minutes and 20 a day per account, 10 per 3 minutes per client for asking and for entering, 10 wrong tries a day. With no mail server the code is logged with the account number and no address. Its request parameter is filtered from logs.
- **No passkey proof:** a passkey does not count. A signed-in session can add one with no further check and then sign in with it, so a stolen session could delete the account; and deletion is the one thing signing in by email can't undo. `access.md` says so.

### Migrations on a filled production database
The image runs `db:prepare` when the server starts. SQLite changes a check or a column's nullability by copying the table, so `games` and `invitations` are rebuilt inside the migration's transaction with foreign keys deferred to the commit.

| Migration | On existing rows | `db:rollback` |
|---|---|---|
| Hostless games and hand-overs: new check, `host_by_handover`, `handovers` | Every row already satisfies the new check; ids, indexes (the partial join-code one included) and child rows are unchanged; the column fills with false | Gives each hostless game a digest beginning `void-`, which no token can match, restores the old check, drops the column and table. The up migration removes `void-` digests again |
| Optional sender | No row changes | Deletes used invitations with no sender (they are removed 30 days after use anyway), then requires a sender |
| `deletion_codes` (second pull request) | New table | Drops it |

Rolling back loses the hand-over records for good: the host's own seat goes back to the first seat, and after migrating again a taken-over account counts as having hosted. Deleted accounts never come back. Each migration's spec runs it up and down on a database filled with games, seats, phases, orders and invitations. The old server writes for a moment while the new one migrates; SQLite's 5-second busy wait covers a rebuild of tables this small.

### If the deploy is undone after the migrations ran
The previous release runs against the new schema:
- A hostless game has no host and stays unclaimable. The admin list says "No host yet".
- A sender-less invitation makes the old admin invitations list fail. Deleting that row at `/admin/invitations/<id>/delete`, or deploying the new release again, fixes it. Rows go by themselves 30 days after use.
- In a handed-over game the old release treats the first seat as the host's own. Opening their own seat, the new host loses its seat cookie and is sent to a step-in; confirming it records a step-in against their own seat. The former host's seat gets no step-in guard: its saved orders are still not shown without a reissue, which deletes them.
- The old release ignores the taken-over mark, so such an account may create games while it runs, and a game it creates then counts. If the operator runs the old `games:assign` on a taken-over game, the account is marked as having hosted for good, and the game stays marked as taken over.
- New tables are not read. Rows the old release writes satisfy the new schema.

The first pull request's `CHANGELOG.md` line, or `web/README.md`, tells the operator to take a backup before this release, because rolling it back loses the hand-over records.

## Non-Functional Requirements

### Performance
The confirmation page's queries do not grow with the number of seats or finished games.

### Security
- The address reaches no log, no URL and no output that was not given it.
- A signed-in session alone never deletes.
- A candidate is shown to the host by power only.
- Forgery protection on every write.

### Reliability
A failed deletion changes nothing and says so. A failed broadcast or cable close never undoes a committed deletion.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| Refused for a new running game or a lost candidate | Nothing changes; the page is drawn again with "Something changed. Check your choices." |
| Code email fails to send | Same page as a sent one; one log line with the error's class |
| Rate limit | The app's "too many tries" page |
| Deletion raises | Rolled back; the usual 500 |

## Accepted

- The rate limits of the sign-in forms and of emailed invitations keep a SHA-256 of an address in the cache until the cache drops it.
- Old log lines (sign-in on a server with no mail) and backups still hold the address; `web/README.md` says so.
- A finished game left without a host can't be reopened or retired, so it stays on its players' home pages. `games:assign` can give it a host.
- A new host reads the open board-flag notes written to the former host, and a note may hold an order its player typed.
- A new host's address appears against the game on the admin's games list.
- Other players learn of a new host from the history, not from their seat page.
- A phone asleep through a hand-over may show the old page until it next loads one.
- A passkey stays saved on the person's device and no longer works.
- A new account for the same address can claim a seat again from a phone that still holds its cookie, as any guest can.
- `games:assign` leaves the host's own seat where it was.

## Open Questions

None.

## Out of Scope (Future Considerations)

- Handing over a game at other times.
- The guide's account page pictures and text, and the native shells' bundled copy of the navigation rules, may need updates. The second pull request lists them.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2027-01-01 | Draft |
| 1.1.0 | 2027-01-01 | AC-1.9 and AC-1.10: deleted rows leave the database files (added by the coordinator) |
| 1.1.1 | 2027-01-01 | The notice is at the top of the seat page; the history row gives the date; the task does not wait before closing connections |
| 1.1.2 | 2027-01-01 | AC-6.3 says what the task's no-wait means for an open page; the cache keeps digests until it drops them (implementation review) |
| 1.1.3 | 2027-01-01 | The words for a wrong code, which the Words table lacked |
| 1.1.4 | 2027-01-01 | On a server with no mail the code page is headed "Enter your code" and offers "Get a new code"; a refusal shows as the app's error banner (coordinator, from the pictures) |
