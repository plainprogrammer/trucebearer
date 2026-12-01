# Feature 042: Sign in with passkeys and an emailed link

**Status:** Draft
**Version:** 0.2.0
**Created:** 2026-11-30
**Last Updated:** 2026-11-30
**Issue:** #42 (decision: #32, closing comment of 30 November 2026)
**Branch:** `web/42-sign-in`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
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
- Changing or verifying a changed email address, deleting an account, "sign out everywhere", a list of signed-in devices, and renaming a passkey (see Out of Scope).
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

**D1. An account holds an email address and an optional display name (decided by the maintainer).** `accounts` has `email` (stored lowercase with surrounding spaces removed, unique; one account per address), `name` (nullable) and a random `webauthn_id` (the passkey user handle, 32 random bytes; never the email and never an id derived from it). No password column, no `bcrypt`. The name is never required: signing up and signing in never ask for it, and an account with no name works everywhere. It is set and changed only on the account page, by the account's owner (`PATCH /account`). It is cleaned and limited exactly as a game's name is (spec 121 D2: invisible and bidirectional characters removed, runs of whitespace made one space, a name with no visible character is none, 40 characters at most, refused over 40 with "Keep the name to 40 characters or fewer."), through the same code, so the two never drift. It is shown in 1.0 only to its owner: on the account page (in the field, and in a "Signed in as" line with the email) and nowhere else in this Issue: not in the header, not on any game page, and to no other person. Where #44 shows it (a claimed seat) is that Issue's decision, and it will have to amend this spec. A blank field clears it. The passkey user handle and a passkey's label never use it.

**D2. One page signs in and signs up; an account is made when an emailed link or code is first used (decided by the maintainer).** The person types an email address and asks for a link. Whether or not the address has an account, the answer is the same page and the same email (D10). Redeeming the link or code signs the person in, and if no account has that address yet, creates it in the same step, so an account always has a proven address (no squatting, no unverified accounts). A person whose account is new is then offered "Add a passkey" (skippable); a person whose account has a passkey is not asked again. A passkey cannot be the first thing an account has, because a passkey needs an account to belong to. The alternatives (passkey first, or email and passkey in one step) were rejected: they need the address proven later, and they fail on a browser or phone without passkeys.

**D3. Passkey rules.** Registration asks for a discoverable credential (so sign-in needs no email typed first) with user verification required and no attestation. The passkey is stored as its credential id (unique), its public key, a sign count, a label ("Added 30 Nov 2026", in the table's zone, `TRUCEBEARER_TIME_ZONE`) and when it was created and last used. An account holds at most 10 passkeys, and registering a credential the account already holds is refused. The sign count is checked only when it can mean something: a stored count above zero and a presented count that is not higher is a refused sign-in, and a count of zero is accepted (synced passkeys always report zero). The challenge of each ceremony is random, single use, bound to the browser that asked, and valid for 5 minutes. Both ceremonies verify the origin and the relying-party id (D12). A failed verification is a refusal with a generic message and writes nothing.

**D4. The emailed link and the typed code are one issued sign-in.** Asking for a link creates a `sign_in_links` row: the normalised address, a digest of a token made with `generates_token_for` (15 minutes, signed), a digest of a 6-digit code, an expiry, a consumed time and a count of wrong code tries. Neither the token nor the code is stored in the clear. A newer request for the same address voids every earlier unconsumed one, so only the newest email works. Redeeming is one atomic update that sets the consumed time only if the row is unconsumed, unexpired and (for a code) under 5 wrong tries, so a link or code works once, even when two requests race. A wrong code adds a try, and the fifth wrong try voids the row. Expired and consumed rows are deleted when a new link is issued, so no job is needed. The email says the link is good for 15 minutes and for one use, and says to ignore it if the person did not ask.

**D5. The link opens a confirmation page, and only a button consumes it.** Mail scanners and link previewers open links before the person does, so a link that signed in on `GET` would be spent before use. `GET /sign-in/link?token=…` shows "Sign in as <address>" with one button; `POST /sign-in/link` with the token redeems it. The token travels in the query (as the host link's does, spec 021), so Rails' log filter hides it; the `GET` itself changes nothing. The code is typed on the page that follows the request (D10) and is bound to the browser that asked for it (a signed, short-lived "pending sign-in" cookie holding the issued row's id and nothing else), whereas the link works from any browser, so a person can ask on a laptop and open the email on a phone.

**D6. Rate limits.** The request for a link has two limits, both counted whether or not the address has an account: 10 per 3 minutes per client (`client_key`, as spec 021 FR-8) and 5 per 15 minutes per address (keyed by a digest of the normalised address, never the address). Code tries are limited by D4 and by 10 per 3 minutes per client. The two passkey ceremonies (options and verification) are limited to 20 per 3 minutes per client. A limited request gets the app's existing "too many tries" response (status 429, `strangers/too_many`). The numbers are starting values; they are constants in one place.

**D7. A session is a row, and lasts 30 days from last use (decided by the maintainer).** Signing in creates a `sessions` row (the account, a digest of a random token, created and last-seen times) and sets one cookie, `account_session`: signed, permanent, httponly, `lax`, secure under `force_ssl` or in production (as spec 021 FR-2's). A session is valid while its last-seen time is within 30 days; a request touches it at most once an hour. Signing out deletes the row and the cookie. A new token is made at every sign-in, so a token that was somehow known before cannot be carried into a session. Passkey and link sign-ins make the same kind of session. The cookie is separate from every guest cookie and never read by a game page's access checks (D14).

**D8. Where sign-in is reached (decided by the maintainer).** The layout's header gains one small 44-pixel link at its right end: "Sign in" when no account is signed in, "Account" when one is. Nothing else changes while hosts need no account: no game page asks anyone to sign in. `/sign-in` and `/account` are normal pages with meaningful URLs, usable from a native shell later.

**D9. A lost passkey is recovered by email (decided by the maintainer).** A person who lost the phone that held a passkey signs in with the emailed link or code, goes to the account page, removes the lost passkey (a confirmation page, like the app's other consequential actions) and adds a new one. No recovery codes are issued: the proven email address is already the recovery path, and codes would be a second secret to keep. Removing the last passkey is allowed, because email still works. For a self-hoster with no mail, the rake task (D11) is the recovery path.

**D10. Asking for a link never says whether the address has an account.** The response, the status, the headers, the cookies set and the email sent are the same for an address that has an account and one that has none, and the same whether mail is on or off. The only difference an outside observer may see is the 422 for an address that is not an email shape. A signed-in person who asks for a link for their own address is allowed and gets the same page.

**D11. Mail is on only when it is fully set; otherwise the link and code go to the log.** Environment variables:

| Variable | Secret | Meaning |
|---|---|---|
| `TRUCEBEARER_SMTP_ADDRESS` | No | The mail server's host name. Setting it (with the two below) turns mail on |
| `TRUCEBEARER_MAIL_FROM` | No | The From address, such as `Trucebearer <play@example.org>` |
| `TRUCEBEARER_SMTP_PORT` | No | Default 587 (STARTTLS); port 465 uses implicit TLS |
| `TRUCEBEARER_SMTP_USERNAME` | No | Omit for a server that needs none |
| `TRUCEBEARER_SMTP_PASSWORD` | Yes | Omit for a server that needs none |

Mail is on only when `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM` and `TRUCEBEARER_HOST` are all set and non-blank. `TRUCEBEARER_HOST` is required because the link in the email is built from it (`https://` and the host), never from the request's `Host` header, which a stranger controls; without that rule a forged header could point a victim's link at another site. In every other case the app sends nothing, and writes one log line at `info` level naming the address, the link and the code (the line is deliberate: the log is the operator's, and whoever reads it can sign in as anyone who asks; `web/README.md` says so). In log mode the link is built from the request's own host. The rake task `sign_in:link EMAIL=<address>` issues a link as a request would (without the rate limits), prints the link and the code, and creates nothing else; it is run on a Kamal deploy with `bin/kamal app exec 'bin/rails sign_in:link EMAIL=<address>'`, and prints a path only, with a note to set `TRUCEBEARER_HOST`, when that variable is unset. A mail server that fails is a logged error and the page still shows the same answer (D10); the person can ask again.

**D12. The passkey origin and relying-party id come from the environment.** `TRUCEBEARER_PASSKEY_ORIGIN` (not a secret, optional) is the one origin passkeys are created and checked for, such as `https://play.example.org`. When it is unset it is `https://` and `TRUCEBEARER_HOST`; when that is unset too, the request's own origin (so a self-hoster who sets nothing, and development on `localhost`, still work). The relying-party id is the origin's host name. Changing either later makes every existing passkey unusable (the browser scopes a passkey to its id), so `web/README.md` says to choose once; the emailed link still signs everyone in.

**D13. The boundaries.** `webauthn` (cedarcode/webauthn-ruby, `~> 3.5`) is the only new gem the app names. Its own dependencies come with it (`cose`, `cbor`, `bindata`, the attestation gems, `openssl`). It is the right choice because passkey verification (CBOR, COSE keys and signature checks) is security code that must not be hand-written, the alternative (Rails' own passkeys, rails/rails#57100) is not released, and the maintainer chose it in #32. Only two files name `WebAuthn`: the model `Passkey` and the controller concern `PasskeyCeremonies`; a boundary spec fails if any other file in `app/`, `lib/` or `config/` does (as `rules_engine_boundary_spec` does for the adjudicator). The browser side is one Stimulus controller, `passkey_controller.js`, using the browser's own JSON helpers (`PublicKeyCredential.parseCreationOptionsFromJSON`, `parseRequestOptionsFromJSON` and the credential's `toJSON()`) through import maps, with no JavaScript library. When a browser lacks them, the passkey buttons stay hidden and the email route remains. The rest is ordinary Rails: `Account`, `SignInLink` and `Session` models, an `Authentication` concern, `Current`, controllers and views.

**D14. Guest play is untouched.** The new cookie and routes are separate from `host_<id>`, `seat_<id>` and `step_in_<id>`. No game page, access check, `stranger!` response, resumable-games list or stream reads the account session, and no game route requires it. A signed-in browser and a signed-out browser get the same game pages byte for byte, apart from the header link of D8. The instance passphrase is unchanged (#43 changes what it gates).

**D15. The Rails 8 authentication generator is not used.** It writes a password-based `User` (`has_secure_password`, a `password_digest` column, `bcrypt`, a password reset flow), and every piece of that would be removed. The app borrows its shape instead: a `Session` row, a `Current` object and an `Authentication` concern, hand-written.

**D16. Every auth page is `no-store`, and no secret reaches a log.** Every page and JSON response of this feature sends `Cache-Control: no-store`. The log filter gains `email`, `sign_in_code` and `credential` (`token` and `passw` already match). The only line that holds a link or code is the deliberate one in D11.

## URLs

| Path | Method | What |
|---|---|---|
| `/sign-in` | GET | The page: a passkey button (hidden until the browser can), and the email form |
| `/sign-in/link` | POST | Asks for a link. Redirects to the check page |
| `/sign-in/check` | GET | The "Check your email" page (`.notice-page`) with the code form and "Send again" |
| `/sign-in/code` | POST | Redeems a typed code |
| `/sign-in/link` | GET | `?token=`. The confirmation page (D5) |
| `/sign-in/link` | POST | Redeems the link (the form of the confirmation page; token in a hidden field) |
| `/sign-in/passkey/options` | POST | JSON: the request options and a challenge |
| `/sign-in/passkey` | POST | JSON: verifies an assertion, signs in |
| `/account` | GET | The email, the name field, the passkeys, "Add a passkey", "Sign out". Signed-in only |
| `/account` | PATCH | Sets, changes or clears the display name |
| `/account/passkeys/new` | GET | The "Add a passkey" page (also where a new account is sent) |
| `/account/passkeys/options` | POST | JSON: the creation options and a challenge |
| `/account/passkeys` | POST | JSON: verifies an attestation, stores the passkey |
| `/account/passkeys/:id/remove` | GET | The confirmation page |
| `/account/passkeys/:id` | DELETE | Removes the passkey |
| `/session` | DELETE | Signs out |

Where a path appears twice (`/sign-in/link`, `/account`), the controller is one and the actions are `show` and `create`, or `show` and `update`. A route that needs an account and gets none redirects to `/sign-in` (303 for a non-GET) and carries no return address. Every route is classified in `spec/support/secrecy_routes.rb` as showing no order data (`shows: :none`).

## User Stories

### Story 1: Sign in by emailed link, which also makes the account (the first test)

**As a** player or host with no passkey
**I want** to type my email and open a link
**So that** I am signed in, with an account the first time

**Acceptance criteria:**

- [ ] **AC-1.1** *(the first test, a request spec)* Given mail is on and no account has `Ann@Example.org ` When it is posted to `/sign-in/link` Then one email is sent to `ann@example.org`, the response redirects to `/sign-in/check`, and no account exists yet; When the email's link is requested Then a confirmation page names `ann@example.org` and signs nobody in; When its form is posted Then one account exists, the response redirects to `/account/passkeys/new`, an `account_session` cookie is set and `GET /account` returns 200
- [ ] **AC-1.2** Given an existing account When it asks for a link and posts the link's form Then no second account is made and the response redirects to `/` (D2: an account with a passkey, or one that was asked once, is not nagged)
- [ ] **AC-1.3** Given the same link posted twice, or two posts at once Then exactly one succeeds and the other shows "That link didn't work" with a way to ask again (D4: atomic, single use)
- [ ] **AC-1.4** Given a link older than 15 minutes (time travelled), a tampered token, a token of another address's row and an empty token Then each shows the same "That link didn't work" page with status 422 and signs nobody in
- [ ] **AC-1.5** Given a link requested twice for one address Then only the second email's link works and the first shows "didn't work"
- [ ] **AC-1.6** Given a `GET` of the link, however many times (a scanner) Then the row is still unconsumed and the link still works once
- [ ] **AC-1.7** Given a value that is not an email shape (no `@`, spaces inside, over 254 characters, a non-ASCII domain, an array or hash sent as `email`) Then the response is the form again with status 422 and one message, no row, no email
- [ ] **AC-1.8** Given the database Then `sign_in_links` holds a digest of the token and of the code and neither value in the clear, and `accounts` and every table hold no password column (a schema scan for `password`)
- [ ] **AC-1.9** Given the email Then it has a plain-text and an HTML part, holds the link on the configured host over `https`, the code, "15 minutes" and "one use", and holds no "Diplomacy" or "Dip" word (spec 020 AC-6.5 scan covers the mailer views)

### Story 2: The typed code

**Acceptance criteria:**

- [ ] **AC-2.1** Given a request made in this browser and its code typed on `/sign-in/check` Then it signs in as AC-1.1 does, and the redirect is the same
- [ ] **AC-2.2** Given a wrong code Then the page shows "That code didn't work" with status 422 and a try is counted; given the fifth wrong code Then the row is void and even the right code fails afterwards, and the page offers to ask again
- [ ] **AC-2.3** Given the right code typed in a browser that did not ask (no pending cookie, or one for another row, or a tampered one) Then it fails like a wrong code and signs nobody in
- [ ] **AC-2.4** Given the right code after 15 minutes, after the link was used, or after a newer request Then it fails
- [ ] **AC-2.5** Given an address with no account and an address with one Then `/sign-in/check` is identical for both (D10), and a code for the first creates the account
- [ ] **AC-2.6** Given a code with spaces or a hyphen in it ("123 456") Then it is accepted as 123456; given letters or the wrong length Then it is a wrong code
- [ ] **AC-2.7** Given 11 code posts from one client in 3 minutes Then the eleventh is the 429 response

### Story 3: Sign in with a passkey

**Acceptance criteria:**

- [ ] **AC-3.1** *(request spec, using the gem's own fake authenticator, so real verification runs)* Given an account with a passkey When options are requested and the fake client's assertion is posted Then a session is made, the response is JSON with the path to go to, and the passkey's last-used time and sign count are updated
- [ ] **AC-3.2** Given an assertion for a credential id no account holds, a bad signature, another origin, another relying-party id, a replayed challenge, an expired challenge (6 minutes), a challenge from another browser and a missing challenge Then each is the same generic JSON refusal, status 422, and no session is made
- [ ] **AC-3.3** Given a stored count of 5 and a presented count of 5 or 4 Then it is refused; given a stored 5 and a presented 6, or a stored 0 and a presented 0, Then it signs in
- [ ] **AC-3.4** Given the sign-in options Then they name no email and no credential id (discoverable sign-in), require user verification, and use the relying-party id of D12
- [ ] **AC-3.5** Given `TRUCEBEARER_PASSKEY_ORIGIN` set, unset with `TRUCEBEARER_HOST` set, and both unset Then the origin checked is the setting, `https://<host>`, and the request's own origin
- [ ] **AC-3.6** Given 21 option requests from one client in 3 minutes Then the twenty-first is the 429 response (as JSON for the JSON routes)
- [ ] **AC-3.7** *(system spec)* Given headless Chrome with a virtual authenticator, served on `localhost` (an IP address cannot be a relying-party id) When a person with an account and a passkey taps "Sign in with a passkey" on `/sign-in` Then they land signed in, with no email typed and no sign-in link shown after
- [ ] **AC-3.8** Given a browser without the JSON helpers (the `PublicKeyCredential` object missing) Then the passkey button is hidden, the email form is shown and works, and no script error is thrown (system spec with the object removed)

### Story 4: Add, list and remove passkeys; the name; sign out

**Acceptance criteria:**

- [ ] **AC-4.1** *(request spec, fake authenticator)* Given a signed-in account When creation options are requested and a valid attestation is posted Then one passkey is stored for that account with the label "Added <date>", and the account page lists it
- [ ] **AC-4.2** Given creation options Then they hold the account's `webauthn_id` as the user handle, ask for a discoverable credential with user verification required and no attestation, and exclude the account's existing credentials
- [ ] **AC-4.3** Given the same authenticator registered twice, an attestation signed for another origin, a bad one, a replayed challenge, a signed-out browser, and an account that already holds 10 passkeys Then each is refused, nothing is stored, and the response for a signed-out browser redirects to `/sign-in`
- [ ] **AC-4.4** Given a passkey that belongs to another account When its removal page or `DELETE` is requested Then the response is a 404 and nothing is removed, and the same for an id that does not exist
- [ ] **AC-4.5** Given the removal confirmation page and its confirmation Then the passkey is gone, and removing the last one is allowed and leaves the account able to sign in by email
- [ ] **AC-4.6** Given `DELETE /session` Then the row and the cookie are gone, the response redirects to `/` and `GET /account` redirects to `/sign-in`; and the session's token no longer works if replayed
- [ ] **AC-4.7** *(system spec)* Given a signed-in browser with a virtual authenticator When "Add a passkey" is tapped on `/account/passkeys/new` Then the page then lists the passkey, and signing out and back in with it works
- [ ] **AC-4.8** Given a new account's first sign-in Then it is sent to `/account/passkeys/new`, which has a "Not now" link to `/`; and the page is the same one the account page's "Add a passkey" opens
- [ ] **AC-4.9** Given a signed-in account with no name When `PATCH /account` is sent `name` "Ann" Then the account's name is "Ann", the response redirects to `/account`, and the page shows "Ann" in the field and in a "Signed in as" line with the email
- [ ] **AC-4.10** Given no name, an empty one, whitespace only, or a name of invisible characters only Then the name is cleared (null) and the response is the same redirect; given a name of 41 characters after cleaning Then it is refused with status 422, "Keep the name to 40 characters or fewer.", the form again with the cleaned name cut to 40, and nothing is stored; and the cleaning is the one of spec 121 D2 (the inputs of that spec's AC-1.3 and AC-1.4 give the same results here, through one shared implementation)
- [ ] **AC-4.11** Given `name` sent as an array or a hash Then it is treated as no name; given a name holding markup (`<script>alert(1)</script>`) Then the account page shows the characters typed and holds no `script` in `main`, and the source of the account views holds none of `raw`, `html_safe`, `sanitize`, `simple_format` or `safe_join`
- [ ] **AC-4.12** Given a signed-out browser When `PATCH /account` is sent Then it redirects to `/sign-in` and stores nothing; and no request can set another account's name (the account is always the session's)
- [ ] **AC-4.13** Given an account with a name Then the name appears in no email, no `<title>`, no header link, no game page, no stream message and no log line written by the app, and signing up and signing in work with no name given

### Story 5: Sessions

**Acceptance criteria:**

- [ ] **AC-5.1** Given a session last used 29 days ago Then it still works and its last-seen time is moved forward; given one last used 31 days ago Then it does not work, the cookie is deleted, and the response is the signed-out one
- [ ] **AC-5.2** Given a request within an hour of the last touch Then the row is not written again
- [ ] **AC-5.3** Given a forged, unsigned, tampered, another-app's or unknown-token `account_session` cookie Then the browser is signed out, the request does not fail, and the cookie is deleted
- [ ] **AC-5.4** Given the cookie Then it is signed, permanent, httponly, `SameSite=Lax` and secure under `force_ssl`, and the stored row holds only a digest of the token
- [ ] **AC-5.5** Given two sign-ins Then they make two rows and two different tokens; signing out of one leaves the other

### Story 6: Rate limits, no enumeration and no oracle

**Acceptance criteria:**

- [ ] **AC-6.1** Given 11 link requests in 3 minutes from one client (varying the address) Then the eleventh is the 429 response; given 6 requests in 15 minutes for one address from varying clients Then the sixth is the 429 response; and a different address or client is unaffected
- [ ] **AC-6.2** Given a link request for an address that has an account and one that has none Then the status, body (apart from nothing: the page names no address that was not typed), headers and cookies match, except the cookie's signed value, and the same holds in log mode and in mail mode
- [ ] **AC-6.3** Given the per-address limit Then its cache key holds a digest, never the address (a scan of the cache entries)
- [ ] **AC-6.4** Given forgery protection Then each `POST` and `DELETE` of this feature, the JSON ones included, is refused without a valid token and accepted with one (as `forgery_spec` does for the rest)
- [ ] **AC-6.5** Given every response of this feature Then it carries `Cache-Control: no-store`

### Story 7: Mail settings, the log and the rake task

**Acceptance criteria:**

- [ ] **AC-7.1** Given `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM` and `TRUCEBEARER_HOST` set Then mail is on and its delivery settings read the five variables (port default 587, 465 implicit TLS, username and password only when set)
- [ ] **AC-7.2** Given any one of the three unset or blank Then mail is off: no email is sent, one `info` log line holds the address, the link and the code, and the page is the same as in mail mode (AC-6.2)
- [ ] **AC-7.3** Given mail on with `TRUCEBEARER_HOST` `play.example.org` and a request with `Host: evil.example` Then the emailed link starts with `https://play.example.org/`
- [ ] **AC-7.4** Given the mail server raising an error Then the page is still the normal answer, one `error` log line says delivery failed (with no code and no link), and no row is left redeemable by nobody else
- [ ] **AC-7.5** Given `bin/rails sign_in:link EMAIL=ann@example.org` Then it prints a working link and its code, a second run voids the first, a missing or malformed `EMAIL` exits with an error and a message and writes nothing, and with `TRUCEBEARER_HOST` unset it prints a path and a note
- [ ] **AC-7.6** Given the production config with and without the variables Then it boots in both, `default_url_options` no longer holds `example.com`, and the delivery method is SMTP only in the first (a config spec, as `production_config_spec`)
- [ ] **AC-7.7** Given a request log of a sign-in `POST` and a link `GET` Then `email`, `sign_in_code`, `credential` and `token` parameters are `[FILTERED]` (as `filter_parameters_spec`)
- [ ] **AC-7.8** Given `web/README.md` Then it documents each variable above, the log fallback with its warning, the rake task and its `bin/kamal app exec` form, and the passkey origin and its "choose once" warning; and it names the new gem's reason

### Story 8: Guest play and the secrecy and boundary specs are untouched

**Acceptance criteria:**

- [ ] **AC-8.1** Given the existing request, system and secrecy specs Then they pass unchanged except where they count header links (D8)
- [ ] **AC-8.2** Given a signed-in browser and a signed-out browser that hold the same game cookies Then every game route of `SecrecyRoutes::APP` returns the same status and the same body (apart from the header link) to both
- [ ] **AC-8.3** Given the secrecy route table Then every route of the URLs table is classified `shows: :none`, and the sweep's guards pass (a route not classified fails the suite)
- [ ] **AC-8.4** Given the `WebAuthn` constant Then only `app/models/passkey.rb` and `app/controllers/concerns/passkey_ceremonies.rb` name it in `app/`, `lib/` and `config/` (a boundary spec); and the only new gem in `Gemfile` is `webauthn`
- [ ] **AC-8.5** Given no account is signed in Then no game page, `stranger!` response or stream message mentions accounts, and the resumable-games list is built from the guest cookies alone, as before

### Story 9: The screens at 360 pixels, and the style guide

**Acceptance criteria:**

- [ ] **AC-9.1** *(system spec)* Given a browser at 360 pixels Then `/sign-in`, `/sign-in/check`, `/sign-in/link` (with a made token), `/account`, `/account/passkeys/new` and the removal page have no sideways scroll, every button and link is at least 44 pixels tall, every field is labelled and tied to its hint, and the focus ring is the `focus` token's
- [ ] **AC-9.2** Given the "Check your email" page Then it is drawn with `.notice-page` (a heading, a sentence naming the address typed, the code field, a "Send again" button and a link to change the address), and `/styleguide` shows `.notice-page` with its form built from `.field` and `.button`
- [ ] **AC-9.3** Given `web/docs/design-system.md` Then the "Check your email" row says built (#42), and the design-system spec checks it
- [ ] **AC-9.4** Given the code field Then it is `inputmode="numeric"`, `autocomplete="one-time-code"` and `autocapitalize="off"`, and the email field is `type="email"`, `autocomplete="username webauthn"` and `autocapitalize="off"`
- [ ] **AC-9.5** Given the stylesheets Then they stay within the byte budget of `stylesheet_rules_spec` (a rule is added only if the existing classes cannot do the job) and the words and contrast specs pass
- [ ] **AC-9.6** With `SCREENSHOTS=<dir>` the system spec writes screenshots of each page above at 360 pixels, and the pull request holds them under `docs/specs/042-sign-in/screens/`

### Story 10: The commands

**Acceptance criteria:**

- [ ] **AC-10.1** Given `web/` Then `bundle exec rspec`, `bundle exec rubocop`, `bundle exec brakeman` and `bundle exec bundler-audit check --update` all pass; the Brakeman report has no new warning
- [ ] **AC-10.2** Given the pull request Then it says why `webauthn` is the only new dependency (D13), lists the environment variables the root pull request must add to `docs/architecture.md`, and records the implementation review

## Functional Requirements

### FR-1: Data

Migrations create `accounts` (`email` string not null with a unique index and a check that it is lowercase, `name` string null with the check of `games_name_is_none_or_1_to_40`, `webauthn_id` string not null unique, timestamps), `passkeys` (`account_id`, `external_id` unique, `public_key`, `sign_count` integer not null default 0, `label`, `last_used_at`, timestamps), `sign_in_links` (`email`, `token_digest` unique, `code_digest`, `expires_at`, `consumed_at`, `failed_attempts` integer not null default 0, timestamps) and `sessions` (`account_id`, `token_digest` unique, `last_seen_at`, timestamps). Foreign keys cascade on account deletion. `Token.digest` (spec D2 of 021) makes every digest.

### FR-2: Models and concerns

`Account` normalises its email, cleans and limits its name through the one implementation shared with `Game` (the cleaning of spec 121 D2, moved to a small shared module in `app/models/`, which `Game.clean_name` keeps calling so its specs stay as they are), and holds the 10-passkey cap. `Passkey` is the one model that names `WebAuthn`: it builds options, verifies attestations and assertions, and keeps the sign count rule. `PasskeyCeremonies` is the one controller concern that does: it holds the challenge cookie (encrypted, single use, 5 minutes) and the origin and relying-party id of D12. `SignInLink` issues, voids and redeems (D4). `Session` and `Current` and the `Authentication` concern read and write the cookie of D7. `ApplicationController` includes `Authentication`, which only reads the cookie when the layout asks whether someone is signed in.

### FR-3: Controllers, views and the browser

`SignInsController` (the page), `SignInLinksController` (request, confirmation, redeem), `SignInCodesController`, `PasskeySignInsController`, `AccountsController` (`show` and `update`), `PasskeysController` (new, options, create, remove, destroy) and `SessionsController` (destroy), each small. The views use `.field`, `.control`, `.button` and the new `.notice-page`; the confirmation page for removal uses the existing `shared/_confirm`. `passkey_controller.js` is the one Stimulus controller: it feature-detects, calls the options route, calls the browser's `navigator.credentials` and posts the credential's `toJSON()` with the CSRF token, then visits the returned path through Turbo.

### FR-4: Mail and the log

`SignInMailer` builds the email (text and HTML, layout `mailer`). One small class decides "mail on or off" from the environment and builds the link base (D11), so the controller, the rake task and the mailer read one place. `config/environments/production.rb` reads the five variables and drops the `example.com` placeholder.

### FR-5: Documents

`web/README.md` gets "Signing in" (what it is, the variables, the log fallback and its warning, the rake task, the passkey origin warning) and the table of variables gains five rows. The spec 020 words scan covers the new views and the mailer. `web/docs/design-system.md` marks the `.notice-page` row built, and `web/CHANGELOG.md` records the feature under "Unreleased" (#42), as `web/AGENTS.md` asks.

## Non-Functional Requirements

### Security

- No password is asked for or stored. No secret (token, code, session token) is stored in the clear: each is a SHA-256 digest of 192 random bits or a hash of a 6-digit code with a 5-try bound (a 10⁻⁵ chance of a lucky guess per issued code, before the client limit).
- A link and a code are single use, 15 minutes long, and void each other when a newer one is issued (D4).
- An email link cannot be pointed at another site by a forged `Host` header (D11). The links of the log mode are visible to whoever reads the log, which the README says.
- Origin and relying-party id are checked on both ceremonies (D3, D12). A passkey from another origin never verifies.
- Every state-changing request has forgery protection, JSON included.

### Privacy

- An email address and a display name are personal data. The name is shown to its owner alone (D1).
- An email address is personal data. It is stored on the account and, for a pending request, on a `sign_in_links` row until the next issue prunes it, filtered from the request log, never in a cache key, never on any game page, stream or `<title>`.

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
| Too many requests | 429, `strangers/too_many` (or the JSON equivalent) |
| Link expired, used, voided or forged | 422, "That link didn't work", a way to ask again |
| Wrong code (fifth) | 422, "That code didn't work" (the row is void) |
| Passkey ceremony fails | 422, a generic JSON message, nothing stored or signed |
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

- Changing the email address; deleting an account (the maintainer may want a way for a person to remove their data before 1.0); "sign out everywhere"; a list of devices.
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
