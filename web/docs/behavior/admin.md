# Admins and invitations

Who decides who may host: admins, invitations, the right to create a game, and the admin area. Who may do what inside a game is in `access.md`; the stranger response and the limits on guessing are in `secrecy.md`. An operator's steps are in `web/README.md`, "Admins and invitations".

## Admins

- **An admin is an account with the admin mark,** a column that is false by default. Only two rake tasks write it, `admins:add EMAIL=<address>` and `admins:remove EMAIL=<address>`, so reaching the server is the proof. No request, sign-up or invitation grants it, and being the first account means nothing.
- **The tasks name an existing account,** found by its address in any capitalisation with surrounding spaces ignored. With no such account, or no address, they exit non-zero and make nothing: an admin must have signed in once, so a mistyped address never becomes an account that somebody else can claim by signing in.
- **Removing an admin withdraws the invitations they sent that nobody has used,** in the same transaction, so none can still let a person in; an invitation is written only after the sender's mark is read again under the same lock, so one being made at that moment is not left behind. Their invited mark and their games are untouched.

## Who may create a game

- **The setting.** `TRUCEBEARER_INVITE_ONLY` is on when it is `true`, `1`, `yes` or `on`, and off when unset, blank, `false`, `0`, `no` or `off` (any capitalisation, spaces trimmed). Any other value stops the app at start, so a typo never leaves an instance open. It is not a secret.
- **Host right** is a fact about an account that does not depend on the setting: it is an admin, or it was invited (it accepted an invitation and the right has not been removed), or it has hosted a game. An account has hosted if it hosts a game it made or was assigned, open, over or retired, or such a game was reassigned away from it: `games:assign` marks the previous host. A game taken over in a deletion counts for neither, because only admins let hosts in (`access.md`, "Deleting an account").
- **Off, every signed-in account may create a game. On, only an account with host right may.** The server checks the new-game page and the create request, after the rate limit and the sign-in check and before any validation, and answers 403 with "Creating games is by invitation" and "Your account can't create games on this server yet. Ask the person who runs it for an invitation. You can still join a game and play." No game, seat or cookie is made.
- **The home page offers only what will work.** A signed-in account without host right sees "Creating games on this server is by invitation." in place of "Create a game". A signed-out browser is offered "Sign in to host a game" as always, because its right is not known until it signs in.
- **The setting changes nothing else.** Joining, playing, claiming a seat or a playtest game, and hosting a game that exists work the same either way.
- **On with no admin,** a refusal looks the same and the log gets one warning naming the `admins:add` task, because nobody new could be invited.

## Invitations

- **An invitation is emailed by the app or copied as a link by the admin;** the app sends no text messages. It lives 14 days and works once, for whoever accepts it first.
- **Only the token's digest is stored.** A token is 24 random bytes and the row holds its SHA-256 digest, as a session's does. A plain random token looked up by digest lets the app tell a used, expired or withdrawn link apart, which a signed message that stops verifying at expiry could not.
- **A record** holds the address (none for a copied link), the sender (none once the sender's account is deleted, `access.md`, "Deleting an account"), the expiry, when and by which account it was used, and when it was withdrawn. The database refuses a row that is both used and withdrawn, or has a used time without an account. Its state is the first that applies: used, withdrawn, expired, pending.
- **An emailed invitation is committed before it is sent,** so no database transaction is held across the mail server. If delivery fails the invitation is withdrawn (it may have reached the server, so its link must not stay live), the page says so, and one log line names the failure's class and neither the address nor the link. The link is built from `TRUCEBEARER_HOST`, never from the request's `Host` header. The mail names no sender, so no admin's address is sent out.
- **With no mail server** the invite page has no address field and says the server sends no email, and nothing about an invitation is written to the log: the admin copies a link.
- **A copied link is shown once,** as text and a QR code, on a `no-store` page. The token travels to it in the flash, so it is in no column, and a reload shows no link.
- **Sending is limited** to 20 posts an hour for one admin account, the email form and "Make a link" together, so a stolen session cannot send without end; and to 3 emailed invitations in 24 hours for one address, by any admins, a failed send included, so nobody is written to again and again. Both count posts, not records, so deleting a record gives nothing back.
- **A finished invitation's record, the address included, is deleted 30 days after it finished,** or at once by an admin. The daily job does it (`config/recurring.yml`), and so does making an invitation or opening the list, so an instance that runs no job queue still sheds them. The right an invitation gave lives on the account, so deleting the record takes it from nobody.

## Accepting an invitation

The link opens `/invitation?token=<token>`, which needs no account to open and only an account to accept.

- **Opening it writes nothing,** because mail scanners open links before people do. A signed-in account without host right sees its own address and one button, "Accept invitation".
- **Accepting is one conditional write** (still unused, not withdrawn, not expired) in the transaction that marks the account, with the account's right read inside it. So two people posting one link get one winner, and one account accepting two invitations at once spends one.
- **A signed-out browser is asked to sign in,** which makes an account if there is none, and is brought back to the invitation by the sign-in return, for up to 30 minutes on that browser. The return is built by the server from a token of the exact shape; the request names no address to go to. Signing in from an email opened in another browser lands on the home page, and the link can be opened again.
- **An account that already has host right is told so** and the invitation stays pending, so it is not spent on nobody.
- **A link that cannot be used** (used, expired, withdrawn, unknown or malformed) answers 422 with a sentence saying which and "Ask the person who sent it for a new one." The account that used it is sent to the home page instead.
- **Every response the page gives,** the 429 included, sends `Referrer-Policy: no-referrer` and `Cache-Control: no-store`; Rails' own refusals of an unsupported browser or a forged post come before it, and are static pages. Every page of it carries the Turbo no-cache tag, requests are limited to 20 a minute for one client, and the token is filtered from the log.

## The admin area

The account page links an admin to `/admin`, which links to the lists of invitations, hosts and games.

- **Everyone else gets the stranger response** on every `/admin` route, before anything the app decides for itself, the rate limit and the record lookup included, and an admin gets it for a record that does not exist (`secrecy.md`, "The stranger response"). So the area cannot be told from a page that does not exist. Only Rails' forgery check runs earlier, for everyone alike. A path under `/admin` that is no route gets Rails' own 404, for everyone alike.
- **Invitations** are listed newest first: the address or "Link", the state with its date, who sent it (or "Sent by a deleted account") and who used it, and "Withdraw" for a pending one or "Delete" for the rest, each confirmed first. Any admin may withdraw or delete any invitation.
- **Hosts** lists every account with host right by address: how it got the right ("Admin", "Invited" with the date, or "Has hosted", the first that applies) and each of its games by name or start date, phase and state. "Remove host right" is offered for an invited account that is not an admin and has never hosted, and nowhere else: an account that has hosted keeps the right. The write is conditional, so a game made at the same moment keeps it.
- **Games** lists every game newest first: name or start date, the host's address, "No host yet" for a playtest game nobody has claimed or "No host" for one a deleted account left, the date created, the current phase and "Open", "Over" or "Retired" (`phase-lifecycle.md`, "Retiring a game"). Nothing on it changes a game or links to one.
- **What the area may show** is account addresses, how an account got host right, and for each game its name or start date, host, creation date, phase title and state, each of which the game's host sees. It never shows display names (the account page promises only its owner sees one), seats or claims, sessions, passkeys, sign-in times, join codes, public ids, orders or counts, board flags, notes or history. An admin has no right to another account's game: its host and seat pages answer an admin as they answer any stranger.
- **Every page is `no-store`** with the Turbo no-cache tag. The number of queries a list makes does not grow with what it lists.

## Pages and URLs

| Path | Method | What it is |
|---|---|---|
| `/admin` | GET | The links to the three lists |
| `/admin/invitations` | GET | The invitations |
| `/admin/invitations/new` | GET | Invite a host: by email, or make a link |
| `/admin/invitations/email` | POST | Send an emailed invitation |
| `/admin/invitations/link` | GET, POST | Make a link, and show it once |
| `/admin/invitations/<id>/withdraw` | GET, POST | Confirm withdrawing, and withdraw |
| `/admin/invitations/<id>/delete` | GET | Confirm deleting a finished record |
| `/admin/invitations/<id>` | DELETE | Delete it |
| `/admin/hosts` | GET | The accounts with host right |
| `/admin/hosts/<id>/remove` | GET | Confirm removing host right |
| `/admin/hosts/<id>` | DELETE | Remove it |
| `/admin/games` | GET | Every game |
| `/invitation` | GET, POST | The page an invitation link opens, and accepting |
