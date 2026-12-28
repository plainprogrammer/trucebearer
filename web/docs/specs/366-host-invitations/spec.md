# Feature 366: Invite hosts by email or a single-use link, from an admin area

**Type:** architectural
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-27
**Last Updated:** 2026-12-27
**Branch:** `web/366-host-invitations`

---

## Problem Statement

The maintainer wants to let playtesters in as hosts a few at a time. The only gate on creating a game today is one passphrase shared by everyone (`TRUCEBEARER_PASSPHRASE`): whoever learns it can host, and it cannot be taken back from one person. Each host should be let in one account at a time, by someone the operator chose.

## Goals

- The operator makes an account an admin from the server; nothing in the app can.
- An admin invites a host by an email the app sends, or by a single-use, expiring link (with a QR code) the admin passes on.
- An operator can make an instance invite-only, so only admins, invited accounts and accounts that have already hosted create games.
- An admin sees who can host, every game, and every invitation.
- The passphrase and everything that reads or documents it are gone.

## Non-Goals

- Invitations by anyone but an admin; a host never invites a host.
- Text messages sent by the app.
- Acting on a game from the admin area (no retiring, reassigning or editing there).
- Making or unmaking admins in the app.
- Restricting who can sign up, join or play.
- Blocking an account that has already hosted a game.

## Users and Context

**Primary users:** the operator (at a terminal on the server), admins (on a phone or laptop), invited people (usually on the phone the message reached).
**Secondary users:** existing hosts, who must keep their right; players, who are unaffected.
**Usage context:** before a game night, one invitation at a time.
**User mental model:** "I send someone an invite; they tap it and can host."

## Settled Before This Spec

`docs/architecture.md`, "Accounts and sign-in" and "Hosting", settles: admins only invite; a rake task marks an admin; an invitation is an email or a copied single-use, expiring link; no SMS; `TRUCEBEARER_INVITE_ONLY` is not a secret, on when set to a true value, off when unset or blank; when on, only admins, invited accounts and accounts that have already hosted may create a game; the passphrase goes.

## Decisions from the Maintainer

- An invitation lives 14 days, emailed or copied.
- It works for whoever accepts it first.
- An admin can withdraw an unused invitation, and can remove host right from an invited account that has not hosted.
- An admin sees hosts (email, how they got the right, their games) and games (name, host, created, phase, state), with no display names and no last sign-in.
- Invite-only with no admin refuses new hosts with the usual words and logs a warning; there is no setup notice on screen.
- A finished invitation's record, the address included, is deleted after 30 days, or at once by an admin.
- The words under "Words".

## Terms

- **Host right** (standing): an account has it when it is an admin, was invited (accepted an invitation and has not had that right removed), or has hosted a game: it hosts one now (open, over or retired), or a game was reassigned away from it. It does not depend on the instance's setting. "Has hosted" outlives a reassignment because `docs/architecture.md`, "Creating a game", gives the right to an account that has already hosted.
- **May create a game:** every signed-in account when invite-only is off; an account with host right when it is on.
- **Invitation state**, the first that applies: **used** (accepted), **withdrawn**, **expired** (its time has passed), **pending**.

## User Stories

### Story 1: The operator sets the instance up

**As an** operator
**I want** to name admins and switch invite-only on from the server
**So that** only people I chose decide who hosts

**Acceptance criteria:**

- [ ] **AC-1.1** Given an account with the address When `bin/rails admins:add EMAIL=<address>` runs (any capitalisation, surrounding spaces ignored) Then the account is an admin and the task prints one line naming the address; running it again changes nothing and says it is already an admin.
- [ ] **AC-1.2** Given no account with the address, or no address When `admins:add` or `admins:remove` runs Then it exits non-zero with a sentence saying so (and, for an unknown address, "Ask the person to sign in once first."), makes no account and sends nothing.
- [ ] **AC-1.3** Given an admin who has sent invitations When `admins:remove EMAIL=<address>` runs Then the account is no longer an admin, every pending invitation it sent is withdrawn in the same transaction, and the task prints how many; its invited mark and its games are untouched. Removing a non-admin changes nothing and says so.
- [ ] **AC-1.4** Given `TRUCEBEARER_INVITE_ONLY` unset, blank, `false`, `0`, `no` or `off` (any case, spaces trimmed) When the app runs Then invite-only is off; `true`, `1`, `yes` or `on` turn it on; any other value stops the app at start with a message naming the variable and the value.
- [ ] **AC-1.5** Given no request of any kind When any page is used Then nothing in the app sets or clears the admin mark (no route writes it).

### Story 2: An admin invites a host

**As an** admin
**I want** to email an invitation or make a link to send myself
**So that** one person gets to host

**Acceptance criteria:**

- [ ] **AC-2.1** Given a signed-in admin on an instance with mail on When they submit an email-shaped address on "Invite a host" Then one invitation is stored (the token's digest only, the normalised address, the admin, an expiry 14 days away), one email with the link is sent in the request, and the response is a 303 to the invitations page with a banner naming the address.
- [ ] **AC-2.2** Given a value that is not an email address (an array and a hash included) When it is posted Then the form is drawn again with status 422 and "Enter an email address.", nothing is stored or sent.
- [ ] **AC-2.3** Given an instance with mail off When the admin opens "Invite a host" Then there is no address field and one sentence says the server sends no email; a hand-made post of an address answers 422 with that sentence, and nothing is stored or logged.
- [ ] **AC-2.4** Given a mail server that fails When an emailed invitation is sent Then the invitation, committed before the send (no database transaction is held across the mail server), is then withdrawn (it may have reached the server, so its link must not be live), the form is drawn with status 422 and "That email couldn't be sent. Try again, or make a link.", and one error line names the failure's class and neither the address nor the link.
- [ ] **AC-2.5** Given a signed-in admin When they press "Make a link to send yourself" Then one invitation with no address is stored and the next page shows the link as text and as a QR code, once, with `Cache-Control: no-store` and the Turbo no-cache tag; a reload or a later visit shows no link and goes to the invitations page saying the link is shown only once.
- [ ] **AC-2.6** Given 3 posts of the email form for one address (normalised) in 24 hours, by any admins, a failed send included When a fourth arrives Then nothing is stored or sent and the form is drawn with status 429 and "That address has had 3 invitations in the last day. Make a link instead." Withdrawing or deleting records does not reset the count.
- [ ] **AC-2.7** Given 20 posts by one admin account in an hour, of the email form and "Make a link" together When the 21st arrives Then it is the app's "too many tries" page with status 429 and nothing is stored or sent.

### Story 3: An invited person accepts

**As an** invited person
**I want** to open the link, sign in, and accept
**So that** I can host

**Acceptance criteria:**

- [ ] **AC-3.1** Given a pending invitation and a signed-in account without host right When it opens `/invitation?token=<token>` Then a page names the account's email address and has one button "Accept invitation"; opening it writes nothing to the invitation or the account.
- [ ] **AC-3.2** Given that page When the button is pressed Then the invitation is used by that account and the account is marked invited, in one transaction, and the response is a 303 to the home page with the banner "Your account can now create games."
- [ ] **AC-3.3** Given a signed-out browser and a pending invitation When it opens the link Then a page says to sign in to accept, with a "Sign in" button, and the invitation's own path is stored as the return; after signing in by link, code or passkey (a new account included) the browser is back on the invitation page with its "Accept invitation" button. A signed-out post of the button stores the same return and is a 303 to `/sign-in`, spending nothing.
- [ ] **AC-3.4** Given two accounts posting the same invitation at the same time When both run Then exactly one is marked invited and the other is told it has been used.
- [ ] **AC-3.5** Given a used, expired or withdrawn invitation When its link is opened or posted by anyone but the account that used it Then status 422 and "This invitation has already been used.", "This invitation has expired." or "This invitation was withdrawn.", each followed by "Ask the person who sent it for a new one."; a signed-out viewer of a used one is also told "If you accepted it, sign in."; nothing is written and no return is stored.
- [ ] **AC-3.6** Given an unknown, incomplete, missing, array or hash token, or a record already deleted When the address is opened or posted Then status 422 and "That invitation link didn't work." with the same second sentence.
- [ ] **AC-3.7** Given the account that used an invitation When it opens or posts that link again while signed in Then it is a 303 to the home page (which says creating is by invitation if its right was since removed).
- [ ] **AC-3.8** Given a signed-in account that already has host right When it opens or posts a pending invitation Then the page says its account can already create games and that the invitation has not been used (status 200 for `GET`, 422 for the post); the invitation stays pending.
- [ ] **AC-3.9** Given 20 requests of `GET` and `POST /invitation` from one client in a minute When the 21st arrives Then it is the "too many tries" page with status 429, whatever the token.

### Story 4: Who may create a game

**As an** operator of an invite-only instance
**I want** creating a game held to people with host right
**So that** hosting is by invitation

**Acceptance criteria:**

- [ ] **AC-4.1** Given invite-only on and a signed-in account without host right When it opens `/games/new` or posts a game (whatever else the post holds) Then status 403 with "Creating games is by invitation" and the words under "Words", and no game, seat or cookie is made.
- [ ] **AC-4.2** Given invite-only on and an account that is an admin, is invited, or has hosted a game (a claimed playtest game, one assigned by `games:assign`, and one that `games:assign` later moved to another account included) When it creates a game Then it is created as today.
- [ ] **AC-4.8** Given an account that hosts a game before the migration runs When the migration has run and invite-only is on Then it may create a game.
- [ ] **AC-4.3** Given invite-only off When any signed-in account creates a game Then it is created as today, and no invitation or admin is needed.
- [ ] **AC-4.4** Given invite-only on and a signed-in account without host right When the home page is drawn Then in place of "Create a game" it says "Creating games on this server is by invitation.", and its empty sentence does not tell the person to create one; "Join a game" stays. A signed-out browser and an account with host right see the home page as today.
- [ ] **AC-4.5** Given invite-only on and no admin account When an account without host right is refused Then one warning line says that no account is an admin and names the rake task; the page is the same as with an admin.
- [ ] **AC-4.6** Given invite-only on When an account without host right joins, takes a power, orders, claims a seat or claims a playtest game by its proof Then each works as today.
- [ ] **AC-4.7** Given any instance When the new-game page is drawn or a game is posted Then there is no passphrase field, a posted `passphrase` is ignored, and no code, configuration or current document in `web/` reads or names `TRUCEBEARER_PASSPHRASE` (the CHANGELOG's history and upgrade note excepted).

### Story 5: An admin sees hosts, games and invitations

**As an** admin
**I want** to see who can host, what games exist and what I sent
**So that** I know who I have let in

**Acceptance criteria:**

- [ ] **AC-5.1** Given a signed-in admin When they open `/account` Then it links to "Admin"; for any other account the account page is unchanged.
- [ ] **AC-5.2** Given an admin When they open `/admin` Then it links to "Invitations", "Hosts" and "Games".
- [ ] **AC-5.3** Given invitations in every state When an admin opens `/admin/invitations` Then each shows, newest first, the address it was emailed to or "Link", its state with the date (pending: the expiry; used: when and by which account's address; expired; withdrawn), who sent it, and "Withdraw" (pending) or "Delete" (the rest); with none it says "No invitations yet."
- [ ] **AC-5.4** Given accounts that are admins, invited, hosts, and only players When an admin opens `/admin/hosts` Then every account with host right is listed by email with "Admin", "Invited <date>" or "Has hosted" (the first that applies) and its games (name or "Started <date>", phase, state); an account without host right is not listed.
- [ ] **AC-5.5** Given games open, over and unclaimed When an admin opens `/admin/games` Then each is listed newest first with its name or "Started <date>", its host's email or "No host yet", the date created, the current phase's title, and "Open" or "Over" (retired games: AC-5.11).
- [ ] **AC-5.6** Given any number of games, accounts and invitations When those pages are drawn Then their number of database queries does not grow with them, and no page holds a display name, join code, public id, order, order count, seat or board flag.
- [ ] **AC-5.7** Given a pending invitation When an admin confirms "Withdraw" Then it is withdrawn and its link is refused (AC-3.5); withdrawing one that is no longer pending writes nothing and returns to the list with "That invitation is no longer pending." Any admin may withdraw or delete any invitation.
- [ ] **AC-5.8** Given a used, expired or withdrawn invitation When an admin confirms "Delete" Then the record is gone, and the account that used it keeps its invited mark; a pending invitation cannot be deleted (the request writes nothing and returns to the list with "Withdraw it before deleting it.").
- [ ] **AC-5.9** Given an account that is invited, not an admin, and has not hosted a game When an admin confirms "Remove host right" Then its invited mark is cleared and, on an invite-only instance, it can no longer create a game. No other account offers the control; a post for one (it created a game meanwhile, say) writes nothing and returns to the hosts page with a sentence saying why.
- [ ] **AC-5.10** Given records finished more than 30 days ago When an invitation is made, the invitations page is opened, or the daily scheduled task runs (on an instance that runs the job queue) Then they are deleted and not listed; younger ones stay.
- [ ] **AC-5.11** Given Issue #364's retired games are in this branch When an admin opens `/admin/games` or `/admin/hosts` Then a retired game reads "Retired", and it still counts as hosted.

### Story 6: Everyone else sees nothing

**As a** table
**I want** the admin area to be invisible and to show no secret
**So that** it opens no way into a game

**Acceptance criteria:**

- [ ] **AC-6.1** Given a signed-out browser, a signed-in account, a game's host, a seat holder and a forged account cookie When any route under `/admin` is requested with its own method and, for a write, a valid form token (an existing and a missing record) Then the response is the stranger response, identical to an unknown game's, whatever the rate-limit buckets hold, and nothing is written or sent.
- [ ] **AC-6.2** Given an admin who is not a game's host When they request its host routes or seat routes Then each answers as for any stranger.
- [ ] **AC-6.3** Given any seat's orders (none, some, all, submitted or not) When an admin opens every admin page Then each is the same in every state.
- [ ] **AC-6.4** Given forgery protection on When an admin's form is posted without the form's token, by an admin or by anyone else Then both get the same refusal (Rails' own, which comes before any check of who asks, as on every route) and nothing changes.
- [ ] **AC-6.5** Given an invitation's link When it travels through a request Then the token appears in no log line, database column or plain cookie, and in no redirect target but the one sign-in return to its own page (which the log shows filtered); every response of `/invitation`, the 429 included, sends `Referrer-Policy: no-referrer` and `Cache-Control: no-store`.

## Functional Requirements

### FR-1: Admins

**Must:** keep the mark on the account, false by default, written only by the rake tasks.
**Must not:** grant the mark from a request, a sign-up, an invitation, or being first.

### FR-2: Invitations

**Must:**
- Make each token from 24 random bytes and store its SHA-256 digest only, as sessions do. A plain random token, looked up by its digest, lets the app tell a used, expired or withdrawn link apart, which a signed message that stops verifying at expiry could not.
- Accept by one conditional write (still unused, not withdrawn, not expired) in the transaction that marks the account, so a link works once even when two requests race.
- Read the account's host right inside that transaction, so two invitations accepted at once spend one.
- Change nothing on `GET`: mail scanners open links before people do.
- Build the emailed link from `TRUCEBEARER_HOST`, never from the request's `Host` header; the copied link is built from the admin's own request, as the join QR code is.

**Must not:**
- Grant anything but the invited mark: no admin right, no session, no account without the usual sign-in.
- Write an invitation link to the log, or put it in a job's arguments. With no mail server there is nothing to send: the admin copies a link.
- Take a return or redirect address from a request. After accepting, the app goes to the home page; the one return path is built by the server from a token of the exact shape.

### FR-3: Who may create

**Must:** check the right on the server for the new-game page and the create post, after the rate limit and the sign-in check and before any validation.
**Must not:** let the setting change anything but who may create a game and what the home page offers; joining, playing, claiming and hosting an existing game do not change.

### FR-4: The admin area

**Must:**
- Check the admin mark on every admin route before anything the app decides for itself, the rate limit and the record lookup included (only Rails' forgery check runs earlier, for everyone alike), and answer everyone else with the stranger response, so no admin route tells an admin's request from a stranger's by its answer to the latter.
- Show only what "What the admin area may show" lists.

**Must not:** give an admin any game route's right; name saved orders, seat tokens or join codes in its queries or pages; link to a game.

### FR-5: The passphrase goes

**Must:** parse the setting in one place, at start-up too, so a typo stops the app (and its rake tasks and console) with the message; remove the field, the check, the variable (`config/deploy.yml` `env.secret` and `.kamal/secrets` included), its log filter entry, its documents and the specs' helper for it; add `TRUCEBEARER_INVITE_ONLY` to `env.clear` and `web/README.md`; say in plain words, in `CHANGELOG.md` and `web/README.md`, that an instance that relied on the passphrase must set `TRUCEBEARER_INVITE_ONLY`, or any signed-in account can create a game, and that a private copy of `deploy.yml` or `.kamal/secrets` should drop the old secret.

**Must not:** keep the variable as a fallback, a second gate or a start-up warning, because each would mean the app still reads it.

## Design and Contracts

### Data Model

- `accounts.admin`: boolean, not null, default false.
- `accounts.hosted_a_game`: boolean, not null, default false. The migration sets it for every account that hosts a game when it runs, and `games:assign` sets it on the previous host when it moves a game, in the same transaction: the only path that takes a game from an account.
- `accounts.host_invited_at`: datetime, null. Set when an invitation is accepted by an account without host right; cleared by "Remove host right". The right lives on the account, not on the invitation, so deleting a record takes nothing from anyone.
- `invitations`: `token_digest` (not null, unique), `email` (null for a copied link), `sent_by_id` (account, not null), `expires_at` (not null; one constant gives the lifetime and the words' "14 days"), `redeemed_at` and `redeemed_by_id` (null together, a database check), `revoked_at` (null; never set beside `redeemed_at`, a database check), `created_at`. An `email` is an address by the account's own rule (ASCII, at most 254 characters, stored lowercase). The two account columns are foreign keys; the app deletes no account.
- A record is **finished** at `redeemed_at`, else `revoked_at`, else `expires_at` once that has passed.
- "Hosts a game now" is read from `games.host_account_id`; a retired or over game keeps its host.

### Interface Contracts

| Method and path | Who | Answer |
|---|---|---|
| `GET /admin` | admin | The three links |
| `GET /admin/invitations` | admin | The list |
| `GET /admin/invitations/new` | admin | The two forms (sheet) |
| `POST /admin/invitations/email` | admin | Sends an emailed invitation; 303, 422 or 429 |
| `POST /admin/invitations/link` | admin | Makes a link; 303 to the link page |
| `GET /admin/invitations/link` | admin | The once-shown link and QR code, else 303 to the list |
| `GET`, `POST /admin/invitations/<id>/withdraw` | admin | Confirm (sheet); withdraw, 303 to the list |
| `GET /admin/invitations/<id>/delete`, `DELETE /admin/invitations/<id>` | admin | Confirm (sheet); delete, 303 to the list |
| `GET /admin/hosts` | admin | The list |
| `GET /admin/hosts/<id>/remove`, `DELETE /admin/hosts/<id>` | admin | Confirm (sheet); clear the mark, 303 to the list |
| `GET /admin/games` | admin | The list |
| `GET /invitation?token=` | anyone holding the token | The page for the invitation's state |
| `POST /invitation` | anyone holding the token | Accept; 303 or 422 |

Anyone but an admin gets the stranger response on every `/admin` route, and so does an admin who names a record that does not exist. Routes take no format suffix, and an `<id>` is any single path segment, so a bad one reaches the controller and not Rails' own page. Paths under `/admin` that are no route get Rails' 404, for everyone alike. Every page is `no-store` with the Turbo no-cache tag.

**The return path.** One new target joins the sign-in return: `\A/invitation\?token=[A-Za-z0-9_-]{32}\z`, stored by the invitation page for a signed-out browser with a pending invitation, replacing whatever was stored (the person just opened the invitation), for the usual 30 minutes.

**Native shells.** Four sheet patterns: `/admin/invitations/new`, `/admin/invitations/<id>/withdraw`, `/admin/invitations/<id>/delete`, `/admin/hosts/<id>/remove`. Every other new page pushes. Every `GET` route is classified in `spec/support/native_pages.rb`.

**Proofs.** Every route is classified in `spec/support/secrecy_routes.rb`, each showing no order. The invariance sweep gets an admin viewer (no seat, host of nothing) with invitation and account ids, so admin pages are compared as an admin sees them; the game-name check adds `/admin/games` and `/admin/hosts` to an admin. Rules of the system documents that change: the account session is also read by the admin and may-create checks (`access.md`); the admin area lists games by account to admins (`access.md`); a game's name also reaches admins (`games-and-joining.md`, `secrecy.md`); no log holds an invitation token.

### What the admin area may show

Account email addresses (hosts, admins, senders, accepters, invited addresses), how an account got host right, and for each game its name or start date, host, creation date, current phase title and state. Each of these game facts is one the game's host sees. Never: display names (the account page promises only its owner sees one), seats or seat claims, sessions, passkeys, sign-in times, join codes, public ids, orders or counts, board flags, notes, history.

### Words

- Account page: "Admin". Admin pages: "Admin", "Invitations", "Hosts", "Games"; button "Invite a host".
- Invite page: heading "Invite a host"; field "Email address"; buttons "Email an invitation" and "Make a link to send yourself"; with mail off "This server sends no email. Make a link and send it yourself."
- Link page: heading "Send this link"; "It works once, for 14 days. It is shown only this time." Reload banner: "A link is shown only once. Withdraw that invitation and make a new one."
- States: "Pending", "Used", "Expired", "Withdrawn". Buttons "Withdraw", "Delete", "Remove host right". Confirmations: "Withdraw this invitation?" / "Its link stops working."; "Delete this record?" / "The address and the dates are removed. Nobody loses a right they already have."; "Remove host right?" / "<email> will not be able to create games on an invite-only server. You can invite them again."
- Accepting: heading "You are invited to host"; "Accept to create games on this server with your account, <email>."; button "Accept invitation". Signed out: "Sign in to accept. If you have no account, signing in makes one. If you end up somewhere else afterwards, open the invitation again." Already able: "Your account can already create games. This invitation has not been used." Done: "Your account can now create games."
- Used, to a signed-out viewer, also: "If you accepted it, sign in."
- Refusal: heading "Creating games is by invitation"; "Your account can't create games on this server yet. Ask the person who runs it for an invitation. You can still join a game and play." Button "Join a game". Home line: "Creating games on this server is by invitation." Its empty sentence: "You have no games yet. Join one with a code."
- Email: subject "Your invitation to host on Trucebearer". Body: "You are invited to host games on Trucebearer at <host>. Open this link to accept. It works once and expires in 14 days:", the link, "If you weren't expecting this, ignore it." It names no inviter, so no admin's address is sent out.

## Non-Functional Requirements

### Performance

- The home page costs no extra query when invite-only is off, and at most two more when on.

### Security

- The stranger response, digest-only tokens, single use, expiry, the rate limits and the redirect rules above.
- Accepted risks: whoever holds an unused link can accept it, which single use, the expiry, withdrawing, and seeing who used it bound; a stolen admin session can send invitations until the admin mark or the session is removed; a link's query string can reach proxy logs and browser history, as a seat link's can; once a record is deleted, the account it let in still shows as "Invited" but not by whom.

### Reliability

- Delivery is made in the request with the existing short SMTP timeouts; a failure never leaves a pending invitation nobody received.
- Finished records are deleted by a daily task in the job queue's schedule (`config/recurring.yml`), and also whenever an invitation is made or the list is opened, so an instance that runs no job queue still deletes them when an admin is there.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| Accept and withdraw at the same moment | The write lock orders them; the second writes nothing and says the state |
| Accept on the last second | The conditional write checks the expiry; past it, "expired" |
| The sign-in email is opened in another browser | That browser lands on the home page; the invitation is still pending and the link opens again |
| Admin mark removed while the admin's page is open | The next request is the stranger response |
| `games:assign` moves a host's only game | The previous host keeps host right |
| Invite-only turned on with games already running | Their hosts have host right; nothing about their games changes |
| An invitation accepted while invite-only is off | The account is marked invited, so turning it on keeps them |

## Open Questions

None.

## Out of Scope (Future Considerations)

- Blocking an account that has hosted (needs `docs/architecture.md` changed first).
- Paging or searching the admin lists.
- The shells' bundled copy of the path rules (`mobile/`; a shell prefers the served copy).
- Updating `docs/architecture.md`'s "arrives with #366" wording (a root change, its own pull request).

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-27 | Initial approved spec |
