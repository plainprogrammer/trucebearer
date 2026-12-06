# Spec: Let a person name and rename their passkeys (#256)

Status: draft for Gate A. One product call is pending (section 1).

A passkey today gets a fixed label when it is added, "Added 30 Nov 2026" (`docs/behavior/access.md`, "Passkeys"). The account page lists it with the last use. With two passkeys added on one day the rows read alike, and removal (`access.md`, "A lost passkey is recovered by email") is the moment a person most needs to tell them apart. This feature lets the account's owner name each passkey and rename it later.

## The behavior

### 1. Where naming happens — PENDING (product call)

A passkey is renamed on the account page. Each row in the Passkeys list gets a "Rename" link beside "Remove". It opens a page with one text field, the current label in it, "Save name" and "Back". Saving redirects to the account page (status 303). The page is a plain form, so it works with no JavaScript and inside a native shell.

The open question is whether a person can also give a name while adding. Options:

- **A. The account page only (recommended).** "Add a passkey" is not touched: the browser's ceremony runs on one tap, as it does now, and the person lands on the account page, where the new row sits with its "Rename" link. Reasons: the add page is also where a brand-new account is sent (`access.md`, "Accounts and signing in"), and a naming field there asks a new person a question before they have a passkey; the ceremony's JSON endpoints and the Stimulus controller stay as they are, so the one-step rule and every registration spec hold unchanged; and a person usually knows a good name only after the passkey exists ("the one that synced to my iPad").
- **B. Both, naming before the ceremony.** An optional "Name (optional)" field on the add page, posted with the ceremony's last request and cleaned and limited as below. Cost: a change to `passkey_controller.js` and to `PasskeysController#create`, a field a new account sees, and more states (the name is kept if the ceremony is refused, cut if too long, dropped if the browser cannot make a passkey).
- **C. Both, naming just after it succeeds.** The ceremony's success answer sends the person to the new passkey's rename page (`{"redirect":"/account/passkeys/<id>/rename"}` instead of `/account`), with "Back" leading on to the account page, so naming is a second, skippable step. Cost: it changes the response that "What must not change" pins and the one-step feel of adding (a person who does not want to name has an extra tap), and a new account sent to the add page meets a second sheet.

The rest of this spec holds under all three options; B or C would add one request-spec group and one system-spec step to the tests, and C would change the redirect named in the registration specs.

### 2. The default label — settled: it stays "Added <date>"

A passkey with no name given, or whose name is cleared, is labelled "Added <date>" with the date of its creation in the table's zone, as now. No name is suggested from the authenticator.

Reason: the only thing that could be suggested is the authenticator model, which is identified by its AAGUID, and the app asks for no attestation (`Passkey.registration_options`, `attestation: "none"`). With "none" a platform may replace the AAGUID with zeros before the app sees it (WebAuthn, "Attestation Conveyance Preference"), so it cannot be relied on, and the webauthn gem itself treats an all-zero AAGUID as absent (`AuthenticatorData#aaguid` returns nil). Even where it is present, a model name needs a table of AAGUIDs that someone must keep current, and asking for "direct" attestation to get more would change what the app collects from every person for a nicety. So the name a person gives is the only name.

The label stays one stored text in the existing `label` column, with no new column. A clear field stores the default text computed again from `created_at`. This keeps old rows and old code valid (every existing label is already a legal label) and needs no backfill. A default is computed in the table's zone as it is configured then, so after an operator changes that zone a restored label can differ by a day near midnight from the original, and a default-labelled passkey created near midnight can then count as named (below) and show two dates; accepted, since the zone is a deployment setting that does not change in practice.

**The mechanism** (`normalizes` cannot do this alone: it never sees the record, skips nil, and runs after the type cast, so a hash or array assigned to the attribute is already a string). The controller cleans the typed value with `CleanName.call(params[:name])`, which is where a non-string becomes no name, as `AccountsController#update` does, and refuses a cleaned value over the limit before assigning. The model cleans `label` with `normalizes` (the same `CleanName`), and a `before_validation` pins the time (`self.created_at ||= Time.current`) and fills a nil label with the default computed from it, so the label's date and `created_at` can never fall on different days, and a passkey made without a name and a cleared name take one path. `Passkey.register!` keeps its signature and result but stops passing a label, so the callback supplies it; `Passkey.new_label` becomes one default-label method that takes a time. The plan confirms that Rails leaves a preset `created_at` alone on insert.

**The added date stays visible.** A label that a person typed replaces "Added <date>", which would drop the one fact that helps spot an unfamiliar passkey. A passkey whose label is not the default shows "Added <date>" in the list row and the removal confirmation. A passkey with the default label does not repeat it. `Passkey#named?` says which: the label differs from the default computed for its `created_at`. It compares against the computed default and never matches the text "Added ...", so a person (or a stolen session) who types a false "Added" date cannot hide the real one. The row reads "Work laptop. Added 30 Nov 2026. Last used 2 Dec 2026." (or "Not used yet."); the confirmation reads "Work laptop. Added 30 Nov 2026. After this the passkey no longer signs anyone in…". An unnamed passkey's row and confirmation read exactly as they do today.

### 3. Cleaning and the limit — settled: the same code as the game name and display name

- The typed value goes through `CleanName` (`games-and-joining.md`, "The game name"), the one place the cleaning steps live, so the three names never drift. A value with no visible character, one that is not a string (an array or hash from a hand-made request) and an empty field are no name, and mean "back to the default".
- The limit is `CleanName::LIMIT`, 40 characters, counted after cleaning, in code points. A longer name is refused with status 422, the rename page drawn again with "Keep the name to 40 characters or fewer." in a `role=alert` paragraph, the typed value cut to 40 in the field (as the account name does, so a huge post is not echoed), and nothing stored. It is never cut silently. The field carries `maxlength="40"` as a convenience only.
- The model holds the rule too: `Passkey` cleans `label` whenever it is assigned and validates the length, and a database check says a stored label is 1 to 40 characters (the way `games_name_is_none_or_1_to_40` does), so no path stores an empty or over-long one. The default label counts too, and is at most 17 characters.
- The label is drawn as text and nowhere as markup: only `<%= %>` and the `tag` helpers, never `raw`, `html_safe`, `sanitize`, `simple_format` or `safe_join`, and it is never put in a link or an attribute except the field's own `value` and the `aria-label` text of the row's own links (which Rails escapes; the account page's "Remove" already does this, and the rule is recorded with the passkey's own rules). The existing scan of the account views gains the rename view.
- It is not filtered for words, and is not hidden from Rails' request log (a name is not a secret), as for the game name.

### 4. Uniqueness — settled: two passkeys of one account may share a name

No uniqueness rule, and no index. Reasons: the default itself collides (two passkeys added on one day are both "Added 30 Nov 2026", which is the case that started this), so a rule could not cover every label; a rule adds a failure state, a message and a race for what is only a hint to the owner; and the list already breaks a tie with the last use, which stays. The identifier that matters, the credential id, is unique already and is never shown. Two rows with one label get one accessible name for their links ("Rename the passkey: Added 30 Nov 2026"), as "Remove" already does today; accepted, since a row's place in the list and its last use still tell them apart.

### 5. Where the name shows — settled: the owner's account page, the rename page and the removal confirmation

The label shows in four places and nowhere else:

1. The account page's Passkeys list, as now, with "Last used <date>" or "Not used yet".
2. The "Rename" and "Remove" links' accessible names ("Rename the passkey: <label>", "Remove the passkey: <label>").
3. The rename page (in the field).
4. The removal confirmation, as in section 2 ("<label>. After this the passkey no longer signs anyone in…", with the added date after a given name). This is the sentence a person reads before the lost-phone removal, so a named passkey is named there.

It never shows in the header, a page title, a heading, a flash, an email, a stream message, a game page, the sign-in page, the seat page, `RulesEngine` or any log line the app itself writes. It is visible to the account's owner only, like the display name: another signed-in account asking for a passkey that is not its own gets the ordinary 404 for the rename page and for the save, as for removal, and a signed-out browser is sent to sign in. The secrecy table (`spec/support/secrecy_routes.rb`) lists both new routes as showing nothing about a game.

### 6. A native shell that is not offered passkeys — settled: yes, it lists, renames and removes

A shell on an instance that names no app for its platform keeps the existing passkeys listed. They now carry "Rename" and "Remove", and the rename page and its save work as in a browser. Reason: renaming is a plain form and needs no ceremony, exactly the reason removal already stays available (`native-shells.md`, "Passkeys in a shell"); hiding it would leave a person with labels they cannot fix on the device they hold. `passkeys_offered?` is not read by the rename page, and the passkey endpoints and the offer are unchanged. The rename page is a sheet in the native rules (a single form), with a rule pattern in `config/native/path-configuration.v1.json` and a line in `spec/support/native_pages.rb`; the suite fails without them.

## Routes

| Route | Method | Purpose |
|---|---|---|
| `/account/passkeys/<id>/rename` | GET | The rename page: the form with the current label. Signed-in owner only |
| `/account/passkeys/<id>` | PATCH | Sets the label from the `name` field, or restores the default. Signed-in owner only; 303 to `/account`, or 422 |

Both use `Current.account.passkeys.find(params[:id])`, as removal does, so an id that is not the account's own is a 404 and the controller never reads an `account_id` or any other attribute from the request: only `name` is permitted. The `id` constraint is `\d+`, as for the existing routes.

Both pages send `Cache-Control: no-store` (the controller's `no_store`) and the rename view carries `turbo-cache-control: no-cache`, as the removal page does, so a cached sheet never shows a stale label. Renaming does not end other sessions, unlike removal: it changes nothing about who can sign in. One more accepted risk goes beside the two in `access.md`: a stolen session can rename passkeys so the owner removes the wrong one; the shown added date and last use, and email sign-in, are the way back. It does not touch the sign count, the last use, the public key or the credential id. Like the display-name form, it has no rate limit of its own beyond being signed-in only.

## What must not change

- Adding a passkey is one step; `Passkey.register!`, the ceremony endpoints, their responses (`{"redirect":"/account"}` and the generic 422 refusal), the cap of 10, and the add page are as they are (under option A).
- A new passkey's label is "Added <date>" in the table's zone.
- Removal still shows a confirmation, deletes only on DELETE, and ends the account's other sessions; its confirmation names the passkey by its current label.
- The display-name form and the cleaning steps and limit in `CleanName` are not changed (they stay in one place); only the comments that list its users gain the passkey.
- A passkey that is untouched displays exactly as before (apart from the zone-change case accepted in section 2).
- No game page, header or title shows a passkey label, and the order-secrecy sweeps stay green with two routes added.
- Account `webauthn_id`, credential id and public key never reach a page.

## Documents to change when it ships

`access.md` "Passkeys" (the label is the owner's name or the default, cleaned like a name, 1 to 40 characters, duplicates allowed, renamed on its own page, drawn as text, with the `aria-label` exception), the line in "Accounts and signing in" that says an account's name and a game's share the code (it is now three), the routes table (the two new rows, and the `/account` row's mention of the passkeys), "A lost passkey is recovered by email" (the confirmation names the passkey by its name; the third accepted risk) and `native-shells.md` "Passkeys in a shell" ("Rename" with "Remove"). `games-and-joining.md` "The game name" says the account's own name uses `CleanName` too; it gains the passkey's, in one clause, and so does the comment at the top of `app/models/clean_name.rb`. `docs/design-system.md` has no entry for the account passkey list, and the list adds no component (a link of the existing secondary button), so it is expected to need no change; this is rechecked when the PR is written. Entry under "Unreleased" in `CHANGELOG.md`. This folder is deleted in the same PR.

## Tests that prove it

Model (`spec/models/passkey_label_spec.rb`):
- A passkey made without a name gets "Added <date>" for its `created_at` in the table's zone.
- Assigning a label cleans it with `CleanName`; a blank or invisible-only label, or none, gives the default (a non-string is a request-spec case: the controller turns it into no name); 40 characters is valid and 41 is not; `named?` is false for the default and true for any other label; `Passkey` and `CleanName` use one limit (a spec compares the constants).
- The database check refuses 0 and 41 characters written past validation.
- Two passkeys of one account may hold one label.

Request (`spec/requests/passkey_rename_spec.rb`, plus additions to the existing removal, registration and native-offer specs):
- GET rename page: the field holds the current label, has `maxlength="40"`, a label and a hint; the form PATCHes to the passkey; "Back" leads to `/account`.
- PATCH sets the name, 303 to `/account`; the list then shows it; clearing the field, a blank and an invisible-only value, and a hash or array restore the default; cleaning matches the game name's ("  Work\tlaptop  " becomes "Work laptop"); exactly 40 is accepted after cleaning; 41 is 422 with the one message, the value cut to 40, and nothing stored.
- Markup typed into a name is drawn as text on the account page, the rename page and the removal confirmation, and the account views carry no markup-trusting helper.
- Only the owner: another account's passkey and a missing id are 404 for GET and PATCH and change nothing; a signed-out browser is redirected to `/sign-in` and changes nothing; extra parameters (`account_id`, `external_id`, `sign_count`, `label`) change nothing.
- Renaming one passkey leaves its sibling, the sign count, the last use and every session alone.
- The removal confirmation and the account page's "Remove" link name the passkey by its name.
- Registration still stores the default label and a second passkey the same day is allowed.
- A shell not offered passkeys sees "Rename" and "Remove" on listed passkeys, the rename page and save work there, and "Add a passkey" is still replaced by the sentence.
- The rename page carries `Cache-Control: no-store` and the `turbo-cache-control: no-cache` meta; the 422 page keeps the form's PATCH target to the same passkey and a `role=alert` paragraph.
- A named passkey shows "Added <date>" in the list row and the removal confirmation; a default-labelled one does not repeat it.
- `spec/models/clean_name_scan_spec.rb` also requires `app/models/passkey.rb` to call `CleanName.call` and keeps the cleaning regexes in `clean_name.rb` alone; its description says three names.
- The new routes are classified (`native_pages.rb`: rename is a sheet; `secrecy_routes.rb`), and the route checks stay green.

System (`spec/system/passkey_names_spec.rb`, at 360 pixels):
- From the account page a person taps "Rename", types a name, saves, and sees it in the list and then in the removal confirmation.
- "Rename" and "Remove" are at least 44 pixels tall; a 40-character name with no break (and a name of 40 wide characters) does not make the account page, the rename page or the removal confirmation scroll sideways.

Media (`spec/system/passkey_names_media_spec.rb`, `media: true`): screenshots of the account list with named passkeys and of the removal confirmation, and a short GIF of a rename.
