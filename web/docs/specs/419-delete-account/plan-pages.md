# Implementation Plan: Delete an account, second pull request (pages)

**Goal:** A person deletes their own account from the account page, proving it with an emailed code. Closes #419 and retires this folder.
**Spec:** docs/specs/419-delete-account/spec.md (Stories 5 and 7, the Words table, the page, request and code contracts).
**Created:** 2027-01-01
**Starts from:** the first pull request. The Global Constraints of `plan.md` hold, and its tasks are done.

## Global Constraints

- No CSS: four stylesheet bytes are free. The choices use `.choices` and `.choice`, already in `components.css`.
- The words on screen are the spec's Words table, verbatim, plus "That code didn't work." as the sign-in code page says it.
- The code is never written beside an address, and the address never reaches a log, debug included.
- The confirmation says nothing about backups that is not true of every server.
- The code page holds together at 320 pixels wide with its two buttons and with doubled text, with the styles there are.

## Review Focus

1. **A signed-in session alone deletes.** Pinned in T12: "no code, a wrong, used or expired one, another account's, a sign-in code or a passkey assertion deletes nothing".
2. **A right code is lost to stale choices.** Pinned in T12: "a right code with choices that no longer stand changes nothing and the code still works".
3. **Guessing the code.** Pinned in T10: "the tenth wrong try of the day stops every code, parallel tries included".
4. **A deletion under a second request or a changed game.** Pinned in T13: "the same code sent twice", "the candidate releases before the deletion commits".

## Wave 10: Contracts and stubs

### Task T10: The code

**Implements:** FR-1
**Files:** create `db/migrate/20270101120300_create_deletion_codes.rb`, `app/models/deletion_code.rb`, `spec/models/deletion_code_spec.rb`, `spec/migrations/create_deletion_codes_spec.rb`; modify `db/schema.rb`, `.yardopts`, `app/models/account_deletion.rb` (remove the account's codes), `spec/models/account_deletion_spec.rb`.
**Interfaces:**
- Produces:

`DeletionCode < ApplicationRecord`, which `belongs_to :account`, with `LIFETIME = 15.minutes`, `CODE_DIGITS = 8`, `DAILY_CAP = 20`, `WRONG_TRIES_PER_DAY = 10`:

- `self.issue!(account) -> [DeletionCode, String]`; rows older than a day go first.
- `self.over_daily_cap?(account) -> Boolean`.
- `self.right?(account, typed) -> Boolean`; spaces and hyphens ignored; a wrong try counts; false once the day's tries are spent. In one transaction of its own it first reads the account, uncached, and raises `Account::Gone` when it is not there: a deletion that committed since the request began has taken its codes, and that request is answered as signed out, not as a wrong code.
- `self.live?(account) -> Boolean`, a code not yet expired.
- `self.spent?(account) -> Boolean`, the day's wrong tries used up.

`deletion_codes`: `account_id` (not null, foreign key, `on_delete: :cascade`), `code_digest` (not null), `expires_at` (not null), `failed_attempts` (integer, not null, default 0), `created_at`. The digest is an HMAC keyed from `secret_key_base`, with its own purpose string.

**Test cases:** the code is 8 digits and only its digest is stored; right within 15 minutes, not after; another account's code is wrong; a sign-in code is wrong; the tenth wrong try of the day stops every code, and parallel tries from two connections never count fewer than were made; 20 issued in a day is the cap, and rows older than a day stop counting; a deletion removes the account's codes; the migration goes up and down on a filled database. `right?` for a deleted account raises `Account::Gone`; `live?` and `spent?`.
**Satisfies:** AC-5.6
**Depends on:** nothing
**Wave:** 10

### Task T11: Delivery

**Files:** create `app/models/deletion_code_delivery.rb`, `app/mailers/deletion_code_mailer.rb`, `app/views/deletion_code_mailer/code.{html,text}.erb`, `spec/models/deletion_code_delivery_spec.rb`, `spec/mailers/deletion_code_mailer_spec.rb`; modify `config/initializers/filter_parameter_logging.rb` (`:deletion_code`), `.yardopts`.
**Interfaces:**
- Consumes: `DeletionCode.issue!`, `SignInSettings.mail_on?`.
- Produces: `DeletionCodeDelivery.call(account) -> void`; `DeletionCodeMailer.code(email, code)`.

**Notes:** sent in the request, never queued. The mail has the code, how long it lasts, what it does, and no link. With no mail server one info line gives the account number and the code. A failed send logs the error's class only; `issue!` stays outside that rescue, as in `SignInDelivery`, so a deleted account's foreign-key error still answers signed out. The mail also says what to do if they did not ask: someone else is signed in to their account, so "Sign out of other devices".
**Implements:** FR-1
**Test cases:** mails only the account's address; no link in either part; with no mail server logs the account number and code and no address; a failing server logs the class and raises nothing; with the mailer's logger off, as production sets it, nothing at debug level holds the address; `deletion_code` is filtered (`spec/requests/filter_parameters_spec.rb`).
**Satisfies:** AC-5.6
**Depends on:** T10
**Wave:** 10

## Wave 11: The pages

### Task T12: Routes, controllers and views

**Files:** create `app/controllers/account_deletions_controller.rb`, `app/controllers/account_deletion_codes_controller.rb`, `app/views/account_deletions/show.html.erb` (with partials for the game choices and the only admin), `app/views/account_deletion_codes/show.html.erb`, `spec/requests/account_deletion_pages_spec.rb`; modify `config/routes.rb`, `app/views/accounts/show.html.erb`, `app/models/account_deletion.rb`, `config/native/path-configuration.v1.json`, `spec/support/native_pages.rb`, `spec/support/secrecy_routes.rb`, `spec/requests/order_secrecy_spec.rb` (the name sweep lists the confirmation), `spec/requests/session_forms_spec.rb`, `spec/requests/sign_in_forgery_spec.rb`.
**Interfaces:**
- Consumes: `running_games`, `candidates`, `run!`, `DeletionCode`, `DeletionCodeDelivery.call`.
- Produces:

- `AccountDeletion.only_admin?(account) -> Boolean`.
- `AccountDeletion.choice_problem(account, choices) -> nil, :choose` (a running game has none) or `:changed` (a power that is no candidate).
- `AccountDeletion.over_count(account) -> Integer`, the hosted games that are over, which stay with no host.

| Route | Does |
|---|---|
| `GET /account/delete` (`account_delete_path`) | The confirmation: what goes and stays, seats, one choice for each running game, and "Email me a code" (or "Get a code" with no mail server). Writes nothing |
| `POST /account/delete/code` | Only admin or a choice problem: the confirmation again, 422, no code. Else sends one and redirects (303) to the code page with the choices in the query |
| `GET /account/delete/code` (`account_delete_code_path`) | The code form, the choices as hidden fields, "Send again", "Back". Redirects to `/account/delete` with no live code, for the only admin, or on a choice problem, so it never says a code was sent when none was |
| `POST /account/delete` | In order: only admin, choices, code, `run!`. Success: `end_session`, goodbye banner, `/` (303). A wrong code: the code page, 422. A choice problem or `Refused` for `:choices`: the confirmation, 422, with "Something changed. Check your choices.", also for a game that is new since the code was asked for ("Choose what happens to each game." is for asking) |

Every action: `no_store`, `require_account`; every page carries the Turbo no-cache tag, its 422 versions too; only the form that deletes carries `data-session-change`, because its redirect alone ends a session (`live-updates.md`). Rate limits: asking, 5 per 15 minutes by account and 10 per 3 minutes by client, and "too many tries" when `over_daily_cap?` or `spent?`; entering, 10 per 3 minutes by client. `require_account` is declared before the rate limits, which read the account's id. Choices come in as `choice[<public id>]`; anything that is not a hash counts as none, and only the ids of the account's running games with a power or `retire` are carried on. Both `GET`s are sheets in the path configuration: `^/account/delete(/code)?/?(\\?.*)?$`.

**Implements:** FR-1, FR-3
**Test cases:** the account page's entry; the confirmation's words, its seats, one radio per candidate named by power, none checked, "Retire it" alone with the reason when there is no candidate, the over-games line, and that it writes nothing; no code without a choice; with passkeys, no other way offered; the only admin sees why and has no form, and a forged post changes nothing; choices carried through asking and entering delete as chosen; no code, a wrong, used or expired one, another account's, a sign-in code or a passkey assertion deletes nothing; a right code with choices that no longer stand changes nothing and the code still works; success signs out, keeps the seat cookies and lands on `/` with the banner; a signed-out browser is sent to sign in; the confirmation's query count does not grow with seats or finished games; the native-page and route-table specs pass. Also: a signed-out `POST` is sent to sign in, never a 500; `choice=x` or an array is no choice and an unknown id is not carried into the address; the code page redirects with no live code and for the only admin; each rate limit and the daily cap answer too many tries; with no mail server, "Get a code" and "Ask the person who runs it for the code."; `no-store` and the no-cache tag on both pages and their 422s; both `POST`s refuse a forged request.
**Satisfies:** AC-5.1, AC-5.2, AC-5.3, AC-5.4, AC-5.5, AC-5.6, AC-5.7, AC-5.8, AC-5.9, AC-7.1
**Depends on:** Wave 10
**Wave:** 11

## Wave 12: Races and the browser

### Task T13: Requests that meet

**Files:** modify `spec/requests/account_deletion_races_spec.rb`, and whatever a failing case names.
**Interfaces:** consumes T12's routes; produces nothing.
**Test cases:** each through a request with the query cache on, and the other action commits after the controller's own checks and before `run!`'s transaction: the same code sent twice, the deletion landing before the code check and again before `run!` (both answer signed out); the candidate releases, is reissued or deletes their account (refused, and the redrawn page no longer offers that power); a new running game (refused); a finished game reopened (refused); a chosen game ending (the choice is ignored and the deletion succeeds); the other admin going (refused as the only admin); a code asked for as the account goes (signed out, no mail). None answers 500.
**Implements:** FR-3 | **Satisfies:** AC-5.9
**Depends on:** T12
**Wave:** 12

### Task T14: In the browser

**Files:** create `spec/system/account_deletion_spec.rb`, `spec/system/account_deletion_media_spec.rb`.
**Interfaces:** consumes T12's routes; produces nothing.
**Implements:** FR-1
**Test cases:** the media spec pictures every state: a player, a host with a running game, a host with no candidate, the only admin, the code page with and without mail, a refusal and the goodbye. At 360 wide, the whole flow by taps: choose, ask, type the code, delete, land signed out; each choice is at least the tap size and no page scrolls sideways; with none chosen the page says so; Back after deleting shows no account page.
**Satisfies:** AC-5.2, AC-5.8
**Depends on:** T12
**Wave:** 12

## Wave 13: Documents and verification

### Task T15: Documents, and retire this folder

**Files:** modify `docs/behavior/{access,secrecy,native-shells,live-updates}.md`, the comment in `app/javascript/application.js`, `README.md`, `CHANGELOG.md`; delete `docs/specs/419-delete-account/`.
**Interfaces:** consumes the behavior built; produces nothing.
**Test cases:** `spec/docs` passes: pointers, retired specs, YARD coverage.
**Notes:** access.md gains the page, the code and its limits, and why a passkey does not prove it (a signed-in session can add one, and deletion is the one thing signing in by email cannot undo). access.md also adds the routes to "Pages and URLs" and the codes to "What goes"; secrecy.md's rule on where a game's name shows gains the confirmation. README says how a person deletes, and where the code is on a server with no mail: the log gives an account number, so it says how the operator matches it to the person asking. Every lasting rule in this spec is in a system document before the folder goes.
**Implements:** FR-1 | **Satisfies:** AC-5.4
**Depends on:** Waves 11, 12
**Wave:** 13

### Task T16: Verification

**Files:** none of its own.
**Interfaces:** consumes everything; produces nothing.
**Test cases:** every spec this plan names passes, and CI runs the whole suite.
**Implements:** FR-1, FR-3
Targeted specs for every file touched, the scans and boundaries, `spec/docs`, the style and word specs, the two system specs; `bin/rubocop`. Pictures of every state to the coordinator, then the implementation review (Opus, read-only). Push, draft pull request (`Closes #419`, with the guide note and the native shells' bundled rules to refresh), `bin/pr-media`, CI runs the full suite. The description lists what `mobile/` must refresh, what an installed shell shows until then, and the text of the Issue for it.
**Depends on:** all
**Wave:** 13
