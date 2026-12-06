# Passkey names Implementation Plan (#256)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task, test first. Steps use checkbox (`- [ ]`) syntax.

**Goal:** The owner of an account can rename each passkey from the account page; a cleared name restores "Added <date>".

**Architecture:** The existing `passkeys.label` column stays the one stored text. The model cleans it with `CleanName`, fills the default when it is nil, and a database check bounds it to 1 to 40 characters. `PasskeysController` gains `rename` (GET, a sheet) and `update` (PATCH), found through `Current.account.passkeys` as `remove` and `destroy` are. The ceremony endpoints and the add page are untouched.

**Tech Stack:** Rails 8.1, ERB, RSpec (model, request, system), no new gem.

**Spec:** `web/docs/specs/256-passkey-names/spec.md` (read it first; section numbers below refer to it).

## Global Constraints

- The limit is `CleanName::LIMIT` (40), counted after cleaning, in code points; a longer name is refused with 422 and "Keep the name to 40 characters or fewer.", the typed value cut to 40 in the field, nothing stored. Never cut silently.
- The default label is "Added <d Mon YYYY>" (for example "Added 30 Nov 2026") in the table's zone (`table_zone`), at most 17 characters.
- Label text is drawn only with `<%= %>` and `tag` helpers (no `raw`, `html_safe`, `sanitize`, `simple_format`, `safe_join`); it appears in no attribute but the field's `value` and the `aria-label` of the row's own links.
- Only the account's own passkeys: `Current.account.passkeys.find(params[:id])`; another account's id is 404; the controller reads `params[:name]` and nothing else.
- Rename does not end other sessions, and does not touch sign count, last use, public key or credential id.
- "Trucebearer" is one word; no text copied from a rulebook; code comments point at a document heading or give the reason, and never cite a spec number. `spec/docs/doc_pointers_spec.rb` counts only `#` headings: the passkey rules in `access.md` are bullets under `## Accounts and signing in`, so a comment about them points at `(docs/behavior/access.md, "Accounts and signing in")`; `native-shells.md` "Passkeys in a shell" and `games-and-joining.md` "The game name" are real headings.
- One git operation per shell call; each commit message ends with the line `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
- Targeted spec runs are free. Ask the coordinator for a slot before the one full `bundle exec rspec`.

## Review Focus

Failure modes the spec implies that no single task's main tests name; each has a test in the task that owns the code.

1. A name of only invisible or filler characters, or only joiners, submitted to PATCH: must become the default, never a 500 or an empty stored label (Task 2).
2. A PATCH with no `name` parameter at all: behaves as a cleared field (restores the default), as the account name form does; pinned so it is deliberate (Task 2).
3. A passkey created just before midnight in the table's zone: the label's date and `created_at` fall on the same day, so `named?` is false (Task 1, `travel_to`).
4. A passkey removed in another tab, then renamed: 404 with nothing changed (Task 2).
5. 40 unbroken wide characters (and 40 letters with no break) on the account page, the rename page and the removal confirmation at 360 pixels: no sideways scroll (Task 5).

## File Structure

- `app/models/passkey.rb` — default label, cleaning, validation, `named?`, `register!` stops passing a label.
- `db/migrate/20261206190000_add_label_check_to_passkeys.rb`, `db/schema.rb` — the 1 to 40 check.
- `app/controllers/passkeys_controller.rb` — `rename`, `update`.
- `app/views/passkeys/rename.html.erb` (new), `app/views/passkeys/remove.html.erb`, `app/views/accounts/show.html.erb` — the page, the confirmation, the list row.
- `config/routes.rb`, `config/native/path-configuration.v1.json`, `spec/support/native_pages.rb`, `spec/support/secrecy_routes.rb` — the two routes and their classification.
- Specs: `spec/models/passkey_label_spec.rb`, `spec/requests/passkey_rename_spec.rb` (new); additions to `passkey_registration_spec.rb`, `passkey_removal_spec.rb`, `passkey_offer_in_shell_spec.rb`, `account_name_spec.rb`, `spec/models/clean_name_scan_spec.rb`; `spec/system/passkey_names_spec.rb`, `spec/system/passkey_names_media_spec.rb` (new).
- Documents: `docs/behavior/access.md`, `native-shells.md`, `games-and-joining.md`, the comment atop `app/models/clean_name.rb`, `CHANGELOG.md`.

---

### Task 1: The model — default label, cleaning, the check, `named?`

**Files:**
- Create: `spec/models/passkey_label_spec.rb`, `db/migrate/20261206190000_add_label_check_to_passkeys.rb`
- Modify: `app/models/passkey.rb`, `db/schema.rb` (by running the migration), `spec/models/clean_name_scan_spec.rb`, comment atop `app/models/clean_name.rb`

**Interfaces:**
- Produces: `Passkey.day_text(time) -> String` ("30 Nov 2026", in `table_zone`); `Passkey.default_label(time) -> String` ("Added 30 Nov 2026"); `Passkey#added_text -> String` (`day_text(created_at)`); `Passkey#default_label -> String`; `Passkey#named? -> Boolean` (label differs from `default_label`). `Passkey.new_label` is removed. `Passkey::LABEL_LIMIT = CleanName::LIMIT`.

- [ ] **Step 1: Write the failing model spec** in `spec/models/passkey_label_spec.rb`; it includes `ActiveSupport::Testing::TimeHelpers` itself (`rails_helper` includes it for request specs only) and uses block-form `travel_to`. Use `make_account` and `account.passkeys.create!(external_id: ..., public_key: "k")` with no label. Tests, by name:
  - "gives a passkey made without a label 'Added <date>' for its created_at in the table's zone": `travel_to Time.utc(2026, 11, 30, 12)`, expect `passkey.label == "Added 30 Nov 2026"` and `named?` false.
  - "keeps the label's day and created_at's day the same across midnight in the table's zone" (Review Focus 3): set `ENV["TRUCEBEARER_TIME_ZONE"] = "America/New_York"` by hand and restore it in an `ensure` (`with_env` restores only the sign-in variables, so it would leak the zone into later examples; see `spec/helpers/step_ins_helper_spec.rb`). Build a passkey and call `valid?` inside `travel_to` 04:59:59 UTC on 1 Dec 2026 (23:59:59 on 30 Nov in New York); then, inside `travel_to` 05:00:01 UTC, `save!`. Expect `created_at` to be the first instant (this proves the pin, and that Rails leaves a preset `created_at` alone on insert), the label "Added 30 Nov 2026", and `named?` false.
  - "cleans an assigned label with CleanName": `"  Work\tlaptop ​"` stores "Work laptop"; `named?` true.
  - "gives the default for a blank or invisible-only label": `""`, `"   "`, `"​‍"`, `nil` each store the default.
  - "accepts 40 characters and refuses 41": `build` with `"é" * 40` valid; `"é" * 41` invalid with an error on `:label`.
  - "uses the one limit": `expect(Passkey::LABEL_LIMIT).to eq(CleanName::LIMIT)`.
  - "has the database refuse 0 and 41 characters": raw SQL as `spec/models/game_name_spec.rb` does (`Passkey.connection.execute("UPDATE passkeys SET label = '' WHERE id = ...")`, because `update_column` runs the normalizer, turns `""` into nil and would hit the NOT NULL instead of the check), each raising `ActiveRecord::CheckViolation`.
  - "may hold one label on two passkeys of one account": two creates with label "iPhone" both persist (a pin: it passes before the change, since no uniqueness rule exists).
  - "says named? only for a label other than the default": the typed text "Added 30 Nov 2026" on a passkey created on 1 Dec is named; the default is not.
  Extend `spec/models/clean_name_scan_spec.rb`: the "has Game and Account call it" example also expects `app/models/passkey.rb` to include `CleanName.call`, its description says "Game, Account and Passkey", and the file's top comment says three names instead of two.
- [ ] **Step 2: Run it** — `bundle exec rspec spec/models/passkey_label_spec.rb spec/models/clean_name_scan_spec.rb` — expect failures (no default fill, no `named?`, no check).
- [ ] **Step 3: Write the migration** `AddLabelCheckToPasskeys` (`[8.1]`): `add_check_constraint :passkeys, "length(label) BETWEEN 1 AND 40", name: "passkeys_label_is_1_to_40"`, with the one-line class comment style of `AddNameToGames`. Run `bin/rails db:migrate` and `RAILS_ENV=test bin/rails db:migrate`; confirm `db/schema.rb` changed only by the check and the schema version line.
- [ ] **Step 4: Implement in `app/models/passkey.rb`:** `LABEL_LIMIT`; `normalizes :label, with: ->(value) { CleanName.call(value) }`; `validates :label, length: { maximum: LABEL_LIMIT }`; `before_validation` that sets `self.created_at ||= Time.current` and, when `label` is nil, `self.label = self.class.default_label(created_at)` (a comment says why the time is pinned: the label's day and `created_at` must agree). Replace `new_label` with `day_text` and `default_label` (use `ApplicationController.helpers.table_zone` and `strftime("%-d %b %Y")` as `new_label` did). In `register!` drop `label:` from `create!`. Update the comment atop `clean_name.rb` to list the passkey's label with the account's and the game's, and point at `(docs/behavior/access.md, "Accounts and signing in")`.
- [ ] **Step 5: Run** the two spec files, `spec/requests/passkey_registration_spec.rb` and `spec/docs/doc_pointers_spec.rb` — expect PASS (the default label is unchanged).
- [ ] **Step 6: Commit** — "Give a passkey a cleaned label with a default and a database check".

### Task 2: The rename page and the save

**Files:**
- Create: `app/views/passkeys/rename.html.erb`, `spec/requests/passkey_rename_spec.rb`
- Modify: `config/routes.rb`, `app/controllers/passkeys_controller.rb` (and its top comment: adding, listing, renaming and removing), `config/native/path-configuration.v1.json`, `spec/support/native_pages.rb`, `spec/requests/native_rules_routes_spec.rb` (the pinned sheet count, 13 to 14), `spec/support/secrecy_routes.rb`, `spec/requests/account_name_spec.rb` (the view scan list), `spec/requests/sign_in_forgery_spec.rb`

**Interfaces:**
- Consumes: `Passkey#label`, `Passkey::LABEL_LIMIT`, `CleanName.call` (Task 1).
- Produces: routes `rename_account_passkey` = `GET /account/passkeys/:id/rename`, and `PATCH /account/passkeys/:id` (same helper as DELETE, `account_passkey`); `PasskeysController#rename`, `#update`.

- [ ] **Step 1: Write the failing request spec** `spec/requests/passkey_rename_spec.rb`, modelled on `passkey_removal_spec.rb` (`make_account`, `sign_in_session`, `register_passkey`, `redirect_path`). Tests, by name:
  - "shows the form with the current label": field `input[name=name]` has `value` equal to the label, `maxlength="40"`, a `label[for]` and a hint mentioning 40 characters; the form's action is `/account/passkeys/<id>` with method patch; a "Back" link to `/account`; the page has `turbo-cache-control` `no-cache` and the response `Cache-Control` includes `no-store`.
  - "sets the name, redirects to the account page with 303, and the list shows it".
  - "cleans like a game's name": `"  Work\tlaptop  "` stores "Work laptop".
  - "restores the default for an empty field, whitespace, invisible-only (`"​"`, `"‍‍"`), an array and a hash, and for no name parameter at all" — each stores `Passkey.default_label(passkey.created_at)` and answers 303 (Review Focus 1 and 2).
  - "accepts exactly 40 characters after cleaning".
  - "refuses 41 with 422, one message, the value cut to 40, the form still patching the same passkey, and stores nothing": the page has exactly one `[role=alert]` with "Keep the name to 40 characters or fewer.".
  - "draws markup as text": name `<script>alert(1)</script>` is escaped in the account page, the rename field and the removal confirmation, and `main script` is absent.
  - "changes only the label": sign count, `last_used_at`, `public_key`, `external_id`, `account_id`, a sibling passkey and every session row are the same afterwards; extra parameters `account_id`, `external_id`, `sign_count`, `label` are ignored.
  - "is a 404, changing nothing, for another account's passkey, id 0 and an unknown id, for GET and PATCH", and "is a 404 for a passkey removed in another session" (Review Focus 4).
  - "sends a signed-out browser to /sign-in for GET and PATCH and changes nothing".
  - "allows two passkeys of one account to share a name".
  - "shows the name only where the spec says" (`account_name_spec.rb` is the model): set the label with `passkey.update!(label: "Work laptop")` first, then stub `Rails.logger.info` and `.warn` as `account_name_spec.rb` does (lines 96-121) and only GET `/account/passkeys/<id>/rename`, `/account`, `/` and `/account/passkeys/<id>/remove`: no response's `<title>`, `h1` or header, and no captured log line, contains it. The PATCH is not covered by the log check, because Rails logs a request's parameters and `name` is deliberately not in `config/initializers/filter_parameter_logging.rb` (a name is not a secret); never add it there.
  In `sign_in_forgery_spec.rb` add: "refuses the rename without a token and accepts it with one" (`refused_without_token(browser, :patch, "/account/passkeys/<id>", params: { name: "x" })`, then the same with `csrf_header(browser, "/account")`); it goes inside the `describe "the passkey routes"` block, where `csrf_header` is defined.
  Add `app/views/passkeys/rename.html.erb` to the view list in `account_name_spec.rb`'s markup-helper scan.
- [ ] **Step 2: Run** `bundle exec rspec spec/requests/passkey_rename_spec.rb` — expect failures (no route).
- [ ] **Step 3: Routes and classification.** In `config/routes.rb` add `get "passkeys/:id/rename", to: "passkeys#rename", as: :rename_account_passkey, constraints: { id: /\d+/ }` and `patch "passkeys/:id", to: "passkeys#update", constraints: { id: /\d+/ }` beside the existing two. In the path configuration change the remove pattern to `"^/account/passkeys/[^/]+/(remove|rename)/?(\\?.*)?$"`. In `spec/support/native_pages.rb` add `"GET /account/passkeys/:id/rename" => :sheet`, and change the count in `native_rules_routes_spec.rb` ("marks the sheets the shell's rules name, and no more") from 13 to 14. In `spec/support/secrecy_routes.rb` add `"GET /account/passkeys/:id/rename"` (shows `:none`, `sweep: ->(_c) { "/account/passkeys/1/rename" }`, why: the owner's own passkey; anything else is a 404 or a redirect to sign in) and `"PATCH /account/passkeys/:id"` (shows `:none`, why: sets the label of the signed-in account's own passkey, never ends a session).
- [ ] **Step 4: Controller and view.** `find_passkey` also runs for `rename` and `update`. `rename` sets `@name = @passkey.label`. `update` follows `AccountsController#update`: `name = CleanName.call(params[:name])`; if `name && name.length > CleanName::LIMIT` set `@name = name.first(CleanName::LIMIT)` and `@name_error` with the account page's sentence and `render :rename, status: :unprocessable_content`; otherwise `@passkey.update!(label: name)` (nil restores the default through the model) and `redirect_to account_path, status: :see_other`. The view (`stack` layout like the account page's name form; title "Rename a passkey"; `turbo-cache-control` no-cache meta; h1 "Rename this passkey"; `form_with url: account_passkey_path(@passkey), method: :patch`; a labelled "Name" field with `maxlength`, `autocomplete="off"`, `aria-describedby` hint "Up to 40 characters. Only you see it. Leave it empty to go back to \"Added <date>\"." where the date is `@passkey.added_text`; the alert paragraph when `@name_error`; "Save name" `button`; "Back" link `button button--secondary` to `account_path`).
- [ ] **Step 5: Run** the new spec, `spec/requests/native_rules_routes_spec.rb`, the secrecy route specs (`bundle exec rspec spec/requests -e secrecy` is not enough: run the files that read `secrecy_routes.rb`, found with `grep -l secrecy_routes spec -r`), `spec/requests/account_name_spec.rb`, `spec/requests/sign_in_forgery_spec.rb` and `spec/docs/doc_pointers_spec.rb` — expect PASS.
- [ ] **Step 6: Commit** — "Add the rename page and save for a passkey".

### Task 3: The list row and the removal confirmation

**Files:**
- Modify: `app/views/accounts/show.html.erb`, `app/views/passkeys/remove.html.erb`, `spec/requests/passkey_removal_spec.rb`, `spec/requests/passkey_registration_spec.rb`, `spec/requests/passkey_rename_spec.rb`

**Interfaces:**
- Consumes: `Passkey#named?`, `Passkey#added_text` (Task 1), `rename_account_passkey_path` (Task 2).
- Dates in the tests: fix the clock with `travel_to Time.utc(2026, 11, 30, 12)` around `register_passkey` and the page request (as `passkey_registration_spec.rb` does), or assert against `passkey.added_text`.

- [ ] **Step 1: Write the failing tests.** In `passkey_rename_spec.rb`: "shows a named passkey's row as 'Work laptop. Added 30 Nov 2026. Last used …' (or 'Not used yet.')" and "an unnamed passkey's row is as before, with no second 'Added'" (compare text); "has Rename and Remove links in the row named for the passkey" (`aria-label` "Rename the passkey: Work laptop" and "Remove the passkey: Work laptop", hrefs `/account/passkeys/<id>/rename` and `/remove`). In `passkey_removal_spec.rb`: "names the passkey by its name, with its added date, in the confirmation" (`Work laptop. Added <date>. After this the passkey no longer signs anyone in`) and "an unnamed passkey's confirmation reads as before". In `passkey_registration_spec.rb`: "allows a second passkey the same day, both labelled with the day" (expect two `Added` rows, neither named).
- [ ] **Step 2: Run** those three files — expect the row, Rename-link and named-confirmation examples to fail. These pass already and are pins: the unnamed row, the unnamed confirmation, the "Remove" `aria-label` and the second-passkey registration example.
- [ ] **Step 3: Edit the views.** Row: after the label and its full stop, `Added <added_text>.` only when `passkey.named?`, then the existing last-use sentence; add a `Rename` link (`button button--secondary`, `aria-label` "Rename the passkey: <label>") before "Remove". Confirmation: the paragraph starts `<label>.`, then ` Added <added_text>.` only when named, then the existing sentence unchanged.
- [ ] **Step 4: Run** `bundle exec rspec spec/requests/passkey_rename_spec.rb spec/requests/passkey_removal_spec.rb spec/requests/passkey_registration_spec.rb spec/requests/account_name_spec.rb spec/requests/host_accounts_spec.rb` — expect PASS.
- [ ] **Step 5: Commit** — "Show Rename in the passkey list and name the passkey when removing it".

### Task 4: A shell not offered passkeys

**Files:**
- Modify: `spec/requests/passkey_offer_in_shell_spec.rb`

- [ ] **Step 1: Write the test** "lists, renames and removes existing passkeys in a shell that is not offered them": on an instance with no app named, for `NativeAgents::IOS` and the Android agent used in that file, `register_passkey` for the account, `GET /account` shows "Rename" and "Remove" links for it, no "Add a passkey" link and the one sentence; `GET /account/passkeys/<id>/rename` is 200 with no passkey control (`control?` false); `PATCH` sets the label. Expect it to pass without code change (the rename page does not read `passkeys_offered?`); if it fails, fix the view, not the test.
- [ ] **Step 2: Run** `bundle exec rspec spec/requests/passkey_offer_in_shell_spec.rb` — expect PASS.
- [ ] **Step 3: Commit** — "Prove a shell not offered passkeys can still rename them".

### Task 5: System specs and media

**Files:**
- Create: `spec/system/passkey_names_spec.rb`, `spec/system/passkey_names_media_spec.rb`

- [ ] **Step 1: Write the system spec** (`type: :system`, 360-pixel `with_viewport`, `sign_in_browser(account)`, passkeys made with `account.passkeys.create!(external_id:, public_key:)`; copy the geometry helpers of `host_accounts_screens_spec.rb`). Tests: "renames a passkey from the account page and shows the name in the list and the removal confirmation" (click "Rename" → fill "Name" → "Save name" → list shows it → "Remove" → confirmation shows it); "keeps Rename and Remove at least 44 pixels tall and wide"; "does not scroll sideways with a 40-character name that has no break, or 40 wide characters, on the account page, the rename page and the removal confirmation" (Review Focus 5). If a page does scroll, fix it with `overflow-wrap: anywhere` on the row's text in `app/assets/stylesheets/components.css` (as the other rows do) and name the rule in the commit.
- [ ] **Step 2: Write the media spec** by copying `pr_media_example_spec.rb` (`media: true`): screenshots "passkey-list-named" (two named passkeys and one default, signed in, `/account`) and "passkey-remove-confirmation"; a "rename" GIF with frames before, after typing and after saving, then `media.finish("rename")`.
- [ ] **Step 3: Run** `bundle exec rspec spec/system/passkey_names_spec.rb spec/system/passkey_names_media_spec.rb` (the media spec is skipped without `MEDIA=1`; run it once with `MEDIA=1` to confirm it captures) — expect PASS.
- [ ] **Step 4: Commit** — "Cover renaming a passkey at phone width and capture its media".

### Task 6: Documents and the changelog

**Files:**
- Modify: `docs/behavior/access.md`, `docs/behavior/native-shells.md`, `docs/behavior/games-and-joining.md`, `CHANGELOG.md`

- [ ] **Step 1: Fold the lasting rules in, as present-tense facts with reasons, and nothing about builds or versions.** `access.md`: the "Passkeys" paragraph (the label is the owner's name or "Added <date>", cleaned like a name by `CleanName`, 1 to 40 characters, two passkeys may share a label and why, renamed on its own page, drawn as text with the `aria-label` exception, a named passkey also shows its added date, no name is suggested from the authenticator and why); the line in "Accounts and signing in" that two names share the code (three now); the routes table (two new rows, and the `/account` row's list of what the page holds); "A lost passkey is recovered by email" (the confirmation names the passkey and shows its added date; the third accepted risk). Keep edits inside the passkey sections and that one line, since another change edits the sign-in parts of this file. `native-shells.md` "Passkeys in a shell": "Rename" with "Remove" links, both plain forms; and the list of sheets in "The served rules" gains "renaming a passkey". `games-and-joining.md` "The game name": one clause that a passkey's label uses `CleanName` too. Recheck `docs/design-system.md`: the list adds no component, so expect no change.
- [ ] **Step 2: Changelog.** Under "Unreleased" → "Added" in `CHANGELOG.md`, one entry: a person can name a passkey and rename it later from the account page (#256).
- [ ] **Step 3: Run** `bundle exec rspec spec/docs` — expect PASS (pointers lead to real headings).
- [ ] **Step 4: Commit** — "Record the passkey names rules in the system documents".

### Task 7: Review, retire the spec, ship

- [ ] **Step 0:** `mobile/path-configuration.json` bundles the shell's own copy of the rules and still names only the remove page, so a shell on its bundled copy pushes the rename page (the worst case the documents accept). The one-side rule forbids editing it here: open a plain Issue labeled `mobile` (no template exists for it) with the pattern change and its `NavigationRulesTests` row, and mention it in the PR.
- [ ] **Step 1:** Ask the coordinator for a full-suite slot; run `bundle exec rspec` once; release the slot with the SHA and result.
- [ ] **Step 2:** Fable implementation review (read-only) of the diff against the spec and the Review Focus list; handle findings.
- [ ] **Step 3:** Delete `docs/specs/256-passkey-names/` (spec and plan) in its own commit, run `bundle exec rspec spec/docs`, push, open the draft PR (body ends with the attribution line), run `bin/pr-media --only spec/system/passkey_names_media_spec.rb <PR number>`, put its Markdown in the description, wait for green CI, then mark ready and assign.
