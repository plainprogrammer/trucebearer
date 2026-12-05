# Feature 242: Serve the iOS association file, and offer passkeys to a shell only on an associated instance

**Status:** Approved
**Created:** 2026-12-04
**Branch:** `plainprogrammer/serve-the-ios-association-file-and-offer-passkey`

---

## Problem Statement

The decision in `docs/architecture.md` ("The boundary between the app and the native shells", "Association with an instance") is that passkeys work inside a native shell, and that links to the instance open the app, only when the instance serves an association file naming the app. The app serves no such file today, and it offers passkey buttons to a shell on every instance. On an instance that names no app those buttons fail with no system prompt, which leaves a person in a shell with a control that does nothing.

## Goals

- An operator can name the one iOS app the instance vouches for, with one optional setting.
- An instance that names an app serves the association file Apple requires, with no session, so passkeys and links work for that app.
- A shell is offered passkeys only on an instance that names an app for the shell's platform, and is otherwise told in one sentence where passkeys do work.
- A browser's pages are the same whether or not the setting is set.

## Non-Goals

- No Android association file, setting or check (#214). The design leaves room for it without a second way of doing the same thing.
- No change to how passkeys are made or checked, and no bridge between a page and a shell. A passkey that still fails with the association in place is a separate decision (`docs/architecture.md`, "Accounts and sign-in", "Native shells").
- No list of pages in the association: it covers every page.
- No support for self-built shells. The project documents what the setting does and does not support such builds.
- No change under `mobile/`.

## Users and Context

**Primary users:** an operator who deploys an instance and sets its environment; a person using a native shell to sign in or manage passkeys.
**Secondary users:** a person using a browser, who must see no change; the maintainer, who sets the setting on the hosted instance.
**Usage context:** the operator sets the value at deploy time. A shell asks the instance for pages as a browser does and identifies itself by its user agent. Apple's servers fetch the association file when an app is installed and about weekly afterwards, with no cookie.
**User mental model:** "passkeys work in my browser on this server" is a sentence a player understands; "association file" is not, and never reaches the screen.

## User Stories

### Story 1: An operator names the app

**As an** operator
**I want** to name the iOS app my instance vouches for in one setting
**So that** a shell built for my instance can use passkeys and open my instance's links

**Acceptance criteria:**

- [ ] **AC-1.1** Given `TRUCEBEARER_IOS_APP_ID` is set to a team ID and a bundle identifier joined by a dot, such as `ABCDE12345.app.trucebearer.ios`, When the app starts, Then it starts normally.
- [ ] **AC-1.2** Given `TRUCEBEARER_IOS_APP_ID` is unset, the empty string or only whitespace, When the app starts, Then it starts normally and treats the instance as naming no app.
- [ ] **AC-1.3** Given `TRUCEBEARER_IOS_APP_ID` is set to a value that is not a team ID and a bundle identifier in that form (for example no dot, a lower-case or short team ID, an empty bundle identifier, a space, or a value with a surrounding quote), When the app starts, Then it stops with a message that names the setting and shows the expected form, as a malformed `TRUCEBEARER_PASSKEY_ORIGIN` does.
- [ ] **AC-1.4** Given the deploy configuration, When it is rendered with the setting in the deploy machine's environment, Then the setting is among the container's plain (non-secret) environment values with surrounding whitespace removed, and When it is rendered without the setting, Then the container receives the empty string, which AC-1.2 treats as naming no app. The deploy configuration's own spec lists the setting among the optional ones.

### Story 2: The instance serves the association file

**As a** phone
**I want** to fetch the instance's association file with no session
**So that** I can verify the app and let it use the instance's passkeys and links

**Acceptance criteria:**

- [ ] **AC-2.1** Given the setting is set to `ABCDE12345.app.trucebearer.ios`, When any client requests `GET /.well-known/apple-app-site-association` with no cookie, Then the response is 200, its media type is `application/json` (a charset parameter is allowed), and its body is JSON.
- [ ] **AC-2.2** Given the setting is set to `ABCDE12345.app.trucebearer.ios`, When the file is read, Then `webcredentials.apps` is exactly `["ABCDE12345.app.trucebearer.ios"]`.
- [ ] **AC-2.3** Given the same setting, When the file is read, Then `applinks.details` holds one entry whose `appIDs` is exactly `["ABCDE12345.app.trucebearer.ios"]` and whose `components` is exactly `[{ "/": "*" }]`, so every path matches and none is excluded.
- [ ] **AC-2.4** Given the setting is set, When the file is requested at that address, Then the response is not a redirect, and When it is requested with a signed-in account's cookie, a seat cookie, a forged account cookie, no user agent, or an old browser's user agent, Then the body and status are the same, and the response sets and deletes no cookie.
- [ ] **AC-2.5** Given the setting is unset, When any client requests that address, Then the response is 404, the body is the one an unknown path gets, and the response sets and deletes no cookie.
- [ ] **AC-2.6** Given the setting is set, When a client requests `/.well-known/apple-app-site-association.json`, `/.well-known/apple-app-site-association/`, `/apple-app-site-association`, `/.well-known/assetlinks.json` or `/.well-known/security.txt`, Then each response is 404.
- [ ] **AC-2.7** Given the setting is set, When a client sends HEAD to the file's address, Then the response is 200 with the same headers and no body; and When it sends POST, PUT, PATCH or DELETE, Then no state changes and the response is 404.
- [ ] **AC-2.8** Given the setting is set, When a client sends `If-None-Match` with the tag of the last response, Then the response is 304 with no body, and every 200 response carries `Cache-Control: public, max-age=300` and a weak tag.
- [ ] **AC-2.9** Given the app's route tables (the native-page classification and the secrecy table), When the suite runs, Then the file's route is classified as not a page and as showing nothing, and the suite fails if it is not.
- [ ] **AC-2.10** Given the production configuration, When it is read, Then a request for the file over the instance's HTTPS front is neither redirected by the transport-security setting nor refused by host authorization for the instance's own host (checked by a spec on the production configuration, since the test environment cannot show it).

### Story 3: A shell on an associated instance is offered passkeys

**As a** person using a shell on an instance that names the app
**I want** the passkey buttons
**So that** I can sign in and add a passkey with the system's prompt

**Acceptance criteria:**

In this spec an **iOS shell** is a request whose user agent carries a Hotwire or Turbo Native marker and also the token `Hotwire Native iOS`. A **shell** is any request with the marker. A **passkey control** is any of: an element with the passkey controller, the passkey button, the passkey status paragraph, and any passkey endpoint address in the page.

- [ ] **AC-3.1** Given the setting is set, When an iOS shell loads `/sign-in`, Then the page holds the passkey control and no passkeys sentence.
- [ ] **AC-3.2** Given the setting is set and the person is signed in, When an iOS shell loads `/account/passkeys/new`, Then the page holds the "Add a passkey on this device" control and no passkeys sentence.
- [ ] **AC-3.3** Given the setting is set and the person is signed in, When an iOS shell loads the account page, Then the Passkeys section holds the "Add a passkey" link and no passkeys sentence.

### Story 4: A shell on an unassociated instance is told where passkeys work

**As a** person using a shell on an instance that names no app
**I want** no passkey button that fails, and a sentence telling me what to do
**So that** I am not left with a control that does nothing

**Acceptance criteria:**

- [ ] **AC-4.1** Given the setting is unset, When an iOS shell loads `/sign-in`, Then the page holds no passkey control, and holds the sentence "Passkeys work in your browser on this server, not in this app." exactly once, after the introduction and before the email form's error alert and form.
- [ ] **AC-4.2** Given the setting is unset and the person is signed in, When an iOS shell loads `/account/passkeys/new`, Then the page holds no passkey control and no "This browser can't make a passkey" line, holds the sentence exactly once, still offers "Not now", and its introduction makes no claim that a passkey can be made here.
- [ ] **AC-4.3** Given the setting is unset and the person is signed in with two passkeys, When an iOS shell loads the account page, Then both passkeys are listed with their "Remove" links, the "Add a passkey" link is absent, and the sentence appears once in the Passkeys section.
- [ ] **AC-4.4** Given the setting is unset and the person is signed in with no passkey, When an iOS shell loads the account page, Then the Passkeys section still says there is no passkey yet and that an emailed link always signs in, shows no "Add a passkey" link, and shows the sentence once.
- [ ] **AC-4.5** Given the setting is unset, When an iOS shell submits the emailed-link form and then the typed code, Then the person is signed in as in a browser.
- [ ] **AC-4.6** Given the setting is unset, When an iOS shell signs in and makes a new account with no stored return path, Then it lands on the home page and not on the add-a-passkey page; and when it has a stored return path, Then that path still wins; and when the setting is set, Then the landing is the add-a-passkey page as for a browser.
- [ ] **AC-4.7** Given any setting, When a shell whose user agent carries the Android token loads any of the three pages, Then it sees the sentence and no passkey control, because no Android setting exists.
- [ ] **AC-4.8** Given any setting, When a request carries a Hotwire or Turbo Native marker but no platform token, or `Turbo Native iOS` without `Hotwire Native iOS`, Then it is a shell that is not offered passkeys (the sentence and no passkey control).
- [ ] **AC-4.9** Given the setting is unset, When a request with a Hotwire Native user agent posts to the passkey sign-in or registration endpoints, Then the endpoints behave as they do for a browser (the app hides the offer; it does not newly block the ceremony).

### Story 5: A browser sees no change

**As a** person using a browser
**I want** the same pages whatever the instance's setting
**So that** nothing I use changes

**Acceptance criteria:**

- [ ] **AC-5.1** Given a request with a browser's user agent (including mobile Safari and Chrome), When it loads `/sign-in`, `/account/passkeys/new` and the account page with the setting set, Then each response body equals the body with the setting unset once per-request values (form tokens, the page's CSRF and CSP tags and nonces) are removed, and neither holds the passkeys sentence.
- [ ] **AC-5.2** Given a request with no user agent, When it loads the same three pages, Then it is treated as a browser.

### Story 6: The rule is documented

**As an** operator and a maintainer
**I want** the setting and the rule written down where the others are
**So that** nobody has to read the code to learn them

**Acceptance criteria:**

- [ ] **AC-6.1** Given `web/README.md`, When read, Then the setting appears beside the other settings in its table with its form, marked optional and not a secret, and the "Signing in" section says what it does, that a change reaches phones within about a week, and that on a self-hosted instance it only helps with an app the operator builds and signs themselves, with their own domain declared in it, and that the project does not support such builds.
- [ ] **AC-6.2** Given `web/docs/behavior/native-shells.md`, When read, Then it states the setting, the served file's address and shape, that it is the same for every client, the 404 when the setting is unset, the caching, the shell's passkey offer and the sentence on each of the three pages, the post-sign-up landing, and the Android rule, as present-tense facts, and its statement that the app asks nothing of the shell's user agent is corrected.
- [ ] **AC-6.3** Given the existing documents and specs that say a shell's pages equal a browser's apart from the header and the home row (`docs/design-system.md`, `docs/behavior/access.md`, and the native header request spec), When this feature ships, Then each is changed to say the passkey offer is the one further difference, and the suite stays green.
- [ ] **AC-6.4** Given the pull request that ships this feature, When it is ready, Then `web/docs/specs/242-ios-association-and-passkey-offer/` is deleted, its lasting rules are in those two documents, `CHANGELOG.md` has an "Unreleased" entry, and no code, test or document cites a spec number.

## Functional Requirements

### FR-1: One optional setting

`TRUCEBEARER_IOS_APP_ID` is the identity of the one iOS app the instance vouches for: ten upper-case letters or digits (the team ID), a dot, and a bundle identifier of letters, digits, hyphens and dots with no empty part. It is validated at boot.

**Must:**
- Treat unset, the empty string and whitespace-only as "names no app".
- Stop the app at boot, naming the setting, on any other value.
- Be the single place the instance's iOS app is named; the file and the passkey offer both read it.

**Must not:**
- Treat the value as a secret, or log it as one.
- Accept more than one app.

### FR-2: The association file

At `GET /.well-known/apple-app-site-association` the instance answers a JSON document with exactly the services below (shape checked against Apple's documentation, "Supporting associated domains", on 4 December 2026): `webcredentials` with `apps` holding the app, and `applinks` with one `details` entry holding `appIDs` with the app and `components` matching every path, query and fragment.

**Must:**
- Answer with no session and the same body for every client, whatever its user agent, including an old browser's.
- Send the media type `application/json` (Apple's pages name none; this is the type every client reads).
- Answer HEAD like GET without a body, and every other method with 404.
- Answer 404, as an ordinary missing page with no cookie, when the setting is unset.
- Cache as the path-configuration document does: `public, max-age=300`, a weak tag, 304 on a match, no `fresh_when`.
- Set and delete no cookie, and be classified as a non-page, showing nothing, in the route tables.

**Must not:**
- Redirect (Apple requires none), including from a request that arrives over the instance's own HTTPS front.
- Add a file extension or a trailing slash to the address, or answer at one.
- Answer any other `.well-known` path.
- List pages, or exclude any.
- Add an `appclips` or other service.

### FR-3: Who is offered passkeys

A request is from a shell when its user agent carries a Hotwire or Turbo Native marker, and from an iOS shell when it also carries `Hotwire Native iOS`. A shell is offered passkeys on `/sign-in`, `/account/passkeys/new` and the account page when, and only when, the instance names an app for the shell's platform. Today only iOS has a setting, so an iOS shell is offered passkeys exactly when the setting is set, and every other shell (Android, a marker with no platform, `Turbo Native iOS` alone) never is. Every request with no marker, including one with no user agent, is a browser and sees what it sees today.

**Must:**
- Decide from the request's user agent and the setting, and nothing else (not a cookie, header or query).
- Use one rule for all three pages and the post-sign-up landing, so a later platform adds a setting and not a second mechanism.
- Send an account made just now by an iOS shell not offered passkeys to the home page, unless a stored return path applies.

**Must not:**
- Change what a browser is shown, beyond per-request values.
- Change the passkey endpoints' behavior.

### FR-4: The sentence

A shell not offered passkeys sees the sentence "Passkeys work in your browser on this server, not in this app." once on each page in place of the passkey control: on the sign-in page after the introduction and before the error alert and the email form; on the add-a-passkey page in place of the control and the unsupported line, keeping "Not now" and with an introduction that promises no passkey here; on the account page inside the Passkeys section in place of the "Add a passkey" link, keeping the list of passkeys the account has, their "Remove" links and the no-passkey line.

**Must:**
- Be plain text, one sentence, with no link.
- Leave the emailed link and typed code as the way to sign in.
- Leave existing passkeys visible and removable.

**Must not:**
- Show a passkey control, or a control that cannot work, to a shell not offered passkeys.
- Say "association", "domain" or any term a player does not use.

## Non-Functional Requirements

### Performance

- The file is answered without a database query or a session lookup.

### Security

- The route reads no cookie and sets none, so a forged account cookie is neither read nor deleted, as for the path-configuration document.
- The file names the one configured app and nothing derived from the request (not the Host header).
- The setting is checked before it is served, so a malformed value can never reach Apple.

### Reliability

- A bad setting stops the boot rather than failing at a request; the suite fails on a change that weakens the check.
- Apple fetches the file about weekly, so a change to the setting reaches phones within days; the README says so.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| Setting malformed | App stops at boot with a message naming the setting and the form. |
| Setting unset, shell requests the file | 404, as any unknown path. |
| Setting unset, shell loads a passkey page | The sentence replaces the control; emailed link and code work. |
| Request has no user agent or an unknown one | Treated as a browser. |
| Shell of a platform with no setting (Android), a marker with no platform, or `Turbo Native iOS` alone | Treated as a shell on an unassociated instance. |
| File requested with a cookie of any kind | Same response, no cookie set or deleted. |
| Request for another `.well-known` path, a suffixed address or a trailing slash | 404. |
| New account made in an unassociated iOS shell | Home page, or the stored return path. |

## Open Questions

None open. One assumption, stated so it can be checked: the Hotwire Native library the shell pins sends `Hotwire Native iOS` in its user agent, as the web suite's own sample agents do. `web/` does not read `mobile/`. If the shell sends something else, the iOS rule in FR-3 is revised by a spec update, and the `mobile/` side confirms the string when it builds the entitlement ([#243](https://github.com/plainprogrammer/trucebearer/issues/243)) and checks on a phone ([#244](https://github.com/plainprogrammer/trucebearer/issues/244)).

## Out of Scope (Future Considerations)

- An Android association file (`assetlinks.json`), its setting and its check (#214).
- Checking on a real iPhone that the association holds (#244), and the shell's entitlement (#243).
- A page-to-shell bridge for passkeys, if the web view still refuses them with the association in place.
- A way to name more than one app on one instance.
