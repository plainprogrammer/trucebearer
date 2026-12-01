# Feature 043: Hosts sign in, and the host link is retired

**Status:** Approved
**Version:** 1.1.1
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #43 (decisions: #32 closing comment and the passphrase comment of 30 November 2026)
**Branch:** `web/43-host-accounts`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.1.1 | 2026-12-01 | Amended by spec 181 (claimed seats on the home page, #181), a patch: **D6**, **D10** and **AC-6.4** say that the claimed-seat source is built by #181, not by #44, and that a claimed seat is a card too. No behaviour of this spec changes |
| 1.1.0 | 2026-12-01 | Amended by spec 044 (claiming a guest seat, #44). **AC-8.3:** the comparison of a signed-in and a signed-out browser leaves out the claim offer on a seat page, which by design names the signed-in viewer's own email and says "sign in" to the other (spec 044 D3, D16); every other part of the answers stays equal. No other behaviour changes |
| 1.0.1 | 2026-12-01 | Patch while planning (Opus plan review): D7 and AC-9.3 let `.empty-state` share the game card's selector, with one rule of its own, at most 150 added bytes in all, because a copy of the card's box costs about 230 bytes. No behaviour changes |
| 1.0.0 | 2026-12-01 | Approved at Gate A by the coordinator under the maintainer's delegation. The maintainer approved D5 (a valid host cookie also proves a claim), the shape of the return piece (D12, confirmed to #44) and the same-account redirect (D4 check 1). No text change besides this row, the status and the marks on D5 |
| 0.2.2 | 2026-12-01 | D12 registers a second target, a game's own page (`/games/<12 characters>`), for #44's return after claiming a seat (spec 044 D4), and names the cookie `sign_in_return`; AC-4.13 follows |
| 0.2.1 | 2026-12-01 | Patch after the second Fable review (approve with minor fixes, no blocking left): AC-3.1, AC-3.2, AC-3.3 and AC-3.7 are scoped to the host-only routes and say what the "host or seat" routes do; AC-1.3, AC-4.15 and AC-5.3 name the host account's redirect; D12 takes the path after a successful sign-in; the digest's readers agree in FR-2 and AC-3.8; and small wording fixes |
| 0.2.0 | 2026-12-01 | Changed after the first Fable review (changes required: 6 blocking, 24 non-blocking; all taken).<br>• **B1:** the account that already hosts a game is sent to its host page by the link, by the claim `GET` and by the claim `POST`, and AC-4.3 and AC-4.4 now agree (D4).<br>• **B2:** a table of the host routes is added and the ACs point at it.<br>• **B3:** the claim `POST` has its own order of checks (D4).<br>• **B4:** on the cookie path no token enters the page, and a present `token` is the only proof considered (D4, D5).<br>• **B5:** the amendment list now covers specs 022, 023, 024, 046 and 121 and three README sections (Story 11).<br>• **B6:** the passkey landing is JSON, and the places a token may appear are listed (AC-4.7, AC-4.9).<br>• Non-blocking: the return cookie's life cycle and name clash (D12), exactly-one check constraint, restrict FK, migration notes, split and testable ACs, placeholders removed, a rule for a host signing in on a player's phone (AC-3.6) |
| 0.1.0 | 2026-12-01 | First draft, for review and Gate A. The maintainer answered the four product questions on 1 December 2026, all as recommended (D3, D4, D6, D8); for Q2 a signed-out host returns to the claim page after signing in, through one narrow return path (D12). D5 (a host cookie also proves a claim) was this draft's own and the maintainer approved it at Gate A |

## Problem Statement

In the playtest a host is whoever holds a secret link or its cookie (specs 021, 028). The link is shown once, a lost cookie is a lost game, and nothing says whose game it is. Spec 042 added accounts and made signing in possible, and changed nothing for hosts. 1.0 needs a host to be a person: someone who signs in on any phone and finds their games, with the secret link gone.

This spec makes hosting a game belong to an account. Creating a game needs one, every host-only page and action checks the signed-in account, and the host link is retired. The playtest games that exist already can be attached to the account of the person who hosted them. Joining and playing never need an account.

## Goals

- Creating a game needs a signed-in account. The instance passphrase stays as an optional setting: when `TRUCEBEARER_PASSPHRASE` is set, creating a game still requires it; when it is unset or blank, any signed-in host can create a game (D2).
- A game has one host account. Every host-only page and action is open to that account and to nobody else (D1, D9).
- The host link and the host cookie never again grant host rights. A new game has no host link at all (D1, D2).
- A playtest game is attached to an account once, by a signed-in person who proves they hosted it: with the host link, or with the host cookie the browser already holds (D3, D5).
- The home page lists the games a signed-in host runs, together with the guest games the browser holds, and says so plainly when there are none (`.empty-state`, D6).
- The maintainer can attach or reassign a game with one command (D8).
- Guest seats, joining and playing are exactly as they were (D10).

## Non-Goals

- Claiming a guest seat with an account (#44, built in parallel). A host's own seat stays a guest seat, held by a token in a cookie (spec 021).
- Handing a game to another account, a co-host, or any admin role. One account hosts a game for its life (D8).
- Showing an account's name or email to anyone but its owner (spec 042 D1).
- Any change to the sign-in, passkey or session code of spec 042, except that a game's access check now reads the signed-in account (D1) and every sign-in landing first takes D12's return path.
- A page of all games on the instance, deleting a game, deleting an account.
- Any change to `adjudicator/`, `.github/`, root files or `docs/architecture.md`. A follow-up root pull request records what this spec changes there (see "Follow-up for the root documents").

## Users and Context

**Primary users:** a host on a phone at about 360 pixels wide, who creates a game, hosts it for weeks and comes back to it on whatever phone is to hand.
**Secondary users:** the playtest hosts, who hold a host cookie or a saved host link for a game that already exists; and a self-hoster who sets or leaves out the passphrase.
**Usage context:** the table, or away from it. A host opens the app and wants "my games" without a secret to find.
**Mental model:** "I sign in, my games are there."

## Decisions

**D1. The host of a game is an account (the Issue).** `games` gains `host_account_id` (null for a playtest game that nobody has claimed yet). `host?(game)` is true only when a signed-in account's id is the game's `host_account_id`. The host link, the host token and the `host_<id>` cookie grant no host right, ever. This is the one place an access check reads the account session: spec 042 D14 said none did, and is amended (Story 11). No other access check changes: a seat is still held by its cookie, the step-in cookie still names a recorded row (and still needs `host?`), a stranger still gets the one 404 response, and the channels read no account.

**D2. Creating a game needs an account, and the passphrase is optional (the Issue; decided by the maintainer on 30 November 2026).** `GET /games/new` and `POST /games` from a signed-out browser redirect to `/sign-in` (303 for the POST, no return address, as spec 042 does for every page that needs an account). When `TRUCEBEARER_PASSPHRASE` is set and not blank, the new-game form has the passphrase field and the post requires it, with the same message and the same always-run comparison as spec 021 AC-1.7. When it is unset or blank, the form has no passphrase field and the post needs none: the "Creating games is turned off" page and its 403 are gone, and so is the log warning about it. The rate limit of `POST /games` (10 per 5 minutes per client, spec 021 FR-8) stays. The game's host account is the signed-in account. The browser still receives the host's own seat cookie, as before.

**D3. Attaching a playtest game: the person who proves they hosted it claims it, once (decided by the maintainer, 1 December 2026, Q1).** A game is claimable while it has no `host_account_id` and still has its `host_token_digest`. Proof of the token is either the host link's `token` or a valid `host_<id>` cookie in the browser (D5). A signed-in person who has the proof sees a confirmation page that names the account's email address, and a button that says so; the button claims the game in one atomic write: the game gets the account as its host, and its token digest is erased in the same statement, and only if no account has claimed it. Erasing the digest is what retires the link for everyone else: after a claim, no token matches. The claimer's host cookie for that game is deleted. Two people claiming at once: exactly one succeeds. Alternatives weighed: the maintainer assigns every game by hand (D8's command stays for that, and for a lost link); a link that needs no confirmation click (rejected: a `GET` that changes a game is spent by mail scanners and previewers, as spec 042 D5 says).

**D4. What the host link does after retirement (decided by the maintainer, 1 December 2026, Q2).** It never grants a right by itself. For `GET` and `POST` of `/games/:id/host-link` alike, the checks run in this order and the first that applies is the answer:

1. **The account that already hosts the game** (signed in, and the game's host account): 303 to the host page, or to the seat page when the browser holds the host's own seat. It tells only the host, so a host who taps the old link, or presses the button twice, lands in their game.
2. **The proof.** A present `token` parameter is the only proof considered: a wrong one fails even beside a valid cookie, and that cookie is kept. With no `token`, a valid `host_<id>` cookie is the proof (D5). No game, a game that is already claimed (no digest), no proof, or a wrong one: the stranger 404 (`stranger!`), whoever asks, signed in or not.
3. **Signed out, proof right.** `GET`: 200, a page that says to sign in first, with a "Sign in" link; it also sets the return cookie of D12, so that signing in leads back to the claim page. `POST`: 303 to `/sign-in`, the same cookie set, nothing claimed (this answers a session that expired or was ended elsewhere between the page and its button; a browser that signed out itself fails forgery protection first, as its Rails session was reset).
4. **Signed in, proof right.** `GET`: 200, the claim page, naming the account's email address, with a "Claim this game" button (a `POST` of the same path). `POST`: the one atomic claim of D3, then 303 to the host page (or the seat page). A claim that loses a race to the same account is answered by check 1, and to any other account by check 2 (the stranger 404).

On the link path the token is a hidden field of the claim page. On the cookie path the page and its form carry no token and the `POST` reads the cookie again. After sign-in the person returns to the claim page through D12's one narrow path, and there is a button to press: signing in alone claims nothing. After a claim the link grants nothing: for the new host it is the redirect of check 1, and for everyone else the stranger 404.

**D5. A valid host cookie proves the token too, so a playtest host who never saved the link is not locked out (added by this spec and approved by the maintainer at Gate A, 1 December 2026; the Issue says existing games are attached).** The link was shown once, and many playtest hosts hold only the cookie. A valid `host_<id>` cookie (the signed token that matches the digest, as `host?` checked it in the playtest) is accepted as the proof of D3 when the request carries no `token`: `GET /games/:id/host-link` from a browser with a valid cookie for that game is the claim page of D4, and the cookie's value is never written into a page, a form or a header. The cookie never grants a host right. The home page lists such games under "Claim your games" (D6) whether or not the browser is signed in. A cookie that no longer verifies is deleted by the stranger response, as today. The three readers of a `host_<id>` cookie are the proof (this decision), the "Claim your games" list (D6) and the stranger response's clean-up, all through one method that says whether the cookie is a valid proof.

**D6. "Your games" is the home page's list; an empty one says so (decided by the maintainer, 1 December 2026, Q3).** The existing "Your games" section stays on the home page. For a signed-in browser it holds the games the account hosts plus the guest games the browser's cookies prove, one card per game, newest first, with "You host this game" on the hosted ones. A game that is both hosted and held through a seat cookie is one card, to the host's own seat page when the browser holds that seat and to the host page otherwise (spec 028 D5). The list is built from one or more sources, each a method that returns entries for the browser (the account's source returns at most its 40 newest games, as the cookie source examines at most 40 ids, spec 028 D2); a later source is added by naming it in one list, and #181 adds its claimed seats that way. Below it, "Claim your games" lists each claimable game of D5, as a `.game-card` linking to its claim page, with the line "Claim it to keep hosting it." The signed-out home page lists guest seats only (and "Claim your games" when it holds a valid host cookie), with "Sign in to host a game" in place of "Create a game". When a signed-in browser has no card of any kind, the home page draws `.empty-state` in place of the list, which says the browser has no games yet; the two buttons stay under it. No page lists games by account to anyone but the signed-in account.

**D7. The shape of `.empty-state`.** One block of body text on the page, with the muted text colour and the same box as `.game-card`, no glyph and no colour of its own: it is a sentence and nothing to tap. It shares the game card's box (its selector joins the game card's rule) and adds one rule for the muted text colour, at most 150 added bytes of CSS in all and no new token, and it is added to the stylesheet only after #174 has made room: the stylesheet has 21 bytes of its limit left. `/styleguide` shows it, and the design-system catalog marks it built.

**D8. No hand-over, no co-host in 1.0; the maintainer can reassign (decided by the maintainer, 1 December 2026, Q4).** A game has one host account for its life. The rake task `games:assign GAME=<public id> EMAIL=<address>` sets a game's host account to the existing account with that address and erases its token digest, for a game that is claimable or one that already has a host. It refuses an unknown game or an address with no account (nothing changes, a message, a non-zero exit), creates no account and sends no mail. It is the way to attach a game whose host lost both the link and the cookie, and the way out for a lost account. A reassigned host's open pages keep the signed stream names they were drawn with (the status and results streams carry no order, spec 024), which the maintainer accepts. On a Kamal deploy it runs as `bin/kamal app exec 'bin/rails games:assign GAME=… EMAIL=…'`; `web/README.md` says so.

**D9. Every host route goes through the one check.** The host-only controllers are `HostsController`, `ClosingsController`, `ReissuesController`, `StepInsController`, `RevealsController`, `ReopeningsController`, `DrawsController`, `HostResultsController`, `BoardFlagDismissalsController`, the position editor's controllers (`PositionEditing`), and the host's side of `SeatOrdersController` and `OrderPickersController` (stepped-in URLs). `HistoriesController`, `ResultsController` and `ReplacedResultsController` read the host through `ReadingAccess`, and `GamesController#show` and `SeatLinksController` through `host?`. All of them keep calling `require_host` or `host?`; none learns what an account is. A request without the right is the stranger response: the same 404, the same body, whether the browser is signed out, signed in as another account, or holds only a seat cookie, a host cookie or a step-in cookie. A cookie is deleted on a stranger response only as before (a `host_<id>` cookie stays while it is still the valid proof of D5).

**D10. Guest play is untouched (the Issue).** Joining, seat cookies and seat links, order entry, the status and results streams, the join page and the lost-seat note are as they were. A host who signs in on another phone has host controls and no seat there; their own seat is reissued to that phone as any seat is (spec 026 D10), or claimed with the account when #44 ships. This Issue does not change `Seat`. Resumable games keep reading the guest cookies; `ResumableGames` gains the account source and the claimable source of D6, and #181 adds the claimed-seat source.

**D11. Losing the session loses host rights until sign-in.** Host rights follow the account session of spec 042 (30 days from last use). Signing out, or a session that expired or ended, makes the browser a stranger on host pages; the step-in cookie does nothing then (its row still needs `host?`) and works again after signing in, if the cookie is still there. The host's account page is unchanged.

**D12. One narrow way back from sign-in, a small named piece (decided by the maintainer, 1 December 2026, Q2; #44 may reuse it).** Spec 042 sends everyone to `/` after signing in and has no return address, so that no sign-in can be turned into an open redirect. This spec adds the one exception, as a small concern named `SignInReturn`; its contract is the following.

- **Targets.** A short list of targets, each a name and a pattern that a path must match whole, from its first to its last character (a trailing newline is not a match). This spec registers two. The first is the claim page: `/games/` and a 12-character public id and `/host-link`, with an optional `?token=` followed by 1 to 64 URL-safe characters (letters, digits, `_` and `-`) and nothing else. The second is a game's own page, `/games/` and a 12-character public id of letters and digits and nothing else, which #44 needs (spec 044 D4); this spec registers it so the piece has one owner, and #44 only stores into it. A later target is one more entry in the list.
- **Storing.** A path is stored only if it matches a target, in an encrypted, httponly, `lax` cookie named `sign_in_return` (secure under `force_ssl`; there is no query or form parameter, so no request can name a return path) that expires in 30 minutes and holds that path and nothing else. Only server code stores, with a path it built itself, and the claim page does so only when the proof is right (D4), so a person's input never becomes the stored value.
- **Taking.** Every landing of a sign-in (the emailed link, the typed code, the passkey) takes the path after the sign-in has succeeded and before choosing where to land: it reads the cookie, deletes it whatever it held, and uses the path only if it still matches a target; otherwise the sign-in goes where spec 042 sent it. A successful sign-in takes it exactly once. A failed one (a wrong code, an invalid link, a refused passkey) leaves it. Sign-out deletes it, and so does its expiry. The cookie is read by nothing else.
- **A new account** that returns goes to the path and not to "Add a passkey" (the account page still offers it).
- **Another browser.** A sign-in on a browser that does not hold the cookie (the link opened on another phone) lands on `/` as before.
- **The token in the cookie.** A host link's token therefore sits in the cookie for up to 30 minutes, encrypted and httponly, less than the permanent signed `host_<id>` cookie it replaces.
- **A shared browser.** Within those 30 minutes whoever signs in next on that browser lands on the claim page, and a person who is steered into signing in as someone else's account could claim into it. The claim page names the email address, which is the guard, and D8's task is the remedy. The maintainer accepts this residue.

## URLs

| Path | Method | What changes |
|---|---|---|
| `/games/new` | GET | Signed-out: 303 to `/sign-in`. The passphrase field only when it is set |
| `/games` | POST | Signed-out: 303 to `/sign-in`, nothing created. The passphrase checked only when set. No host cookie, no host link |
| `/games/:public_id/host-link` | GET | The claim page of D4 and never a host cookie. Signed out, it sets D12's return cookie. The shared `:links` rate limit (20 per minute per client, with the seat link, spec 021 AC-8.6) and `Referrer-Policy: no-referrer` as before |
| `/games/:public_id/host-link` | POST | Claims the game (D3, D4). The same rate limit |
| `/` | GET | The list of D6 |
| `/sign-in/link`, `/sign-in/code`, `/sign-in/passkey` | POST | After signing in, go to D12's return path when there is one |
| every route of the table below | | Host rights come from the account |

### The host routes

Host only (a request without the right is the stranger 404): `GET /games/:public_id/host`; `GET` and `POST` of `host/close`; `GET` and `POST` of `host/seats/:power/reissue`; `GET host/seats/:power/qr`; `GET` and `POST` of `host/seats/:power/phases/:number/step-in`; `DELETE host/seats/:power/step-in`; `GET` and `PUT` of `host/seats/:power/phases/:number/orders`; `GET host/seats/:power/phases/:number/orders/:province`; `POST host/phases/:number/board-flags/:id/dismiss`; `GET host/phases/:number/results`; `GET` and `POST` of `host/phases/:number/reveal`, of `host/phases/:number/reopen` and of `host/phases/:number/draw`; and under `host/phases/:number/position` the `GET` of the editor, of `units/new`, of `units/:province`, of `owners` and of `date`, `POST units`, `PATCH` and `DELETE units/:province`, and `PUT owners` and `date`.

Host or seat (the host's part changes, a seat's does not): `GET /games/:public_id` (the "Host controls" section), `GET history`, `GET phases/:number/results` and `GET phases/:number/replaced/:reopening` (the host's reading view, through `ReadingAccess`), and `GET seat-link` (a host browser is sent to the step-in confirmation).

## User Stories

### Story 1: Creating a game needs an account (the first test)

**As a** host **I want** to sign in to create a game **So that** the game is mine on every phone

- [ ] **AC-1.1** *(the first test, a request spec)* Given no passphrase is set and a signed-in account When it posts `/games` with a power Then a game exists whose `host_account_id` is that account, the response redirects to the game's host page, no `host_<id>` cookie is set, the host's own `seat_<id>` cookie is, and the host page shows no host link
- [ ] **AC-1.2** Given a signed-out browser When it gets `/games/new` or posts `/games` Then the response redirects to `/sign-in` (303 for the post) and no game, seat or cookie of a game is made, whether or not the passphrase is set and whatever the form holds
- [ ] **AC-1.3** Given a game made by a signed-in account Then its `host_token_digest` is null, a `GET /games/:id/host-link?token=` of any value is the stranger 404 for a signed-out browser and for any other account and a 303 to the host page for the host account (D4 check 1), and `Game.start!` no longer returns a host token
- [ ] **AC-1.4** Given a signed-in account When it posts a power that is not one of the seven Then the response is 422 with "Pick one of the seven powers." and no game is made; and when it posts a name of 41 characters after cleaning Then the response is 422 with "Keep the name to 40 characters or fewer." and no game is made (the rules of specs 021 and 121)
- [ ] **AC-1.5** Given 11 posts to `/games` from one client in 5 minutes, signed in or not Then the eleventh is the 429 response (the limit of spec 021 FR-8 is kept)
- [ ] **AC-1.6** Given the database Then `games.host_account_id` refers to `accounts` and a delete of an account that hosts a game is refused, `host_token_digest` may be null, a game has exactly one of an account and a digest (a check constraint), and after the migration every existing game has the same values as before and no host account

### Story 2: The passphrase is optional

- [ ] **AC-2.1** Given `TRUCEBEARER_PASSPHRASE` set and a signed-in account Then `/games/new` has the passphrase field, a post with the right passphrase makes a game, and a post with a wrong or missing one is refused with "That passphrase isn't right." and status 422, as in spec 021
- [ ] **AC-2.2** Given the variable unset, empty or only spaces and a signed-in account Then `/games/new` has no passphrase field, a post makes a game, and a post that carries a `passphrase` anyway makes a game too
- [ ] **AC-2.3** Given the variable unset Then no page says creating games is turned off, `games/turned_off` is gone, and `GET /games/new` is 200 for a signed-in account
- [ ] **AC-2.4** Given the passphrase, wrong or right Then it is never in the page, a header, a log line or a flash, and the comparison runs for every post that needs it (the spec 021 timing rule)

### Story 3: Hosting is the account (every host route)

- [ ] **AC-3.1** Given a game with a host account and its seats Then, for every host-only route of "The host routes", the host account gets the page or action it got in the playtest, and on each "host or seat" route the host account gets the host's part (`GET /games/:public_id` shows the "Host controls" section only when the browser also holds the host's own seat, as before; without a seat that page is the stranger 404)
- [ ] **AC-3.2** Given the host-only routes When the browser is signed out, or signed in as another account, or holds only the host's own seat cookie, or only a valid legacy `host_<id>` cookie, or only a step-in cookie, Then the response is the stranger 404, identical in status and body to the response for an unknown game (spec 021 AC-5.5's comparison), and nothing is written; and on each "host or seat" route a browser that is not the host account gets exactly what a seat or a stranger got before, with no host part
- [ ] **AC-3.3** Given the host signs out (`DELETE /session`) or their session row is gone or expired Then every host-only route is the stranger 404 at once, and after signing in again the same routes work
- [ ] **AC-3.4** Given a signed-in account that is the host of game A Then it is a stranger on game B's host routes, and on its own game's host routes it is the host whichever phone it signs in on
- [ ] **AC-3.5** Given a host with a recorded step-in cookie When the session ends Then the stepped-in order pages are the stranger 404; and a host signed in again with the cookie still present is let back in; and a signed-out browser with a copy of the step-in cookie never is
- [ ] **AC-3.6** Given a host account signed in on a phone that holds another seat's cookie for the game Then the phone is sent to the step-in confirmation and the seat cookie is deleted, as a host cookie did in the playtest (spec 026 D5), and the README says so; and a seat link opened by a signed-in host account stores nothing, as before
- [ ] **AC-3.7** Given a host-only `POST`, `PUT`, `PATCH` or `DELETE` without a valid CSRF token Then it is refused as before, and with one but no account it is the stranger 404 (every host-only route has a signed-out example)
- [ ] **AC-3.8** Given `app/` Then `host?` is the only reader of `host_account_id` in an access check, `host_token_digest` is read only by the claim, `claimable?`, the proof method and the rake task, and the `host_<id>` cookie is read only by the proof method, which its three readers of D5 share (a scan spec)

### Story 4: Claiming a playtest game with the host link

- [ ] **AC-4.1** *(request spec)* Given a game made before this feature (host account null, digest set) and a signed-in account When it gets `/games/:id/host-link?token=<right>` Then the response is the 200 claim page naming the account, it sets no `host_`, `seat_`, `step_in_` or return cookie and changes nothing, and a second `GET` is the same
- [ ] **AC-4.2** Given that page When the form is posted Then the game's host account is that account, its digest is null, the response is a 303 to the host page (or to the seat page when the browser holds the host's own seat), and `/host` now works for the account
- [ ] **AC-4.3** Given a claimed game Then the same link, by `GET` or by `POST`, is the stranger 404 for any other account and for a signed-out browser with the game unchanged, and the account that hosts it is redirected to its host page (D4 check 1)
- [ ] **AC-4.4** Given two accounts posting the claim at once, or one account posting twice Then exactly one account is the host; the same account's second request redirects to the host page, and the other account gets the stranger 404
- [ ] **AC-4.5** Given a signed-out browser and the right token Then the `GET` page says to sign in first and links to `/sign-in`, it sets D12's return cookie and no other cookie of its own, the token is in no header and not in the body, and a `POST` of the claim form is a 303 to `/sign-in` that sets the return cookie and changes nothing; given a signed-out `POST` with a wrong token or for an unknown game Then it is the stranger 404 and sets no cookie
- [ ] **AC-4.6** Given a wrong token, an empty one, no token with no cookie, an unknown game or a malformed id Then the response is the stranger 404, the same body and status as for an unknown game, signed in or not
- [ ] **AC-4.7** Given the claim page on the link path Then it sends `Referrer-Policy: no-referrer`, `Cache-Control: no-store` and the Turbo no-cache meta tag (spec 021 D6), the token appears only in the query, in the page's hidden field and in D12's stored path (and so in the `Location` header or the passkey's JSON `redirect` of a sign-in landing, which stay `no-store`), and the "Redirected to" log line of each landing shows `[FILTERED]` for it
- [ ] **AC-4.8** Given a claim Then no seat, phase, order or step-in of the game changes, and the claimer's browser holds the same seat cookies as before
- [ ] **AC-4.9** *(request spec)* Given AC-4.5's browser When it signs in by an emailed link, by a typed code, and by a passkey (one example each, from a fresh browser) Then the link's and the code's responses are 303s to the claim page, the passkey's JSON `redirect` is the claim path, the return cookie is gone, the claim page is the 200 page of AC-4.1, and nothing is claimed until its button is pressed
- [ ] **AC-4.10** Given an address with no account that signs in by link in that browser Then the account is made as spec 042 says and the response goes to the claim page, not to "Add a passkey"; and `/account/passkeys/new` is still offered on the account page
- [ ] **AC-4.11** Given the return cookie Then it is encrypted (no path or token in clear), httponly, `lax`, secure under `force_ssl`, expires in 30 minutes, and holds one path; given a tampered or forged value, a path that does not match whole (`//evil.example/`, `https://evil.example/`, `/games/zzzzzzzzzzzz/host`, a claim path with another query, an extra segment, a trailing `%0a` or newline, a 13-character id, a token over 64 characters), an expired cookie, or a cookie already used Then nothing is taken, the cookie is deleted and the sign-in lands where spec 042 sends it; and given a failed sign-in (a wrong code, an invalid link, a refused passkey) Then the cookie is still there afterwards
- [ ] **AC-4.12** Given a wrong token, a claimed game, an unknown game, a signed-in browser, or any stranger page Then no return cookie is set; given a sign-out Then the cookie is deleted; given the same sign-in on a browser without the cookie Then it lands on `/`
- [ ] **AC-4.13** Given the two registered targets Then the claim path (with and without a token) and `/games/<12 letters and digits>` are stored and returned after a sign-in, and every other path is refused, `/games/<id>/host`, `/games/<id>/` and `/games/<id>?x=1` among them; given a third target registered in a spec Then its paths are returned and the first two still are; and a path that matches no target is never stored (a unit spec)
- [ ] **AC-4.14** Given a game claimable by the link and a browser that holds a valid `host_<id>` cookie for it, signed in When it gets the host link with a wrong `token` Then it is the stranger 404 and the cookie is kept; and when it gets the claim page by the cookie Then the page and its form hold no token, and the `POST` claims by the cookie
- [ ] **AC-4.15** Given a signed-in account that hosts a game When it opens that game's old host link, with any token or none Then it is a 303 to the host page, whatever the method

### Story 5: Claiming with the cookie a host already holds

- [ ] **AC-5.1** Given a game made before this feature and a browser holding its valid `host_<id>` cookie, signed in When it gets `/games/:id/host-link` with no token Then it is the claim page of AC-4.1, and posting it claims the game as AC-4.2 does and deletes the browser's `host_<id>` cookie
- [ ] **AC-5.2** Given the same browser, signed out Then the page says to sign in first, links to `/sign-in` and sets D12's cookie with the claim path alone (no token); after signing in the response goes to the claim page, and the home page also lists the game under "Claim your games" (Story 6)
- [ ] **AC-5.3** Given a `host_<id>` cookie that is junk, signed for another game, or for a game already claimed Then it never reaches a claim page: the response is the stranger 404 and the cookie is deleted, except that for the game's own host account (D4 check 1) the response is the redirect, the stale cookie stays and proves nothing
- [ ] **AC-5.4** Given a valid legacy cookie and no claim Then every host-only route is the stranger 404 for that browser, signed in or not (the cookie proves the token, never the right)

### Story 6: Your games, and when there are none

- [ ] **AC-6.1** Given a signed-in account that hosts two games Then `/` lists both as `.game-card`s, newest first, each with "You host this game", each linking to the host page (or the seat page when the browser holds the host's own seat), on a browser that holds no cookie of either; and an account that hosts 41 games lists the 40 newest
- [ ] **AC-6.2** Given a game that is hosted by the account and also has a seat cookie in the browser Then it is one card
- [ ] **AC-6.3** Given a signed-in browser with seat cookies for games it does not host Then those cards stay, as in spec 028, without "You host this game"
- [ ] **AC-6.4** Given a signed-in account with no hosted game, no seat cookie, no claimable game and no claimed seat (spec 181) Then `/` draws one `.empty-state` in place of the list and no "Your games" heading, keeps "Create a game" and "Join a game", and the `.empty-state` text names no game
- [ ] **AC-6.5** Given a signed-out browser with no cookie Then `/` has no `.empty-state`, shows "Sign in to host a game" linking to `/sign-in` in place of "Create a game", and keeps "Join a game"; and its page equals today's for a stranger apart from that button
- [ ] **AC-6.6** Given a browser with a valid legacy host cookie for an unclaimed game, signed in or not Then `/` lists it under "Claim your games" as a card linking to the claim page, and it is not under "Your games"; once claimed it moves to "Your games" for the claimer and is gone for any other browser
- [ ] **AC-6.7** Given a game with a junk, tampered or foreign cookie Then it is not listed, as in spec 028 AC-2.x, and a game of another account is never listed to this account
- [ ] **AC-6.8** Given `ResumableGames` Then a spec that registers a second source finds its entries merged with the others, newest first and one card per game, and the account source reads only the signed-in account
- [ ] **AC-6.9** Given the home page Then it still sends `Cache-Control: no-store` (spec 028 D7), and a signed-in and a signed-out browser with the same guest cookies list the same guest games

### Story 7: The maintainer attaches a game

- [ ] **AC-7.1** Given `bin/rails games:assign GAME=<public id> EMAIL=Ann@Example.org` and an account `ann@example.org` Then the game's host account is that account, its digest is null, the old host loses host rights, and one line names the game and the address
- [ ] **AC-7.2** Given an unknown game or an address with no account Then nothing changes, no account is made, no mail is sent, a message says which was not found, and the task exits non-zero
- [ ] **AC-7.3** Given a game that already has a host Then the task reassigns it, and the previous account is a stranger on it afterwards

### Story 8: Guest play, secrecy and the boundary specs are untouched

- [ ] **AC-8.1** Given the secrecy, boundary and layout specs of the suite Then they pass; the specs that made a host by the link or the cookie make one by signing in an account instead, and a helper writes a game as the playtest made it (a digest and no host account) for the claim specs
- [ ] **AC-8.2** Given `SecrecyRoutes` Then the new `POST /games/:public_id/host-link` is classified `shows: :none`, the `why` of the `GET` host-link, `GET /` and the host page are rewritten for this feature, and the sweep passes with a host account, and finds no order in any response to a signed-out browser, a non-host account or a legacy cookie
- [ ] **AC-8.3** Given the join page, seat link, order entry, status stream and results stream Then their responses to a browser, signed in or not, are equal (a comparison spec), and no stream message or stranger page mentions accounts
- [ ] **AC-8.4** Given a host who hands their phone to a player Then nothing in this feature gives the player the host's rights: the host's seat cookie is a seat, and seat cookies never grant host routes (AC-3.2)

### Story 9: Screens, style guide and the stylesheet

- [ ] **AC-9.1** *(system spec)* Given a browser at 360 pixels Then `/`, as a signed-in account with games, with none, with a claimable game, and signed out; `/games/new`, with and without the passphrase; and the claim page, signed in and signed out, have no sideways scroll and every button and link at least 44 pixels tall
- [ ] **AC-9.2** Given `/styleguide` Then it shows `.empty-state`, the design-system catalog marks it built (#43), and `design_system_spec.rb` checks these words
- [ ] **AC-9.3** Given the stylesheets Then `.empty-state` shares the game card's selector, adds one rule of its own under its own comment, uses existing tokens, and the two add at most 150 bytes, and the total stays within the limit `stylesheet_rules_spec` checks (this lands only once #174 has made room; see Open Questions)
- [ ] **AC-9.4** *(system spec)* Given a signed-in account with no games When it taps "Create a game" and makes one Then it lands on the host page and finds the game on `/`

### Story 10: The commands

- [ ] **AC-10.1** Given `web/` Then `bundle exec rspec` (system specs included), `bundle exec rubocop`, `bundle exec brakeman` and `bundle exec bundler-audit check --update` pass, and Brakeman reports no new warning
- [ ] **AC-10.2** Given the pull request Then its description has the implementation review's findings and how each was handled, the phone-width screenshots and the GIF under "Screenshots", and the follow-up root changes below

### Story 11: The amendments

This feature makes statements elsewhere untrue, so it amends them, each with a changelog row found by the text "spec 043":

- **Spec 042 (the next free minor):** D14 and AC-8.5 say no access check reads the account session, and D14 says the passphrase is unchanged; the host check now reads the session (D1) and the passphrase is optional (D2). Its landing rules (D2, AC-1.2, AC-1.10, AC-4.8) and its "no return address" line gain the one return path of D12, and a pending return outranks the passkey prompt. Its Non-Goal "requiring a host to sign in" is built here.
- **Spec 021 (the next free minor):** the host link, the host cookie, the "Your host link" block, the passphrase's required status, AC-1.7's turned-off page, and the host link's rate limit text (D1 to D5).
- **Spec 022 (the next free minor):** FR-9's route row for the host link ("they set a cookie and redirect"), AC-2.12 and AC-4.4 (the host link, the host cookie).
- **Spec 028 (the next free minor):** the list's host source is the account, and a legacy cookie lists only a claim (D5, D6, D10).
- **Specs 023 (AC-1.7), 024 (the host page's no-cache note), 046 (AC-7.6) and 121 (AC-2.3, AC-4.1, AC-4.2, the host page "needs the host cookie"):** one changelog row each, at the next free patch, says the host is the signed-in account (D9).
- **Specs 026, 027, 047, 048, 049, 050:** each says "the host cookie" or "the host link" in its text; one changelog row each, at patch level, says the host is now the signed-in account (D9). No behaviour of theirs changes.
- **`web/docs/design-system.md`:** `.empty-state` is built (#43).
- **`web/README.md`:** "Playtest access" and the passphrase row are rewritten; the line that calls the host link a password, "Coming back to a game" (which reads every `host_` cookie) and the line that says nothing requires an account yet are updated (FR-5).

- [ ] **AC-11.1** Given specs 021, 022, 023, 024, 026, 027, 028, 042, 046, 047, 048, 049, 050 and 121 Then each has a changelog row that contains "spec 043" and names the sections above, its version line is at least that row's version, and `spec/docs/spec_amendments_spec.rb` checks the rows
- [ ] **AC-11.2** Given `web/README.md` Then it documents hosting with an account, the optional passphrase, the claim by link and by cookie, the host who signs in on a player's phone (AC-3.6), and the `games:assign` task with its `bin/kamal app exec` form, and a new `spec/docs/host_accounts_note_spec.rb` checks these words and that the three outdated lines are gone

## Functional Requirements

### FR-1: Data

One migration: `games.host_account_id` (integer, null, indexed, foreign key to `accounts`), `host_token_digest` changed to allow null (its unique index stays; SQLite allows many nulls), and a check constraint `games_have_one_host_or_one_link` (exactly one of `host_account_id` and `host_token_digest` is null). The foreign key restricts: a delete of an account that hosts a game is refused. SQLite rebuilds `games` for these changes (as the migration that added `name` did); no row's values change. The migration is not reversible once any game has no digest. `Game belongs_to :host_account` (optional) and `Account has_many :hosted_games`; nothing else is added to `Account`.

### FR-2: Models

`Game.start!` takes the host account, stores it, makes no host token and returns the game and the seat token. `Game#claimable?` is "no host account and a digest". The claim of D3 is one atomic update; it, `claimable?`, the proof method and the task are the only readers of the token digest. The rake task's write is one method of `Game` that takes the game and the account.

### FR-3: Access and controllers

`GameAccess#host?` is `Current.account` equals the game's host account; `require_host`, `ReadingAccess`, `send_to_step_in` and `active_step_in` are unchanged in shape. `SignInReturn` (D12) is a concern of the sign-in controllers and the claim page. One method of `GameAccess` says whether a request carries a valid proof (D4 check 2) and is the only reader of the `host_<id>` cookie. `stranger!` keeps its cleanup, with a `host_<id>` cookie counting as valid only while it is a claim proof. `GamesController` requires an account (`require_account`, spec 042 D7) before the passphrase rule. `HostLinksController#show` and `#create` are the claim page and the claim. `ResumableGames` builds from a list of sources, merges entries by game and adds the claimable list. `HomeController` shows `.empty-state` for a signed-in browser with nothing.

### FR-4: Views and style

`games/new` drops the passphrase field when it is not set; `games/turned_off` and the host page's host-link block go; `home/index` gets the sections of D6; a claim view and a "Claim your games" card (the game card with its own note) are new; `.empty-state` is built to D7.

### FR-5: Documents

`web/README.md` rewrites "Playtest access" and the other three lines of Story 11 and the `TRUCEBEARER_PASSPHRASE` row (optional; required to create only when set), and adds "Hosting a game": signing in, claiming a playtest game by link or cookie, the `games:assign` task. `config/deploy.yml` and `.kamal/secrets` keep the passphrase as an optional secret.

## Non-Functional Requirements

### Security

- The only things that grant host rights are the signed-in account and the game's host account. A token or a cookie proves a claim, once, and is then dead.
- A claim is one atomic write; the old token cannot work after it. The claim page and its `POST` give the stranger 404 to every failure of the proof (no game, claimed, no proof, wrong proof), so they do not say whether a token was almost right. The only different answers go to a caller who has the proof (the claim page, or the sign-in prompt when signed out) and to the game's own host account (a redirect).
- No new secret is stored; the digest is erased, never copied. The return cookie (D12) holds only a path that matches a registered target, whole, and expires in 30 minutes; it is never a way to reach an address outside the app.
- Every state-changing route keeps forgery protection and its rate limit. A `GET` changes nothing.

### Privacy

- The home page lists only games the browser's cookies prove or the signed-in account hosts. It names no account, email or other person.

### Reliability

- The migration keeps every game; a game claimed by nobody is still playable and a host with its cookie or link can claim it at any time.

### Accessibility and layout

- Every control at least 44 pixels tall, no sideways scroll at 360 pixels, every field labelled (the new-game form's labels as before).

## Error Scenarios

| Situation | Result |
|---|---|
| Signed-out visit to `/games/new` or post to `/games` | 303 to `/sign-in`, nothing made |
| Passphrase set, wrong or missing | 422, "That passphrase isn't right." |
| Passphrase unset | The form has no field and the post needs none |
| Any host route, not the host (signed out, other account, seat, cookie) | The stranger 404 |
| Claim: wrong token, already claimed (not by this account), unknown game, no proof, junk cookie | The stranger 404, `GET` or `POST` |
| Claim, signed out, proof right | `GET`: a page that says to sign in first, and the return cookie; `POST`: a 303 to `/sign-in`, the same cookie, nothing claimed |
| The game's host account opens the old link or posts the claim again | A 303 to the host page |
| `games:assign` with an unknown game or address | A message, non-zero exit, nothing changes |
| Session over | Host routes are the stranger 404 until sign-in |

## Open Questions

The maintainer answered the four product questions on 1 December 2026, all as recommended. D5, where a valid host cookie also proves a claim so that a playtest host who never saved the link can still attach their game, was added by this spec and approved by the maintainer at Gate A on 1 December 2026.

| # | Question | Decision |
|---|---|---|
| Q1 | How existing playtest games attach | A signed-in person who opens a valid host link gets a confirmation page and claims the game once; after that the link and the old host cookie grant nothing (D3). A lost account is reassigned by the rake task (D8). The cookie as a second proof is D5, approved at Gate A |
| Q2 | What the link does after retirement | D4's ordered checks: signed out goes through sign-in and returns to the claim page by one narrow return path with no open redirect, a small named piece that #44 may reuse (D12); the stranger 404 otherwise |
| Q3 | The empty state and where "Your games" lives | The home page; `.empty-state` for a signed-in browser with no games; "Sign in to host a game" for a signed-out one (D6) |
| Q4 | Handing a game over or a co-host | Not in 1.0; the maintainer reassigns with a task (D8) |

Outside the four: #174 must merge before `.empty-state`'s CSS lands (D7, AC-9.3).

## Out of Scope (Future Considerations)

- A hand-over or a co-host, if the maintainer wants either after 1.0 (Q4).
- A page of every game the account hosts beyond the home page's list, filters, archiving or deleting a game.
- Claiming a seat with an account (#44) and showing a name on a claimed seat.
- Removing the digest column once every playtest game is claimed or reassigned (a later cleanup: until then an unclaimed game needs it).

## Follow-up for the root documents

`docs/architecture.md` already records the passphrase decision (#155). A root pull request must still say that the playtest host link and cookie are retired and a claim attaches a game once (under "Game rules in the app", "Playtest access", and "Accounts and sign-in", "Creating a game"), and add the `games:assign` task next to the sign-in one.

## Verification

| What | How |
|---|---|
| 1.x, 2.x | Request specs of `/games/new` and `POST /games`, with the passphrase set and unset; model specs of `Game.start!` and the constraint |
| 3.x | A table-driven request spec over every host route with five kinds of browser; the secrecy sweep; a scan spec for AC-3.8 |
| 4.x, 5.x | Request specs of the claim page and post, a race spec for the single atomic write, cookie and token cases; the legacy game is written by a spec-support helper |
| 6.x | Request specs of `/` for signed-in and signed-out browsers; a model spec of `ResumableGames` with a second source |
| 7.x | Rake task spec |
| 8.x | The existing specs, with the host helper signing in; the sweep and the comparison spec |
| 9.x | System specs at 360 pixels, styleguide and design-system specs, a stylesheet-size spec after #174; the phone-width screenshots and the GIF come from a media-tagged system spec (`MEDIA=1`, `bin/pr-media`) |
| 10.x | The four commands in `web/` |
| 11.x | The amendments spec and README specs |
