# Feature 042: Sign in with passkeys and an emailed link

**Status:** Approved
**Version:** 1.2.0
**Created:** 2026-11-30
**Last Updated:** 2026-12-01
**Issue:** #42 (decision: #32, closing comment of 30 November 2026)
**Branch:** `web/42-sign-in`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.2.0 | 2026-12-01 | Amended by spec 044 (claiming a guest seat, #44).<br>• **D1:** the account's name is shown nowhere beyond the account page; a claimed seat shows no name, and the claim offer names the viewer's own email (spec 044 D11).<br>• **D7 and D14:** one game access check reads the account session, `seat_of`, as a second way into a seat the account claimed; no stranger response, host check or stream does, and a signed-in and a signed-out browser differ by the header link and the claim callout.<br>• **AC-8.5:** holds for a browser that is not signed in |
| 1.1.0 | 2026-12-01 | Amended by spec 043 (host accounts, #43).<br>• **D14 and AC-8.5:** "no access check reads the account session" is no longer true: the host check reads it (spec 043 D1), and the passphrase is no longer unchanged: it is optional (spec 043 D2).<br>• **D2, AC-1.2, AC-1.10 and AC-4.8, and the "no return address" line:** they gain the one return path of D12, a claim path or a game's page that a signed-out host was sent from, kept in an encrypted cookie for 30 minutes, and a pending return outranks the passkey prompt.<br>• **Non-Goals:** "requiring a host to sign in" is built. |
| 1.0.3 | 2026-11-30 | Patch after the implementation review: FR-3 names `OtherSessionsController` for "Sign out of other devices" (`SessionsController` only signs out), and a passkey sign-in's ceremony also clears the pending-link and challenge cookies of a browser that signs in or out. No behaviour of the spec changes |
| 1.0.2 | 2026-11-30 | Patch while planning (Opus plan review): AC-7.6 is proved by config text and unit specs, because nothing in the suite boots production; AC-7.9's warning is for a mail setting given while mail is off (`TRUCEBEARER_HOST` is set on every deploy, so it alone is no sign); AC-1.7's newline is inside the address (only spaces are trimmed); AC-4.13's "no log line" is one the app writes itself (Rails' own request log lists the posted `name`, as for a game's name, spec 121). No behaviour changes |
| 1.0.1 | 2026-11-30 | Patch while planning: the plan chose the table for the challenge store (FR-1, FR-2), because the test environment has no Solid Cache database to prove an atomic delete on; and AC-9.5 and Story 11 say the stylesheet limit of spec 020 FR-1 moves from 32 KB to 34 KB (34,816 bytes), as spec 022 raised it before, because 315 bytes are left. No behaviour changes |
| 1.0.0 | 2026-11-30 | Approved at Gate A by the coordinator under the maintainer's delegation. The maintainer chose option A for the caps (D6): keep 20 link requests per 24 hours per address and 10 wrong code tries per 24 hours per address, and accepted the two recorded lockout risks. The confirmation page for a link, account creation at first redemption and the pending cookie binding the typed code are accepted. No text change besides this row, the status and D6's mark |
| 0.4.0 | 2026-11-30 | Changed after the second Fable review (3 blocking, 11 non-blocking; all taken except that finding 3 is put to the maintainer at Gate A).<br>• **R1:** a fourth request no longer voids the oldest row; nothing voids a row but its own wrong tries (D4, AC-1.4, AC-1.5, AC-7.5).<br>• **R2:** the pending cookie lists up to 5 rows this browser asked for and a code is checked against every live one, so "Send again" does not strand the first email's code; wrong tries are counted per address, not per row (D4, D5, AC-2.2, AC-2.4).<br>• **R3 (for the maintainer):** the 20 per 24 hours mail cap and the 10 wrong tries per 24 hours are this spec's own, and each is a lockout of the address that the spec now records (D6, Security).<br>• Non-blocking: counting and the write transaction are specified, with a race AC; Solid Cache named in the atomic-delete spec; separate buckets and the 429-before-401 order; the `/account` row; D9's residual risk; six variable rows; `deploy.yml` lists the variables (AC-7.11); expired or voided pending rows; error rows; D4's rake exception |
| 0.3.0 | 2026-11-30 | Changed after the first Fable review (verdict: changes required, 6 blocking, 21 non-blocking; all taken).<br>• **B1:** the request for a link has its own path, `POST /sign-in/email`; "Send again" is `POST /sign-in/again` (URLs, D6).<br>• **B2, B3:** the code is 8 digits, stored as an HMAC, with a per-address cap on wrong tries across rows and a daily mail cap; a newer request no longer voids the earlier ones (up to 3 stay live); the residual lockout is recorded as accepted (D4, D6, Security).<br>• **B4:** the challenge is kept on the server and consumed by one atomic delete, so a replay of the same cookie fails (D3, FR-2, AC-3.2).<br>• **B5:** removing a passkey ends every other session of the account, and a "Sign out of other devices" button is added (D7, D9, AC-4.14).<br>• **B6:** the rake task prints a link only (D11, AC-7.5).<br>• Non-blocking: token and code storage described correctly; `deliver_now` with timeouts and a TLS rule; mailer logs silenced; AC-6.2 rewritten; browser-side failure cases; the missing cases (signed-in redemption, `GET /sign-in` signed in, stale pending cookie, and the rest); planted-link note; ASCII-only addresses; amendments to specs 020, 022 and 121 and the catalog (Story 11); the last-used time in the passkey list |
| 0.2.0 | 2026-11-30 | The maintainer answered the five product questions: Q1 is an optional display name, editable on the account page (D1, FR-1, AC-4.9 to AC-4.13, `PATCH /account`); Q2 to Q5 are the recommendations, so their pending marks go. No other change |
| 0.1.0 | 2026-11-30 | First draft, for review and Gate A |

## Problem Statement

Today nobody has an account. A host is whoever holds a secret link, a player is whoever holds a seat cookie, and a phone that loses its cookies loses its games (spec 021, spec 028). 1.0 needs people who can prove who they are across phones: #43 will make hosts sign in, and #44 will let a guest claim their seat with an account. Both need a way to sign in first. The maintainer settled how in #32: passkeys, with an emailed link and a short typed code as the fallback, no passwords, and a way for a self-hoster with no mail server to sign in anyway.

This spec builds only the accounts and the signing in. It does not require anyone to sign in, and it changes nothing for a person who never does.

## Goals

- An account is an email address, an optional display name and its passkeys. No password is ever asked for or stored (D1).
- One page, `/sign-in`, signs a person in by passkey or by an emailed link or typed code, and the same email route makes a new account the first time (D2, D4).
- A signed-in person can add another passkey, remove one, set or change their name, and sign out (D1, D3, D9).
- A self-hoster with no mail server can still sign in: the link and code go to the log, and a rake task prints a link (D11).
- Mail and passkey settings come from environment variables and are documented in `web/README.md` (D11, D12).
- Guest play, the host link and every existing page work exactly as before for a browser that never signs in (D14).
- The passkey code lives in one model and one concern, and the browser code in one Stimulus controller (D13).

## Non-Goals

- Requiring a host to sign in, or retiring the host link (#43). Claiming a guest seat with an account (#44). Any admin role (decided in #32: none in 1.0).
- Changing or verifying a changed email address, deleting an account, a list of signed-in devices (D7 gives one button that ends the other sessions), and renaming a passkey (see Out of Scope).
- Recovery codes (D9), passwords of any kind, and sign-in with another provider.
- Conditional UI ("autofill" of a passkey in a text field). The passkey button is explicit.
- Passkeys in a native web view. 1.0 is web only (#32 point 4); the typed code keeps a future shell able to sign in.
- Any change to `adjudicator/`, `.github/` or root files. `docs/architecture.md` is updated by a follow-up root pull request, and this spec lists what it must say (see "Follow-up for the root documents").

## Users and Context

**Primary users:** a host or player on a phone, at the table or on the way to it, who wants to be known across phones. Many will use an iPhone with iCloud Keychain or an Android phone with Google Password Manager, so a passkey is one tap.
**Secondary users:** a self-hoster who deploys the same image with a few environment variables and may have no mail server at all.
**Usage context:** a 360-pixel phone screen, the email app on the same phone or on another device, an occasional laptop.
**Mental model:** "Sign in with my phone's passkey. If that doesn't work, email me a link."

## Decisions

**D1. An account holds an email address and an optional display name (decided by the maintainer).** `accounts` has `email` (stored lowercase with surrounding spaces removed, unique; one account per address), `name` (nullable) and a random `webauthn_id` (the passkey user handle, 32 random bytes; never the email and never an id derived from it). No password column, no `bcrypt`. The name is never required: signing up and signing in never ask for it, and an account with no name works everywhere. It is set and changed only on the account page, by the account's owner (`PATCH /account`). It is cleaned and limited exactly as a game's name is (spec 121 D2: invisible and bidirectional characters removed, runs of whitespace made one space, a name with no visible character is none, 40 characters at most, refused over 40 with "Keep the name to 40 characters or fewer."), through the same code, so the two never drift. It is shown in 1.0 only to its owner: on the account page (in the field, and in a "Signed in as" line with the email) and nowhere else in this Issue: not in the header, not on any game page, and to no other person. It is shown to its owner only, and a claimed seat (spec 044 D11) shows no name: on a seat page the signed-in viewer's own email is named in the claim offer, and nothing about an account is shown to anyone else. A blank field clears it. The passkey user handle and a passkey's label never use it.

**D2. One page signs in and signs up; an account is made when an emailed link or code is first used (decided by the maintainer).** The person types an email address and asks for a link. Whether or not the address has an account, the answer is the same page and the same email (D10). Redeeming the link or code signs the person in, and if no account has that address yet, creates it in the same step, so an account always has a proven address (no squatting, no unverified accounts). Only an account made in this very step is sent on to "Add a passkey" (skippable); every other sign-in lands on the home page, and nobody is nagged about passkeys afterwards. A passkey cannot be the first thing an account has, because a passkey needs an account to belong to. The alternatives (passkey first, or email and passkey in one step) were rejected: they need the address proven later, and they fail on a browser or phone without passkeys.

**D3. Passkey rules.** Registration requires a discoverable credential (`residentKey` set to `required`, so sign-in needs no email typed first), requires user verification (the verified flag must be set on every attestation and assertion, and one without it is refused) and asks for no attestation. The passkey is stored as its credential id (unique), its public key, a sign count, a label ("Added 30 Nov 2026", in the table's zone, `TRUCEBEARER_TIME_ZONE`; the account page also shows when it was last used, so two passkeys added on one day can be told apart) and when it was created and last used. An account holds at most 10 passkeys, and registering a credential the account already holds is refused. The sign count is checked only when it can mean something: a stored count above zero and a presented count that is not higher is a refused sign-in, and a count of zero is accepted (synced passkeys always report zero). The challenge of each ceremony is random and kept on the server, tied to its purpose (registering or signing in) and, for registering, to the account that asked, and tied to the browser that asked through a random nonce in an encrypted, httponly, short-lived cookie. It is valid for 5 minutes and consumed by one atomic delete, so presenting the same cookie and the same response twice succeeds at most once. An assertion that carries a user handle must carry the handle of the account that holds the credential. Both ceremonies verify the origin and the relying-party id (D12). A failed verification is a refusal with a generic message and writes nothing.

**D4. The emailed link and the typed code are one issued sign-in.** Asking creates a `sign_in_links` row: the normalised address, a token made with `generates_token_for` (15 minutes; it is a signed message that carries the row's id and its expiry, so the row is inserted first and the token's SHA-256 digest is stored in the same transaction), an 8-digit code (kept as text, so a leading zero stays; a row the rake task makes has none, D11), an expiry, a consumed time and a count of wrong code tries. Neither value is stored in the clear: the code is stored as an HMAC keyed from `secret_key_base`, because a bare hash of one of 10^8 codes could be reversed from a copy of the database. A request does not void any earlier row: the per-address limits of D6 bound how many rows can be live at once, so a stranger cannot cancel the link a person is waiting for, and a person who asks twice can use either email (link or code). A row is never deleted to void it; the only way a row stops working before its expiry is that it is consumed. Redeeming (consuming the row, creating the account when there is none, and creating the session) is one transaction whose first step is one atomic update that sets the consumed time only if the row is unconsumed and unexpired, so a link or a code works once, even when two requests race. A typed code is checked against every live row the browser's pending cookie lists (D5). A wrong code adds one to `failed_attempts` of the newest of those rows, in the same write transaction that checks the address's total, so parallel guesses cannot pass the cap. The address's total is the sum of `failed_attempts` over its rows created in the last 24 hours; at 10 its codes are refused for the rest of that window (a link still works). A guess therefore succeeds with a chance of at most 5 in 10^7 per address per day (10 tries, each against at most 5 live rows), however often the address is requested, and the client limit (D6) does not have to hold against a spread-out attacker. Rows older than 24 hours are deleted when a new link is issued, so no job is needed. The email says the link is good for 15 minutes and for one use, and says to ignore it if the person did not ask.

**D5. The link opens a confirmation page, and only a button consumes it.** Mail scanners and link previewers open links before the person does, so a link that signed in on `GET` would be spent before use. `GET /sign-in/link?token=…` shows "Sign in as <address>" with one button; `POST /sign-in/link` with the token redeems it. The token travels in the query (as the host link's does, spec 021), so Rails' log filter hides it; the `GET` itself changes nothing. The code is typed on the page that follows the request (D10) and is bound to the browser that asked for it (an encrypted, httponly, `lax`, secure-under-`force_ssl` "pending sign-in" cookie, valid for 15 minutes, holding the ids of the rows this browser asked for in the last 15 minutes (at most 5, the newest kept) and nothing else; it is encrypted so that a row id does not show how many requests the instance has had), whereas the link works from any browser, so a person can ask on a laptop and open the email on a phone. The confirmation page also answers a planted link (an attacker emails a victim the attacker's own valid link, hoping the victim taps it and signs in to the attacker's account): it names the address that will be signed in, and the button says so. Turbo does not cache it or any page of this feature (`turbo-cache-control: no-cache`), and a sign-in or sign-out resets the Rails session so its CSRF token is new.

**D6. Rate limits (decided by the maintainer).** The request for a link (`POST /sign-in/email`, and "Send again", `POST /sign-in/again`) has three limits, counted whether or not the address has an account: 10 per 3 minutes per client (`client_key`, as spec 021 FR-8), 5 per 15 minutes per address (keyed by a digest of the normalised address, never the address; these two are #32's) and 20 per 24 hours per address (counted from the rows; this spec's own), which bounds how many emails anyone can make us send to one inbox. Rows made by the rake task count toward none of them. Code tries are limited by D4 and by 10 per 3 minutes per client (its own bucket, apart from the link requests'); a code post with no valid pending cookie counts toward the client limit only. The four passkey JSON routes share one bucket of 20 per 3 minutes per client. The 429 comes before any 422 and before any 401. A limited request gets the app's existing "too many tries" page (status 429, `strangers/too_many`), and a JSON route gets status 429 with `{"error":"too_many"}`. The numbers are starting values; they are constants in one place. Two residual risks are recorded and accepted by the maintainer (decided at Gate A, option A): a stranger who keeps requesting a victim's address keeps the 15-minute bucket full and the victim's own request is refused while it lasts, and 20 requests (about 45 minutes of work) refuse every request for that address for the rest of 24 hours; and two requests with 5 wrong codes each (10 wrong tries) refuse the address's typed codes for 24 hours, though its links still work. The way out for a person with a passkey is the passkey, and for everyone it is the operator's rake task (D11). The 20 per 24 hours and the 10 wrong tries are this spec's numbers, not #32's; the maintainer kept both.

**D7. A session is a row, and lasts 30 days from last use (decided by the maintainer).** Signing in creates a `sessions` row (the account, a digest of a random token, created and last-seen times) and sets one cookie, `account_session`: signed, permanent, httponly, `lax`, secure under `force_ssl` or in production (as spec 021 FR-2's). A session is valid while its last-seen time is within 30 days; a request touches it at most once an hour. Signing out deletes the row and the cookie, resets the Rails session, and when the cookie is missing is a harmless redirect. "Sign out of other devices" (`DELETE /session/others`) deletes every other row of the account. Expired rows of the account are deleted at each sign-in. A new token is made at every sign-in, so a token that was somehow known before cannot be carried into a session. Passkey and link sign-ins make the same kind of session. Redeeming a link or code or a passkey while already signed in (as the same account or another) deletes the old row and makes a new one for the account just proved. The cookie is separate from every guest cookie and read by one game access check only, the seat's second way in (spec 044 D5, D14); never by a stranger response, a stream or any host check.

**D8. Where sign-in is reached (decided by the maintainer).** The layout's header gains one small 44-pixel link at its right end: "Sign in" when no account is signed in, "Account" when one is. Nothing else changes while hosts need no account: no game page asks anyone to sign in. `/sign-in` and `/account` are normal pages with meaningful URLs, usable from a native shell later.

**D9. A lost passkey is recovered by email (decided by the maintainer).** A person who lost the phone that held a passkey signs in with the emailed link or code, goes to the account page, removes the lost passkey (a confirmation page, like the app's other consequential actions) and adds a new one. No recovery codes are issued: the proven email address is already the recovery path, and codes would be a second secret to keep. Removing a passkey also ends every other session of the account, because a lost phone may still be signed in; the confirmation page says so. Removing the last passkey is allowed, because email still works. Two residual risks are accepted: a stolen session can add a passkey without a fresh sign-in, and its owner then has to both remove that passkey and end the other sessions (the button of D7); and a stolen session can remove passkeys, which ends the owner's other sessions. Email sign-in recovers from both. For a self-hoster with no mail, the rake task (D11) is the recovery path.

**D10. Asking for a link never says whether the address has an account.** The response, the status, the headers, the cookies set and the email sent are the same for an address that has an account and one that has none, and the same whether mail is on or off. The only difference an outside observer may see is the 422 for an address that is not an email shape. A signed-in person who asks for a link for their own address is allowed and gets the same page.

**D11. Mail is on only when it is fully set; otherwise the link and code go to the log.** Environment variables:

| Variable | Secret | Meaning |
|---|---|---|
| `TRUCEBEARER_SMTP_ADDRESS` | No | The mail server's host name. Setting it (with the two below) turns mail on |
| `TRUCEBEARER_MAIL_FROM` | No | The From address, such as `Trucebearer <play@example.org>` |
| `TRUCEBEARER_SMTP_PORT` | No | Default 587 (STARTTLS); port 465 uses implicit TLS |
| `TRUCEBEARER_SMTP_USERNAME` | No | Omit for a server that needs none |
| `TRUCEBEARER_SMTP_PASSWORD` | Yes | Omit for a server that needs none |

Mail is on only when `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM` and `TRUCEBEARER_HOST` are all set and non-blank. `TRUCEBEARER_HOST` is required because the link in the email is built from it (`https://` and the host), never from the request's `Host` header, which a stranger controls; without that rule a forged header could point a victim's link at another site. In every other case the app sends nothing, and writes one log line at `info` level naming the address, the link and the code (the line is deliberate: the log is the operator's, and whoever reads it can sign in as anyone who asks; `web/README.md` says so). In log mode the link is built from the request's own host. The rake task `sign_in:link EMAIL=<address>` issues a link as a request would (without the rate limits), prints the link alone (its row has no code, because a code is bound to the browser that asked, D5), and creates nothing else; it is run on a Kamal deploy with `bin/kamal app exec 'bin/rails sign_in:link EMAIL=<address>'`, and prints a path only, with a note to set `TRUCEBEARER_HOST`, when that variable is unset. Delivery is made in the request (`deliver_now`, rescued), never through the job queue, because the token and code exist only at that moment and queue arguments are logged; the SMTP open and read timeouts are 5 seconds so a dead mail server cannot hold a server thread, and every address takes the same path (D10). STARTTLS is required on every port but 465, which uses implicit TLS, and certificates are verified; a plain relay on port 25 is not supported. A mail server that fails is one `error` log line (no link and no code) and the page still shows the same answer; the row stays and simply expires. When only some of the three mail variables are set, the app logs a warning at boot that mail is off and why, so nobody believes mail is on. The mailer's own log lines (which print a whole message at `debug`) are turned off in production, and `web/README.md` says the log holds secrets.

**D12. The passkey origin and relying-party id come from the environment.** `TRUCEBEARER_PASSKEY_ORIGIN` (not a secret, optional) is the one origin passkeys are created and checked for, such as `https://play.example.org`. When it is unset it is `https://` and `TRUCEBEARER_HOST`; when that is unset too, the request's own origin (so a self-hoster who sets nothing, and development on `localhost`, still work). The relying-party id is the origin's host name. A value that is not an origin (no scheme, a path, a trailing slash, a query) stops the app at boot with a clear message. When the request's own origin is used, the check rests on the browser alone, so `web/README.md` says to set the variable. Changing either later makes every existing passkey unusable (the browser scopes a passkey to its id), so `web/README.md` says to choose once; the emailed link still signs everyone in.

**D13. The boundaries.** `webauthn` (cedarcode/webauthn-ruby, `~> 3.5`) is the only new gem the app names. Its own dependencies come with it, and the pull request lists every `Gemfile.lock` addition and confirms the gem loads on Ruby 4.0.10. It is the right choice because passkey verification (CBOR, COSE keys and signature checks) is security code that must not be hand-written, the alternative (Rails' own passkeys, rails/rails#57100) is not released, and the maintainer chose it in #32. Only two files name `WebAuthn`: the model `Passkey` and the controller concern `PasskeyCeremonies`; a boundary spec fails if any other file in `app/`, `lib/` or `config/` does (as `rules_engine_boundary_spec` does for the adjudicator). The browser side is one Stimulus controller, `passkey_controller.js`, using the browser's own JSON helpers (`PublicKeyCredential.parseCreationOptionsFromJSON`, `parseRequestOptionsFromJSON` and the credential's `toJSON()`) through import maps, with no JavaScript library and no new pin (the helpers are the browser's own; only the controller file is new). The controller tests for the helper functions themselves, not only for `PublicKeyCredential` (a browser the app admits can have the second and not the first). When a browser lacks them, the passkey buttons stay hidden, the account page's "Add a passkey" page says in a sentence that this browser cannot make one, and the email route remains. A ceremony that fails or is cancelled shows a short message and leaves the email route open. The rest is ordinary Rails: `Account`, `SignInLink` and `Session` models, an `Authentication` concern, `Current`, controllers and views.

**D14. Guest play is untouched.** The new cookie and routes are separate from `host_<id>`, `seat_<id>` and `step_in_<id>`. No `stranger!` response, host check or stream reads the account session, and no game route requires it; the one game access check that reads it is `seat_of`, which answers the seat an account claimed when the cookie gives none (spec 044 D5), so the resumable-games list can show a game a cookie names by the account's seat (spec 044 D12). No game route requires an account to play. A signed-in browser and a signed-out browser get the same game pages byte for byte, apart from the header link of D8 and the claim callout of spec 044 D3. The layout reads it only to choose the header link (D8), and the session's touch and cookie clean-up run in a `before_action`, never from a view. The instance passphrase is unchanged (#43 changes what it gates).

**D15. The Rails 8 authentication generator is not used.** It writes a password-based `User` (`has_secure_password`, a `password_digest` column, `bcrypt`, a password reset flow), and every piece of that would be removed. The app borrows its shape instead: a `Session` row, a `Current` object and an `Authentication` concern, hand-written.

**D16. Every auth page is `no-store`, and no secret reaches a log.** Every page and JSON response of this feature sends `Cache-Control: no-store`. The log filter already holds `email` and matches `token` and `passw`; it gains `sign_in_code` and `credential` (the browser posts the credential as the one `credential` key). The only line that holds a link or code is the deliberate one in D11.

## URLs

| Path | Method | What |
|---|---|---|
| `/sign-in` | GET | The page: a passkey button (hidden until the browser can), and the email form |
| `/sign-in/email` | POST | Asks for a link. Redirects to the check page |
| `/sign-in/check` | GET | The "Check your email" page (`.notice-page`) with the code form and "Send again". Without a valid pending cookie it redirects to `/sign-in` |
| `/sign-in/again` | POST | "Send again": issues a new link for the address of this browser's pending row |
| `/sign-in/code` | POST | Redeems a typed code |
| `/sign-in/link` | GET | `?token=`. The confirmation page (D5) |
| `/sign-in/link` | POST | Redeems the link (the form of the confirmation page; token in a hidden field) |
| `/sign-in/passkey/options` | POST | JSON: the request options and a challenge |
| `/sign-in/passkey` | POST | JSON: verifies an assertion, signs in |
| `/account` | GET | The email, the name field, the passkeys, "Add a passkey", "Sign out", "Sign out of other devices". Signed-in only |
| `/account` | PATCH | Sets, changes or clears the display name |
| `/account/passkeys/new` | GET | The "Add a passkey" page (also where a new account is sent) |
| `/account/passkeys/options` | POST | JSON: the creation options and a challenge |
| `/account/passkeys` | POST | JSON: verifies an attestation, stores the passkey |
| `/account/passkeys/:id/remove` | GET | The confirmation page |
| `/account/passkeys/:id` | DELETE | Removes the passkey |
| `/session` | DELETE | Signs out (a harmless redirect when nobody is signed in) |
| `/session/others` | DELETE | Ends every other session of the account |

Where a path appears twice (`/sign-in/link`, `/account`), the controller is one and the actions are `show` and `create`, or `show` and `update`. A page route that needs an account and gets none redirects to `/sign-in` (303 for a non-GET) and carries no return address; a JSON route answers 401 with `{"error":"signed_out"}`, because a `fetch` would follow a redirect into HTML. `GET /sign-in` while signed in redirects to `/account`. Every route is classified in `spec/support/secrecy_routes.rb` as showing no order data (`shows: :none`).

## User Stories

### Story 1: Sign in by emailed link, which also makes the account (the first test)

**As a** player or host with no passkey
**I want** to type my email and open a link
**So that** I am signed in, with an account the first time

**Acceptance criteria:**

- [ ] **AC-1.1** *(the first test, a request spec)* Given mail is on and no account has `Ann@Example.org ` When it is posted to `/sign-in/email` Then one email is sent to `ann@example.org`, the response redirects to `/sign-in/check`, and no account exists yet; When the email's link is requested Then a confirmation page names `ann@example.org` and signs nobody in; When its form is posted to `/sign-in/link` Then one account exists, the response redirects to `/account/passkeys/new`, an `account_session` cookie is set and `GET /account` returns 200
- [ ] **AC-1.2** Given an existing account (with or without a passkey) When it asks for a link and posts the link's form Then no second account is made, the response redirects to `/`, and it is not sent to `/account/passkeys/new`; and the same for a code and for a passkey sign-in
- [ ] **AC-1.3** Given the same link posted twice, or two posts at once Then exactly one succeeds and the other shows "That link didn't work" with a way to ask again (D4: atomic, single use)
- [ ] **AC-1.4** Given a link older than 15 minutes (time travelled), a tampered token, a validly signed token whose digest matches no row (a pruned row), and an empty token Then each shows the same "That link didn't work" page with status 422 and signs nobody in
- [ ] **AC-1.5** Given a link requested twice for one address Then both emails' links work, once each, and both emails' codes work from the browser that asked (D5); a request never voids an earlier row, including one made by the rake task
- [ ] **AC-1.6** Given a `GET` of the link, however many times (a scanner) Then the row is still unconsumed and the link still works once
- [ ] **AC-1.7** Given a value that is not an email shape (no `@`, spaces inside, a control character, or a newline inside the address (only spaces are trimmed), over 254 characters, any non-ASCII character in the local part or the domain, an array or hash sent as `email`) Then the response is the form again with status 422 and one message, no row, no email; the shape is matched from `\A` to `\z`
- [ ] **AC-1.8** Given the database Then `sign_in_links` holds a digest of the token and an HMAC of the code and neither value in the clear, and `db/schema.rb` holds no column or table with `password` in its name
- [ ] **AC-1.9** Given the email Then it has a plain-text and an HTML part, holds the link on the configured host over `https`, the code (8 digits), "15 minutes" and "one use", and is built from views the existing spec 020 words scan already covers (no new spec file holds the forbidden words)
- [ ] **AC-1.10** Given a signed-in browser When it redeems a link, a code or a passkey for the same account or another Then the old session row is gone, a new one exists for the account just proved, and the response is the same redirect as for a signed-out browser
- [ ] **AC-1.11** Given `GET /sign-in` signed in Then it redirects to `/account`; given `GET /sign-in/check` with no pending cookie, a tampered one, one whose rows are all gone or consumed, or one whose rows are all expired Then it redirects to `/sign-in`; and "Send again" takes its address from the newest row the cookie lists (live or not), never from a field, and counts toward the limits of D6
- [ ] **AC-1.12** Given the pending cookie Then it is encrypted (its value holds no row id in the clear), httponly, `lax`, secure under `force_ssl`, and expires in 15 minutes

### Story 2: The typed code

**Acceptance criteria:**

- [ ] **AC-2.1** Given a request made in this browser and its code typed on `/sign-in/check` Then it signs in as AC-1.1 does, and the redirect is the same
- [ ] **AC-2.2** Given a wrong code Then the page shows "That code didn't work" with status 422 and one is added to the newest listed row's tries; given the address's tenth wrong try in 24 hours Then even the right code is refused afterwards, the link still works, and the page offers to ask again; and with parallel wrong codes (a race spec) the address's total never passes 10
- [ ] **AC-2.3** Given the right code typed in a browser that did not ask (no pending cookie, or one for another row, or a tampered one) Then it fails like a wrong code and signs nobody in
- [ ] **AC-2.3a** Given an address that has had 10 wrong tries in 24 hours across its rows (an attacker asking again and again from their own browser) Then the right code of a fresh row is refused until the window passes, the link in the same email still works, and the page says only that the code didn't work; and given "Send again" in this browser Then the first email's code and the second's both work (AC-1.5), and a code of an address in another browser's pending cookie does not
- [ ] **AC-2.3b** Given a code post with no valid pending cookie Then it is a wrong code that counts toward the client limit and no row's tries
- [ ] **AC-2.4** Given the right code after 15 minutes or after its row was consumed (by the link or by the code) Then it fails
- [ ] **AC-2.5** Given an address with no account and an address with one Then `/sign-in/check` is identical for both (D10), and a code for the first creates the account
- [ ] **AC-2.6** Given a code with spaces or a hyphen in it ("1234 5678") Then it is accepted as 12345678; given letters or the wrong length Then it is a wrong code
- [ ] **AC-2.7** Given 11 code posts from one client in 3 minutes Then the eleventh is the 429 response

### Story 3: Sign in with a passkey

**Acceptance criteria:**

- [ ] **AC-3.1** *(request spec, using the gem's own fake authenticator, so real verification runs)* Given an account with a passkey When options are requested and the fake client's assertion is posted Then a session is made, the response is JSON with the path to go to, and the passkey's last-used time and sign count are updated
- [ ] **AC-3.2** Given an assertion for a credential id no account holds, a bad signature, another origin, another relying-party id, one without the user-verified flag, one whose user handle names another account, a challenge from the registering ceremony, an expired challenge (6 minutes), a challenge from another browser and a missing challenge Then each is the same generic JSON refusal, status 422, and no session is made; and given a valid assertion posted twice with the same cookie (the original cookie replayed, not a cleared jar) Then the second is refused
- [ ] **AC-3.3** Given a stored count of 5 and a presented count of 5 or 4 Then it is refused; given a stored 5 and a presented 6, or a stored 0 and a presented 0, Then it signs in
- [ ] **AC-3.4** Given the sign-in options Then they name no email and no credential id (discoverable sign-in), require user verification, and use the relying-party id of D12
- [ ] **AC-3.5** Given `TRUCEBEARER_PASSKEY_ORIGIN` set, unset with `TRUCEBEARER_HOST` set, and both unset Then the origin checked is the setting, `https://<host>`, and the request's own origin
- [ ] **AC-3.6** Given 21 requests from one client in 3 minutes spread over the four passkey JSON routes Then the twenty-first is status 429 with the JSON body of D6, even when it is also signed out; and a signed-out request to a JSON route that needs an account, inside the limit, is status 401 with `{"error":"signed_out"}`
- [ ] **AC-3.7** *(system spec)* Given headless Chrome with a virtual authenticator, served on `localhost` (an IP address cannot be a relying-party id) When a person with an account and a passkey taps "Sign in with a passkey" on `/sign-in` Then they land signed in, with no email typed and no sign-in link shown after
- [ ] **AC-3.8** *(system spec)* Given a browser where `PublicKeyCredential` exists but the JSON helper functions do not, and one where the object is missing Then the passkey button is hidden on `/sign-in`, the email form works, no script error is thrown, and `/account/passkeys/new` says in a sentence that this browser cannot make a passkey
- [ ] **AC-3.9** *(system spec)* Given a ceremony that the person cancels (`NotAllowedError`) or the server refuses (422 or 429) Then a short message shows, the email form stays usable, and no navigation happens; and after a successful passkey sign-in Turbo's page cache is cleared so no cached page still shows "Sign in"

### Story 4: Add, list and remove passkeys; the name; sign out

**Acceptance criteria:**

- [ ] **AC-4.1** *(request spec, fake authenticator)* Given a signed-in account When creation options are requested and a valid attestation is posted Then one passkey is stored for that account with the label "Added <date>", and the account page lists it with when it was added and "Not used yet" (then the last-used time after a sign-in)
- [ ] **AC-4.2** Given creation options Then they hold the account's `webauthn_id` as the user handle, require a discoverable credential (`residentKey` `required`) and user verification, ask for no attestation, and exclude the account's existing credentials
- [ ] **AC-4.3** Given the same authenticator registered twice, an attestation signed for another origin, one without the user-verified flag, a bad one, a replayed challenge (the original cookie replayed), a challenge of the signing-in ceremony, a challenge made for another account, and an account that already holds 10 passkeys Then each is refused, nothing is stored; and a signed-out browser gets the redirect on a page and the 401 JSON on a JSON route
- [ ] **AC-4.4** Given a passkey that belongs to another account When its removal page or `DELETE` is requested Then the response is a 404 and nothing is removed, and the same for an id that does not exist
- [ ] **AC-4.5** Given the removal confirmation page and its confirmation Then the passkey is gone, every other session of the account is gone and the current one stays, the confirmation page said so, and removing the last passkey is allowed and leaves the account able to sign in by email
- [ ] **AC-4.6** Given `DELETE /session` Then the row and the cookie are gone, the response redirects to `/` and `GET /account` redirects to `/sign-in`; and the session's token no longer works if replayed
- [ ] **AC-4.7** *(system spec)* Given a signed-in browser with a virtual authenticator When "Add a passkey" is tapped on `/account/passkeys/new` Then the page then lists the passkey, and signing out and back in with it works
- [ ] **AC-4.8** Given a new account's first sign-in Then it is sent to `/account/passkeys/new`, which has a "Not now" link to `/`; and the page is the same one the account page's "Add a passkey" opens
- [ ] **AC-4.9** Given a signed-in account with no name When `PATCH /account` is sent `name` "Ann" Then the account's name is "Ann", the response redirects to `/account`, and the page shows "Ann" in the field and in a "Signed in as" line with the email
- [ ] **AC-4.10** Given no name, an empty one, whitespace only, or a name of invisible characters only Then the name is cleared (null) and the response is the same redirect; given a name of 41 characters after cleaning Then it is refused with status 422, "Keep the name to 40 characters or fewer.", the form again with the cleaned name cut to 40, and nothing is stored; and the cleaning is the one of spec 121 D2 (the inputs of that spec's AC-1.3 and AC-1.4 give the same results here, through one shared implementation)
- [ ] **AC-4.11** Given `name` sent as an array or a hash Then it is treated as no name; given a name holding markup (`<script>alert(1)</script>`) Then the account page shows the characters typed and holds no `script` in `main`, and the source of the account views holds none of `raw`, `html_safe`, `sanitize`, `simple_format` or `safe_join`
- [ ] **AC-4.12** Given a signed-out browser When `PATCH /account` is sent Then it redirects to `/sign-in` and stores nothing; and no request can set another account's name (the account is always the session's)
- [ ] **AC-4.13** Given an account with a name Then the name appears in no email, no `<title>`, no header link, no game page, no stream message and no log line the app writes itself, and signing up and signing in work with no name given
- [ ] **AC-4.14** Given an account signed in on two browsers When one uses "Sign out of other devices" (`DELETE /session/others`) Then the other's session is gone and its cookie no longer signs it in, and the first stays signed in; and with only one session nothing changes and it is no error
- [ ] **AC-4.15** *(system spec)* Given a headless browser whose passkey creation is cancelled on `/account/passkeys/new` Then a short message shows and the page stays usable

### Story 5: Sessions

**Acceptance criteria:**

- [ ] **AC-5.1** Given a session last used 29 days ago Then it still works and its last-seen time is moved forward; given one last used 31 days ago Then it does not work, the cookie is deleted, and the response is the signed-out one; and a later sign-in deletes the account's expired rows
- [ ] **AC-5.2** Given a request within an hour of the last touch Then the row is not written again
- [ ] **AC-5.3** Given a forged, unsigned, tampered, another-app's or unknown-token `account_session` cookie Then the browser is signed out, the request does not fail, and the cookie is deleted
- [ ] **AC-5.4** Given the cookie Then it is signed, permanent, httponly, `SameSite=Lax` and secure under `force_ssl`, and the stored row holds only a digest of the token
- [ ] **AC-5.5** Given two sign-ins Then they make two rows and two different tokens; signing out of one leaves the other

### Story 6: Rate limits, no enumeration and no oracle

**Acceptance criteria:**

- [ ] **AC-6.1** Given 11 link requests in 3 minutes from one client (varying the address) Then the eleventh is the 429 response; given 6 requests in 15 minutes for one address from varying clients Then the sixth is the 429 response; given 21 requests for one address spread over 24 hours (time travelled) Then the twenty-first is the 429 response; and a different address or client is unaffected
- [ ] **AC-6.2** Given two fresh browsers that post address A (which has an account) and address B (which has none) Then the status, the `Location`, the header names, the cookie names and the cookie attributes are equal; the `/sign-in/check` bodies are equal once the typed address is replaced by a placeholder; each causes exactly one delivery (or, in log mode, one log line), equal once the address, the link and the code are replaced; the same holds in mail mode and in log mode; and the request action never queries `accounts` (a query count)
- [ ] **AC-6.3** Given the per-address limit Then its cache key holds a digest, never the address (a scan of the cache entries)
- [ ] **AC-6.4** Given forgery protection Then each `POST`, `PATCH` and `DELETE` of this feature, the JSON ones included, is refused without a valid token and accepted with one (as `forgery_spec` does for the rest)
- [ ] **AC-6.5** Given every response of this feature Then it carries `Cache-Control: no-store`

### Story 7: Mail settings, the log and the rake task

**Acceptance criteria:**

- [ ] **AC-7.1** Given `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM` and `TRUCEBEARER_HOST` set Then mail is on and its delivery settings read the five variables (port default 587, 465 implicit TLS, username and password only when set)
- [ ] **AC-7.2** Given any one of the three unset or blank Then mail is off: no email is sent, one `info` log line holds the address, the link and the code, and the page is the same as in mail mode (AC-6.2)
- [ ] **AC-7.3** Given mail on with `TRUCEBEARER_HOST` `play.example.org` and a request with `Host: evil.example` Then the emailed link starts with `https://play.example.org/`
- [ ] **AC-7.4** Given the mail server raising an error or timing out Then the page is still the normal answer, one `error` log line says delivery failed (with no code and no link), the row stays and simply expires, and the request returns within the timeout
- [ ] **AC-7.5** Given `bin/rails sign_in:link EMAIL=ann@example.org` Then it prints a working link and no code, the link signs in once, running it again leaves the first link working too, no request of any kind voids it, it counts toward no rate limit, a missing or malformed `EMAIL` exits with an error and a message and writes nothing, and with `TRUCEBEARER_HOST` unset it prints a path and a note
- [ ] **AC-7.6** Given the production config and `SignInSettings` Then the live lines of `config/environments/production.rb` read the settings, select SMTP only when mail is on, silence the mailer's own logging and no longer name `example.com`, and the settings' unit specs show the SMTP hash for each variable combination (a config text spec, as `production_config_spec`)
- [ ] **AC-7.7** Given a request log of a sign-in `POST` and a link `GET` Then the `email`, `sign_in_code`, `credential` and `token` parameters are `[FILTERED]` (as `filter_parameters_spec`, which gains the two new names)
- [ ] **AC-7.8** Given `web/README.md` Then it documents each variable above, the log fallback with its warning, the rake task and its `bin/kamal app exec` form, and the passkey origin and its "choose once" warning; and it names the new gem's reason
- [ ] **AC-7.9** Given only one or two of the three mail variables set Then the app logs one warning at boot that mail is off and names the missing variables (`TRUCEBEARER_HOST` alone is set on every deploy and warns of nothing); given `TRUCEBEARER_PASSKEY_ORIGIN` malformed (no scheme, a path, a trailing slash) Then boot fails with a clear message
- [ ] **AC-7.10** Given mail on Then delivery is made in the request with 5-second timeouts, STARTTLS is required on every port but 465 (implicit TLS there) with verified certificates, no job holding the link or the code is enqueued, and production does not log a whole message
- [ ] **AC-7.11** Given `config/deploy.yml` Then it passes `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM`, `TRUCEBEARER_SMTP_PORT`, `TRUCEBEARER_SMTP_USERNAME` and `TRUCEBEARER_PASSKEY_ORIGIN` under `env.clear` (read from the deploy machine's environment, blank when unset, as the About settings are) and `TRUCEBEARER_SMTP_PASSWORD` as a secret; `bin/kamal config` still renders with none of them set; and `spec/config/deploy_config_spec.rb` checks each

### Story 8: Guest play and the secrecy and boundary specs are untouched

**Acceptance criteria:**

- [ ] **AC-8.1** Given the existing request, system and secrecy specs Then they pass unchanged (none counts header links; `layout_spec` counts `header` elements and finds the name link by class)
- [ ] **AC-8.2** Given a signed-in browser and a signed-out browser that hold the same game cookies Then every game route of `SecrecyRoutes::APP` returns the same status and the same body (apart from the header link) to both
- [ ] **AC-8.3** Given the secrecy route table Then every route of the URLs table is classified `shows: :none`, and the sweep's guards pass (a route not classified fails the suite)
- [ ] **AC-8.4** Given the `WebAuthn` constant Then only `app/models/passkey.rb` and `app/controllers/concerns/passkey_ceremonies.rb` name it in `app/`, `lib/` and `config/` (a boundary spec); and the only new gem in `Gemfile` is `webauthn`
- [ ] **AC-8.5** Given no account is signed in Then no `stranger!` response or stream message mentions accounts, no access check reads the account session, and the resumable-games list is built from the guest cookies alone, as before

### Story 9: The screens at 360 pixels, and the style guide

**Acceptance criteria:**

- [ ] **AC-9.1** *(system spec)* Given a browser at 360 pixels Then `/sign-in`, `/sign-in/check`, `/sign-in/link` (with a made token), `/account`, `/account/passkeys/new` and the removal page have no sideways scroll, every button and link is at least 44 pixels tall, every field is labelled and tied to its hint, and the focus ring is the `focus` token's
- [ ] **AC-9.2** Given the "Check your email" page Then it is drawn with `.notice-page` (a heading, a sentence naming the address typed, the code field, a "Send again" button and a link to change the address), and `/styleguide` shows `.notice-page` with its form built from `.field` and `.button`
- [ ] **AC-9.3** Given `web/docs/design-system.md` Then the "Check your email" row says built (#42), and the design-system spec checks it
- [ ] **AC-9.4** Given the code field Then it is `inputmode="numeric"`, `autocomplete="one-time-code"` and `autocapitalize="off"`, and the email field is `type="email"`, `autocomplete="email"` and `autocapitalize="off"` (no conditional-UI token, a non-goal)
- [ ] **AC-9.5** Given the stylesheets Then the new rules sit under their own comments and together weigh at most 1,000 bytes (a rule is added only if the existing classes cannot do the job), the total stays within the limit of `stylesheet_rules_spec`, which this feature raises from 32 KB to 34 KB (34,816 bytes) by amending spec 020 FR-1 (Story 11), and the words and contrast specs pass
- [ ] **AC-9.6** With `SCREENSHOTS=<dir>` the system spec writes screenshots of each page above at 360 pixels, and the pull request holds them under `docs/specs/042-sign-in/screens/`

### Story 10: The commands

**Acceptance criteria:**

- [ ] **AC-10.1** Given `web/` Then `bundle exec rspec`, `bundle exec rubocop`, `bundle exec brakeman` and `bundle exec bundler-audit check --update` all pass; the Brakeman report has no new warning
- [ ] **AC-10.2** Given the pull request Then it says why `webauthn` is the only new dependency (D13), lists the environment variables the root pull request must add to `docs/architecture.md`, and records the implementation review

### Story 11: The amendments

This feature makes statements elsewhere untrue or incomplete, so it amends them (as spec 121 D8 did), each with a changelog row in the amended spec, found by the text "spec 042":

- **Spec 020 (the next free minor):** the header holds one more link (D8), and the total stylesheet limit of FR-1 goes from 32 KB to 34 KB (AC-9.5).
- **Spec 022 FR-9 (the next free minor):** the route table lists the new routes, classified `shows: :none`.
- **Spec 121 (the next free patch or minor):** `Game.clean_name` is now one of two callers of a shared module (D1, FR-2); its behaviour and specs do not change.
- **`web/docs/design-system.md`:** the "Check your email" row is built (#42); `.app-header` notes the account link; and the line that says to revisit the manifest `display` setting when sign-in lands is answered: it is unchanged, because guests keep playing without an account.

**Acceptance criteria:**

- [ ] **AC-11.1** Given specs 020, 022 and 121 Then each has a changelog row for spec 042 naming the sections above, and its version line is at least that row's version, and `spec/docs/spec_amendments_spec.rb` checks the rows
- [ ] **AC-11.2** Given `web/docs/design-system.md` Then its `.notice-page` row says built, the `.app-header` entry names the account link, and the manifest note says it was revisited and is unchanged, and `design_system_spec.rb` checks these words
- [ ] **AC-11.3** Given `Game.clean_name` and `Account`'s name cleaning Then both call the one shared module (a scan finds the cleaning rules in one file), and every spec 121 example passes unchanged

## Functional Requirements

### FR-1: Data

Migrations create `accounts` (`email` string not null with a unique index and a check named `accounts_email_is_lowercase` that it is lowercase and holds no character outside ASCII, `name` string null with the check of `games_name_is_none_or_1_to_40`, `webauthn_id` string not null unique, timestamps), `passkeys` (`account_id`, `external_id` unique, `public_key`, `sign_count` integer not null default 0, `label`, `last_used_at`, timestamps), `sign_in_links` (`email`, `token_digest` unique and null until the token is made in the same transaction, `code_digest` null for a row the rake task made, `expires_at`, `consumed_at`, `failed_attempts` integer not null default 0, timestamps) `sessions` (`account_id`, `token_digest` unique, `last_seen_at`, timestamps) and `passkey_challenges` (`nonce_digest` unique, `purpose`, `account_id` null, `challenge`, `expires_at`; plain storage that does not name `WebAuthn`). Foreign keys cascade on account deletion. `Token.digest` (spec 021 D2) makes the token and session digests; the code's HMAC is made by `SignInLink`. Expired rows are pruned as D4 and D7 say; nothing is deleted to void it.

### FR-2: Models and concerns

`Account` normalises its email, cleans and limits its name through the one implementation shared with `Game` (the cleaning of spec 121 D2, moved to a small shared module in `app/models/`, which `Game.clean_name` keeps calling so its specs stay as they are), and holds the 10-passkey cap. `Passkey` is the one model that names `WebAuthn`: it builds options, verifies attestations and assertions, and keeps the sign count rule. `PasskeyCeremonies` is the one controller concern that does: it holds the challenge store and the origin and relying-party id of D12. A challenge is a `passkey_challenges` row found by a random nonce that travels in the encrypted cookie (its digest is stored), and consuming it is one `delete_all` that must report one row, so only one of two racing requests wins (the plan proves it with a race spec). A failed verification consumes the challenge too. `SignInLink` issues, voids and redeems (D4). `Session` and `Current` and the `Authentication` concern read and write the cookie of D7. `ApplicationController` includes `Authentication`, which resumes the session in a `before_action` (the session's touch and the cookie's clean-up happen there, not in a view), so the layout only asks `Current.account`.

### FR-3: Controllers, views and the browser

`SignInsController` (the page), `SignInEmailsController` (the request), `SignInChecksController` (the check page), `SignInLinksController` (confirmation, redeem), `SignInCodesController`, `PasskeySignInsController`, `AccountsController` (`show` and `update`), `PasskeysController` (new, options, create, remove, destroy) and `SessionsController` (destroy) and `OtherSessionsController` (destroy), `SignInAgainsController`, each small. The views use `.field`, `.control`, `.button` and the new `.notice-page`; the confirmation page for removal uses the existing `shared/_confirm`. `passkey_controller.js` is the one Stimulus controller: it feature-detects, calls the options route, calls the browser's `navigator.credentials` and posts the credential's `toJSON()` with the CSRF token, then visits the returned path through Turbo.

### FR-4: Mail and the log

`SignInMailer` builds the email (text and HTML, layout `mailer`) and is delivered with `deliver_now`. One small class decides "mail on or off" from the environment and builds the link base (D11), so the controller, the rake task and the mailer read one place. `config/environments/production.rb` reads the five variables (SMTP timeouts, STARTTLS, no mailer log) and drops the `example.com` placeholder, and `config/deploy.yml` passes the variables to the container (AC-7.11), because a Kamal deploy cannot turn mail on otherwise.

### FR-5: Documents

`web/README.md` gets "Signing in" (what it is, the variables, the log fallback and its warning, the rake task, the passkey origin warning) and the table of variables gains six rows (the five of D11 and `TRUCEBEARER_PASSKEY_ORIGIN`) and the `TRUCEBEARER_HOST` row says the emailed link is built from it. The spec 020 words scan covers the new views and the mailer. `web/docs/design-system.md` marks the `.notice-page` row built, and `web/CHANGELOG.md` records the feature under "Unreleased" (#42), as `web/AGENTS.md` asks.

## Non-Functional Requirements

### Security

- No password is asked for or stored. No secret is stored in the clear: the link token and the session token by their SHA-256 digests, the code by an HMAC keyed from `secret_key_base`. A code is 8 digits, and an address gets 10 wrong tries per 24 hours (D4), so a guess succeeds with a chance of at most 5 in 10^7 per address per day.
- A link and a code are single use and 15 minutes long, and the per-address limits bound how many are live at once (D4, D6). The two lockouts D6 records (the 15-minute bucket and the daily caps) are accepted by the maintainer, with the passkey and the operator's rake task as the ways out.
- An email link cannot be pointed at another site by a forged `Host` header (D11). The links of the log mode are visible to whoever reads the log, which the README says.
- Origin and relying-party id are checked on both ceremonies (D3, D12). A passkey from another origin never verifies.
- Every state-changing request has forgery protection, JSON included. A sign-in or sign-out resets the Rails session, so no session or CSRF token survives it.

### Privacy

- An email address and a display name are personal data. The name is shown to its owner alone (D1). The address is stored on the account and, for a pending request, on a `sign_in_links` row until the next issue prunes it, filtered from the request log, never in a cache key, never on any game page, stream or `<title>`.

### Reliability

- Redeeming is atomic. A mail failure never breaks the page. A migration on a database with games keeps every game and adds only new tables.
- A browser with no passkey support, or a failed ceremony, always has the email route.

### Accessibility and layout

- Every field has a visible label and a tied hint, every control is at least 44 pixels tall, the page works at 360 pixels without sideways scroll, and the passkey button is a real `button`.

## Error Scenarios

| Situation | Result |
|---|---|
| Not an email shape | 422, the form again, one message |
| Address with or without an account | The same page, status and email (D10) |
| Too many requests | 429, `strangers/too_many` (or `{"error":"too_many"}` for JSON) |
| Link expired, used or forged | 422, "That link didn't work", a way to ask again |
| Wrong code | 422, "That code didn't work"; the address's tenth wrong try in 24 hours refuses its codes for the rest of the window (the link still works) |
| Passkey ceremony fails | 422, a generic JSON message, nothing stored or signed; the page shows a short message and the email route stays |
| Signed-out JSON request | 401, `{"error":"signed_out"}` |
| `/sign-in/check` with no valid pending cookie | 303 to `/sign-in` |
| Browser cannot do passkeys | Button hidden, email route shown |
| Signed-out visit to `/account` | 303 to `/sign-in` |
| Passkey of another account | 404 |
| Mail server error | The normal page; one `error` log line |
| Mail not configured | The normal page; one `info` log line with the link and code |
| Session idle over 30 days or a bad cookie | Signed out, cookie deleted, no error |

## Open Questions

None. The maintainer answered the five product questions on 30 November 2026:

| # | Question | Decision |
|---|---|---|
| Q1 | What an account holds besides the email (D1) | An optional display name, editable on the account page, never required; shown in 1.0 only to its owner on the account page |
| Q2 | The sign-up flow (D2) | Email first, proved by a link or code, then a skippable prompt to add a passkey |
| Q3 | Where sign-in is reached while hosts need none (D8) | A small "Sign in" link in the page chrome, plus `/sign-in` |
| Q4 | How long a session lasts (D7) | 30 days from last use, the same for passkey and link |
| Q5 | What happens when a passkey is lost (D9) | Sign in by email, add a new passkey, remove the old one on the account page; no recovery codes |

Also decided: one account per email address, and removing the last passkey is allowed. Two things are chosen here and raised for Gate A: the link needs a confirmation button (D5), and an account is created at first redemption rather than at the request (D2).

## Out of Scope (Future Considerations)

- Changing the email address; deleting an account (the maintainer may want a way for a person to remove their data before 1.0); a list of devices (the "Sign out of other devices" button is all there is).
- Naming a passkey; autofill of passkeys in a text field; showing a display name to anyone but its owner (#44 decides where a claimed seat shows it).
- A claim of a guest seat (#44), requiring hosts to sign in (#43), and what the instance passphrase gates (#43).
- Passkeys in a native shell, and a move to Rails' own passkeys when released (the model and the concern are the contained change, D13).

## Follow-up for the root documents

`docs/architecture.md` already records the decision (#157, "Accounts and sign-in" and the Hosting notes). It is outside this side's pull request, so a follow-up root pull request must still: add to the Hosting list of settings `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM`, `TRUCEBEARER_SMTP_PORT`, `TRUCEBEARER_SMTP_USERNAME`, `TRUCEBEARER_SMTP_PASSWORD` (a secret) and `TRUCEBEARER_PASSKEY_ORIGIN` as written in D11 and D12; say under `TRUCEBEARER_HOST` that it is also what the emailed link is built from, and that mail stays off without it; add to "Accounts and sign-in" that an account is an email, an optional display name and its passkeys, that one page signs in and creates the account at the first emailed link or code, that the link opens a confirmation page before it is spent, and that a session lasts 30 days from last use; and say that an account is not required to host or play until #43.

## Verification

| What | How |
|---|---|
| 1.x, 2.x | Request specs of the link, the code and the models; time travel for expiry; a race spec for single use |
| 3.x, 4.x | Request specs with `WebAuthn::FakeClient` (real verification, no stubbing); one system spec with a virtual authenticator on `localhost` for the browser side, the Stimulus controller and the JSON helpers; a system spec with `PublicKeyCredential` removed |
| 5.x | Request specs of the cookie and the row, with time travel |
| 6.x | Request specs with the cache cleared between examples, as the existing rate-limit specs do |
| 7.x | Mailer, config, rake and README specs; `filter_parameters_spec` |
| 8.x | The existing secrecy sweep with the new routes classified; a boundary spec |
| 9.x | The system spec at 360 pixels; the style guide and design-system specs |
| 10.x | The four commands in `web/` |
| 11.x | The amendments spec and the design-system spec |
