# Feature 216: Serve the navigation rules to the native app

**Status:** Draft
**Created:** 2026-12-02
**Issue:** #216
**Branch:** `web/216-serve-navigation-rules`

---

## Problem Statement

The native shell decides which pages push onto its stack and which open as sheets from a path configuration that is bundled in the app, so a rule changes only with an app release. The web app knows best which of its pages are single forms or confirmations, and an instance a person hosts themselves may run a different release from the hosted one. Serving the rules from the app lets them change with a web release and lets each instance describe its own pages. Served rules are only worth having if they cannot drift from the routes they name: a renamed route, or a new confirmation page nobody wrote a rule for, would quietly make a shell push a form it should show as a sheet.

## Goals

- The app serves the path configuration as JSON at one stable, versioned address, to any client, with no session, no cookie and no redirect to sign-in.
- A shell that has never heard of the address, or an instance that does not serve it, is unaffected: nothing requires the shell to fetch it.
- The served rules are the rules the shells use today (Hotwire Native's path-configuration format), and they are kept in step with the app's routes by a spec that fails the suite when they drift.
- A conditional request is cheap, and a proxy in front of an instance may cache the response safely.
- A `mobile` Issue exists for the shell to fetch the served copy and keep its bundled copy as the fallback.

## Non-Goals

- Changing `mobile/` in any way, or reading any file under it, at run time or in a test. The shell's bundled copy and this copy are two files that two sides keep, and the web side's test never looks at the bundled one.
- Deciding anything about the Server screen, passkeys, universal links or other shell concerns (#217).
- Per-user, per-game or per-device rules. Every client gets the same document.
- A way to switch rules off, per instance, with a setting.
- Hiding or changing what a page shows to a native shell (that is a separate Issue, #215).
- Updating `docs/architecture.md` and `mobile/docs/navigation.md`, which still say the shell never fetches rules. They are root and `mobile` files, so they change in their own pull requests (see Out of Scope).

## Users and Context

**Primary users:** the native shell, which asks for the rules when it launches, and the maintainers who add or rename pages.
**Secondary users:** an operator who puts a caching proxy in front of an instance, and a self-hoster whose instance is older or newer than the shell.
**Usage context:** the shell has not signed anyone in when it launches, may be pointed at any instance a person types, and must start with its bundled rules while it waits.
**Vocabulary:** a *sheet* is a page the shell opens over the current page (a single form or confirmation); every other page *pushes*. A *rule* is a list of regular-expression patterns plus properties; the rules that match a location apply in order, and a later rule's property replaces an earlier one's.

## Decisions

| # | Decision | Why |
|---|---|---|
| D1 | The address is `GET /native/path-configuration/v1.json`. | One fixed path under a `native` prefix, ending in `.json` so the type is clear in a log and in a proxy. The shell needs no other knowledge of the instance. |
| D2 | `v1` is the version of the **shape the shells read**: Hotwire Native's path-configuration document (a `settings` object and a `rules` list of `patterns` and `properties`), with three properties, whose meanings this feature's document states itself: `context` (`default` pushes the page, `modal` opens it as a sheet), `presentation` (`replace_root` resets the stack to the page) and `pull_to_refresh_enabled` (whether pulling down reloads the page). It is not the version of the web release, and not of the rules' content. | Rules change in any web release, and that is the point of serving them, so the address must not change with them. Only a change that would make a `v1` shell behave wrongly (not merely less well) needs a new address. |
| D3 | The bar for a new version: a document is still `v1` while every `v1` shell reading it behaves acceptably, and the worst acceptable result is a form that pushes instead of opening as a sheet. Adding a rule, adding a property a `v1` shell ignores, or changing a pattern keeps `v1`. Removing or renaming a property, changing what a value of an existing property means, or a change that needs the shell to do something new, is `v2`. | The library ignores properties it does not know, and an unknown path already pushes, so these changes are safe. |
| D4 | When the shape changes, the new shape is served at a new address (`v2.json`) and **the old address keeps answering** with a document in the old shape, kept in step with the routes by the same spec. Nothing in this feature removes an address. Retiring an old one is a deliberate decision of its own, made in the open; the retired address then answers 404, which a shell already treats as "no served copy". | A shell in a person's hand cannot be upgraded by a deploy. A shell is built for one version and asks only for that one. |
| D5 | The rules are one JSON file in the app, `config/native/path-configuration.v1.json`, in Hotwire Native's format, read by a controller that does not inherit `ApplicationController`. No view, no Ruby rule data and no file in `public/`. | The file is the format itself, so a reader can compare it with the shell's bundled copy by eye and a copy needs no translation. A file in `public/` is rejected: production gives every static file a one-year cache header, and a static file is not a route, so the route spec could not see it. A view or Ruby data adds a layer that turns Ruby into the same JSON for no gain. The controller stays clear of `ApplicationController` because that class blocks old browsers, reads the account cookie and is made for pages; the document is none of those. |
| D6 | The response is `Cache-Control: public, max-age=300` with a weak `ETag` made from the document's content (Rails' default for a conditional response), and answers a matching `If-None-Match` with 304 and no body. It sets no cookie, so a shared cache may keep it. | The rules change only when the app is deployed. Five minutes bounds how long a proxy serves the old rules after a deploy, and a stale copy has a mild worst case (D3). The ETag makes the revalidation after that free. It is weak because the image's front proxy may compress the body, and a strong validator on a re-encoded body is wrong; a weak one serves `If-None-Match` equally well. That proxy caches public responses too, and a deploy restarts it, which empties it. The "every page is `no-store`" rule is for auth pages and pages that show orders; this is neither. |
| D7 | The served document is complete: it carries the catch-all rule and the start-page rule as well as the sheet rules. | A shell that gets this document may use it in place of the bundled one, so it must stand alone. |
| D8 | The spec ties the served rules to the routes with a table in `spec/support/` that classifies **every GET route of the app** as a sheet, a push, the start page, or not a page at all (the health check, the manifest, this document, the style guide, which the test configuration serves). The routes the framework adds (Active Storage, Action Mailbox, the conductor, `rails/info`, mailer previews, Turbo's historical-location routes) and the cable mount (it has no verb) are not a page by pattern, as `SecrecyRoutes::FRAMEWORK` has them, and are left out of path generation. An unclassified GET route of the app fails the suite. | A modal-style page with no rule cannot be recognised from the route table alone. A table that makes every new GET route say what it is forces the decision at the moment the route is added, and the other checks then hold the served rules to what the table says. The same shape as the secrecy table. |
| D9 | An instance that predates this feature has no such route and answers its ordinary 404, which a shell treats as no served copy (what it then uses is the shell's own business). The web app asks nothing of the shell: no shell version, no user agent, no header. | The shell works against any instance at any release (`docs/architecture.md`, "The boundary between the app and the native shells"). |

## User Stories

### Story 1: A shell fetches the rules without signing in

**As a** native shell launching against an instance
**I want** to fetch the navigation rules with a plain request
**So that** I can apply this instance's rules before anyone has signed in

**Acceptance criteria:**

- [ ] **AC-1.1** Given a request with no cookie, no session and no particular user agent When it asks for `GET /native/path-configuration/v1.json` Then the answer is 200 with a JSON body and a content type of `application/json`
- [ ] **AC-1.2** Given the same request in a browser that is signed in as a host, or holds a seat cookie, or holds a stale or forged account cookie When it asks for the address Then the answer is byte-for-byte the same body and status as for a request with no cookie, and the response has no `Set-Cookie` header (so a forged cookie is not deleted either)
- [ ] **AC-1.3** Given a signed-out request When it asks for the address Then the answer is not a redirect, and never mentions sign-in
- [ ] **AC-1.4** Given a request whose user agent is one `allow_browser` would turn away (for instance an old browser) or empty When it asks for the address Then the answer is still 200
- [ ] **AC-1.5** Given the address When it is requested with a method other than GET or HEAD Then it is not a route (404). The route is written with the literal `.json` and no format suffix, as the manifest's is, so no other address serves the document: `/native/path-configuration.json`, `/native/path-configuration/v1`, `/native/path-configuration/v1.html`, `/native/path-configuration/v2.json` and `/path-configuration.json` are all 404, and a request that asks for `Accept: text/html` still gets the JSON

### Story 2: The document is the shell's format, complete

**As a** native shell
**I want** the document to be in the path-configuration format, complete in itself
**So that** the platform library can load it as it loads the bundled file

**Acceptance criteria:**

- [ ] **AC-2.1** Given the served body When it is parsed Then it is a JSON object with a `settings` object and a `rules` list, and every rule has a non-empty `patterns` list of strings and a `properties` object
- [ ] **AC-2.2** Given the served rules When they are read in order Then the first rule's patterns are exactly the catch-all `.*`, with the default context, and the start-page rule (`^/$`, `replace_root`) is present
- [ ] **AC-2.3** Given every pattern in the served rules When it is compiled as a regular expression Then it compiles, and it uses only syntax both mobile platforms read the same way (anchors, character classes, groups, alternation and the `?`, `*` and `+` quantifiers: no look-behind, no named groups, no inline flags)
- [ ] **AC-2.4** Given the file the controller reads When the suite loads it Then it is valid JSON (a malformed file fails the suite, and never a request)

### Story 3: The served rules cannot drift from the routes

**As a** maintainer who renames a route or adds a confirmation page
**I want** the suite to fail when the served rules and the routes disagree
**So that** a shell never silently pushes a form it should show as a sheet

**Acceptance criteria:**

- [ ] **AC-3.1** Given every GET route of the app (framework routes and the cable mount excluded, D8) When the route table is read Then each is classified in the table in `spec/support/` as a sheet, a push, the start page or not a page, and a route that is not classified fails the suite with a message that names the route and says where to classify it
- [ ] **AC-3.2** Given the classification table When it is compared with the route table Then it names no route that does not exist, so a removed or renamed route fails the suite until the table follows it
- [ ] **AC-3.3** Given every pattern of every rule except the catch-all and the start-page rule, with a group of plain alternatives such as `(reveal|reopen|draw)` expanded into one pattern for each alternative, and a path made from each GET route of the app (every `:segment` and `*glob` filled with the sample `1`, which meets every constraint a route has today, and the optional format dropped; the router must recognise the path as the same controller and action; a route for which `1` cannot make a recognised path fails the check loudly, naming the route, and is never skipped) When each pattern is matched against those paths Then every pattern matches the path of at least one GET route, so a pattern or an alternative that names a renamed or removed route fails the suite
- [ ] **AC-3.4** Given each generated path, which the router must recognise as that route When it is resolved by the served rules, as the shell does (every matching rule, in order, a later property replacing an earlier one; patterns matched against the path and its query string together) Then a route the table classifies as a sheet resolves to the modal context, and a route classified as a push or the start page does not
- [ ] **AC-3.5** Given each sheet and push path When it is also tried with a trailing slash and with a query string (`?draft[kind]=support`) Then it resolves the same way, as the sheet patterns promise
- [ ] **AC-3.6** Given a route that is a sheet in the table and has no rule (a new confirmation page nobody wrote a pattern for) When the suite runs Then it fails at AC-3.4, and a rule left behind for a page that is now a push fails the same way
- [ ] **AC-3.7** Given the checking code itself When it is run on a made-up route table and made-up rules (a renamed route, a sheet with no rule, an unclassified route, a pattern that is looser than its page and so also matches a push route's path) Then it reports each, so a change that weakens a check fails here (the same test of the test the secrecy table has)
- [ ] **AC-3.8** Given the route for this document, the health check, the manifest and the style guide When they are classified Then they are "not a page" and need no rule

### Story 4: HTTP caching a proxy can rely on

**As an** operator with a caching proxy in front of an instance
**I want** the response to say how long it may be kept and to revalidate cheaply
**So that** a shell launching often costs the instance almost nothing and a deploy reaches shells soon

**Acceptance criteria:**

- [ ] **AC-4.1** Given a request for the address When it is answered Then the response carries `Cache-Control` with `public` and `max-age=300`, and no `no-store`, `private` or `Vary: Cookie`
- [ ] **AC-4.2** Given the response's `ETag` When the same request repeats with `If-None-Match` set to it Then the answer is 304 with no body, and the headers still allow caching
- [ ] **AC-4.3** Given the document changes (the file's content differs) When the next request arrives Then the `ETag` is different, so a revalidation never returns a 304 for old rules (the test calls the one function that makes the tag from a document, with another document)
- [ ] **AC-4.4** Given a `HEAD` request Then it answers 200 with the same headers and no body

### Story 5: An instance without the feature leaves the shell alone

**As a** native shell pointed at an older instance
**I want** nothing in the web app to require a fetch
**So that** the bundled rules keep working

**Acceptance criteria:**

- [ ] **AC-5.1** Given the web app When the pages the shell needs to start (`/up`, `/`) are requested Then they answer exactly as they did, and nothing in `app/` or `config/` outside the route and its controller names the address
- [ ] **AC-5.2** Given `docs/behavior/native-shells.md` When it describes the address Then it says that an instance without it answers 404, that a failed fetch, a non-200 answer or a body that is not this document is the same as no served copy, and that the shell then keeps the rules it already has (what that is, a bundled copy or one the library cached, is the shell's own business and is not promised here)
- [ ] **AC-5.3** Given the new route and its document Then nothing under `web/` reads a file under `mobile/` (the spec reads only `web/`), and the Docker build context (`web/`) holds everything the endpoint needs

## Functional Requirements

### FR-1: The route and its document

The app serves one document at `GET /native/path-configuration/v1.json` (D1, D2, D5).

**Must:**
- Answer from a single JSON file in `config/native/`, in Hotwire Native's format and complete (D7).
- Answer the same body to every client (AC-1.2).
- Answer with the app's ordinary 404 for every other path and method (AC-1.5).

**Must not:**
- Read the account session, a guest cookie or the user agent; set or delete a cookie; redirect.
- Name a spec number, read anything under `mobile/`, or point at a file under `mobile/` in a code comment, a test or a document (a pointer would make the doc-pointer spec open it, and it is not in this folder).

### FR-2: The versions

**Must:**
- Keep `v1` stable in shape (D2, D3).
- Serve a new shape at a new address and keep the old one answering (D4).

**Must not:**
- Remove or move an address as part of any rule change.

### FR-3: The agreement of rules and routes

**Must:**
- Hold the table, the checking code and the specs described in Story 3, in `spec/` only (the table in `spec/support/`, the checks in `spec/requests/` or `spec/lib/`).
- Make a new GET route fail the suite until it is classified (D8).

**Must not:**
- Treat a pattern that matches nothing as harmless.

### FR-4: Caching

**Must:**
- Send `Cache-Control: public, max-age=300` and a weak content-based `ETag`, answer a conditional request with 304 (D6).

**Must not:**
- Use `no-store`, set a cookie or vary on a cookie.

### FR-5: Documents

**Must:**
- Describe the address, the version rules, the caching, the 404 behavior and the table in `docs/behavior/native-shells.md`, indexed in `docs/README.md`, and add the document to the "No game data" list in `docs/behavior/secrecy.md`.
- Add one line to `web/AGENTS.md`, "Ready for Hotwire Native": a new modal-style page needs a rule and an entry in the table, and the suite fails without them.
- Record the change under "Unreleased" in `CHANGELOG.md`.
- Classify the route in `spec/support/secrecy_routes.rb` (no order, no game data).
- Delete this spec folder in the pull request that ships the feature.

## Non-Functional Requirements

### Performance

- The file is read and parsed once per process, not per request; a request does no database query.
- The document is small (a few kilobytes), so a response is a handful of packets.

### Security

- The document is the same for everyone and holds no game data, account data or secret, so it needs no session and adds no order or identity to a response (secrecy: shows nothing).
- The route accepts no parameter, so no input reaches the file name or the body.
- `GET` only: the route has no state to change, so it needs no CSRF token.

### Reliability

- A client that cannot use the answer (404, a non-JSON body, a timeout, a 403 for a host the instance does not allow) keeps the rules it already has. What those are is the shell's concern; the web app neither prevents nor causes it.
- The file is read when the app boots, and the suite loads it too: a missing or malformed file stops the app at boot or fails the suite, never a request in production.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| An instance from before this feature | 404 from the ordinary 404 page; the shell keeps the rules it already has |
| An old address (`v1`) after a `v2` exists | Still 200 with the `v1` shape (D4) |
| An address after a maintainer retires it | 404; the shell keeps the rules it already has |
| `If-None-Match` equals the current `ETag` | 304, no body |
| `If-None-Match` holds an old `ETag` | 200 with the whole document |
| `Accept: text/html` | The JSON, as for any request |
| A `Host` the instance does not allow | The framework's 403, which a shell treats as no served copy |
| A proxy holds an answer from before a deploy | Served for at most five minutes; a page the stale rules do not know pushes |
| A route is renamed | The suite fails until the table and the rule follow it |
| A new GET page is added | The suite fails until the table classifies it; if classified as a sheet, until a rule exists |
| A modal-style page is classified as a push | **Not caught.** The table records a human decision; the checks cannot tell a form from a page. The line in `AGENTS.md` and the review are the guard |
| A sheet pattern is looser than its page (it also matches another route) | AC-3.4 fails on the other route, which the table classifies as a push |

## Open Questions

None. The following were considered and settled in "Decisions": a file in `public/` (rejected, D5), rules generated from route names (rejected, because it hides which pages are sheets and the rules would no longer be Hotwire Native's own file), and a longer or shorter cache lifetime (D6).

## Out of Scope (Future Considerations)

- Updating `docs/architecture.md`, "The boundary between the app and the native shells" (the bullet "Navigation rules" says the file is bundled and a shell fetches nothing) and `docs/repository-layout.md`, "The native shells". Both are root files, and the root rules say a spec that would contradict `docs/architecture.md` raises an Issue first: a `repo` Issue is opened with the `mobile` one as soon as this spec is approved, before the build starts, is cited here and in the `mobile` Issue once it has a number, and names the bullet to change (the navigation rules are served as well as bundled, and an address that keeps answering is a fourth thing the app keeps stable).
- Updating `mobile/docs/navigation.md` and `mobile/path-configuration.json`'s role. They change in the `mobile` Issue this feature opens.
- Retiring `v1` (D4), when a `v2` exists.
- Serving the files that let passkeys and app links work inside a shell (#217).
- A way to see which rules an instance serves from the About page.
