# The native shells

What the app serves to a native shell: the navigation rules that say which pages push and which open as sheets. A shell is a thin wrapper around the app's own pages (`docs/architecture.md`, "The boundary between the app and the native shells"), so this document is the one thing the app offers it beyond pages, with the association file and the passkey offer below. A shell never needs the rules.

## The address

`GET /native/path-configuration/v1.json` answers the rules, to any client, with no session, no cookie and no redirect to sign-in. A shell asks before anyone has signed in and may be pointed at any instance, so the answer cannot depend on who asks.

- **The same bytes for every client.** The controller does not inherit `ApplicationController`. That class turns old browsers away, reads the account cookie and is made for pages, and the document needs none of it. A signed-in host, a seat holder, a request with a forged account cookie, one with no user agent and a stranger get the same body and the same tag, and the response carries no `Set-Cookie`, so a forged cookie is neither read nor deleted.
- **One address.** The route is written with the literal `.json` and no format suffix, as the manifest's is, so `/native/path-configuration/v1`, `/native/path-configuration/v1.html` and every other path are 404. Only GET and HEAD exist; there is no state to change and so no form token. A request that asks for HTML still gets the JSON.
- **The route is classified in the secrecy table as showing nothing** (`secrecy.md`, "Order secrecy"): it holds no game data and reads no cookie.

## The version

`v1` is the version of the shape the shells read, not of the web release and not of the rules' content. The shape is Hotwire Native's path-configuration document: a `settings` object and a `rules` list, each rule a list of `patterns` and a set of `properties`. Three properties are used:

| Property | Values | What it does |
|---|---|---|
| `context` | `default`, `modal` | `default` pushes the page; `modal` opens it as a sheet over the page below |
| `presentation` | `replace_root` | resets the stack to this page |
| `pull_to_refresh_enabled` | true, false | whether pulling down reloads the page (off for a sheet, because pulling down dismisses one) |

- **Content changes keep `v1`.** Rules change in any web release, which is why they are served at all, so the address does not change with them. Adding a rule, adding a property a `v1` shell ignores or changing a pattern is still `v1`: the library ignores a property it does not know, and a path no rule names pushes, so the worst result is a form that pushes instead of opening as a sheet.
- **A change that would make a `v1` shell misbehave is a new version.** That is removing or renaming a property, changing what a value of one means, or a change that asks the shell to do something new. It is served at `v2.json`.
- **An old address keeps answering.** A shell in a person's hand cannot be upgraded by a deploy, and a shell asks only for the version it was built for. The old address keeps serving a document in its own shape, kept in step with the routes by the same checks below. Retiring one is a deliberate decision, made in the open; a retired address answers 404.

## The served rules

The file is `config/native/path-configuration.v1.json`, in the format itself, read by the controller. It is not a view or Ruby data, which would need a layer that turns Ruby into the same JSON, and it is not a file in `public/`, because production gives every static file a one-year cache header and a static file is not a route, so the checks below could not see it.

- **The document is complete.** The first rule's patterns are exactly the catch-all `.*`, with `context: default` and pull-to-refresh on, and the start page's rule (`^/$`, `replace_root`) is present, so a shell that uses the document in place of its own needs nothing else.
- **How a shell reads it.** Every rule whose pattern matches the page's location applies, in the order the file lists them, and a later rule's property replaces an earlier one's. The location is the path with its query string, so a sheet pattern ends in `/?(\?.*)?$` and starts with `^`, and an order picker's province is `[^/?]+`.
- **Patterns use only syntax both mobile platforms read the same way:** anchors, character classes, groups, alternation and the `?`, `*` and `+` quantifiers. Look-around, named groups, inline flags, back-references, counted, lazy and possessive quantifiers and the escapes the two do not share are not used, and a spec refuses them.
- **The file is read when the controller loads.** Production loads every class at boot, so a missing file, text that is not JSON or JSON that is not an object with a `rules` list stops the boot with a message; the suite loads it too. A request never meets a bad file. In development the controller reloads with its file, not with the JSON, so editing the rules needs a server restart.
- **The sheets are the single forms and confirmations:** creating a game; closing a game; retiring a game; revealing, reopening and drawing a phase; stepping in for a seat; reissuing a seat; the order picker for one province (on the seat's own page and while stepped in); adding a unit in the position editor; adding a passkey; renaming a passkey; removing a passkey; releasing a claimed seat; deleting an account, and the page its code is typed on; an admin's invite page, and the confirmations for withdrawing an invitation, deleting its record and removing host right. Every other page pushes. The table in `spec/support/native_pages.rb` is the list that the checks hold the file to.

## Caching

The response is `Cache-Control: public, max-age=300` with a weak `ETag` made from the document, and a matching `If-None-Match` is answered with 304 and no body. It sets no cookie and varies on nothing, so a shared cache may keep it.

- **Five minutes** bounds how long a proxy serves the old rules after a deploy. Staleness is mild: a page the old rules do not know pushes. A shell that uses the address fetches it when it launches, so each launch costs at most one small request, and the tag makes revalidation free.
- **The tag is weak** because the image's front proxy may compress the body, and a strong validator on a re-encoded body would be wrong. A weak one serves `If-None-Match` equally well. That proxy caches public responses too, and a deploy restarts it, which empties it.
- **The tag is set by hand,** not with `fresh_when`: Rails' conditional-get helper includes the flash in the tag, which loads the session and could set a cookie on a response a shared cache is meant to keep. A browser that holds a live session cookie and a pending flash gets the stranger's tag and no cookie, and a spec proves it.
- **The "every page is `no-store`" rule is for pages that carry orders or a secret.** This document is neither, so `no-store` and `private` would only make every launch cost a request.

## An instance without it

An instance whose release has no such route answers its ordinary 404. A fetch that fails, is not 200, or returns a body that is not this document is, to a shell, the same as no served copy: the shell keeps the rules it already has. What those are, a bundled copy or one the library kept, is the shell's own business, and the app asks nothing of it: no shell version, no header. The shell works against any instance at any release, so nothing the app serves here is required. Besides the layout's header, the app reads a shell's user agent for the passkey offer ("Passkeys in a shell").

## The association file

`GET /.well-known/apple-app-site-association` answers the association file for the one iOS app the instance names, to any client, with no session. An instance names its app in `TRUCEBEARER_IOS_APP_ID` (not a secret, optional): a team ID and a bundle identifier, such as `ABCDE12345.app.trucebearer.ios`. A value in any other form stops the app at start, as a malformed `TRUCEBEARER_PASSKEY_ORIGIN` does. The decision behind it is in `docs/architecture.md`, "The boundary between the app and the native shells", "Association with an instance".

- **The shape** is Apple's: `webcredentials.apps` holds the app, and `applinks.details` holds one entry whose `appIDs` holds the app and whose `components` is `[{ "/": "*" }]`, so the app opens every page of the instance and no list of pages exists to keep in step. Nothing else is in the file. It is served as `application/json`, because Apple's documentation names no type and that is the one every client reads.
- **Apple's rules for the address** are that it is the literal `/.well-known/apple-app-site-association` over HTTPS with a valid certificate, with no redirect and no file extension. The route has no format suffix, a trailing slash and every other `/.well-known/` path answer 404, and production exempts only the health check from the https redirect and the host check, so Apple's fetch reaches the file on the instance's own host.
- **The same bytes for every client.** The controller does not inherit `ApplicationController`, so it turns no browser away and reads and sets no cookie. A signed-in account, a seat cookie, a forged cookie, an old browser and no user agent get the same body. HEAD answers like GET without a body; every other method is 404.
- **Caching** is as for the rules: `Cache-Control: public, max-age=300`, a weak `ETag` and 304 on a match, with no `fresh_when` for the same reason. Apple's servers fetch the file when an app is installed and about weekly afterwards, so a change to the setting reaches phones within about a week.
- **With the setting unset, empty or only whitespace** the address is an ordinary 404, with the page an unknown path gets, and nothing else about the instance changes.
- **The route is classified as not a page and as showing nothing** in `spec/support/native_pages.rb` and `spec/support/secrecy_routes.rb`.

## Passkeys in a shell

A web view hands passkeys only to an app its site is associated with, so a shell is offered passkeys only on an instance that names an app for its platform. A request is a shell's when its user agent carries Hotwire Native's marker (`hotwire_native_app?`); it is an iOS shell when it also carries `Hotwire Native iOS`. A browser, and a request with no user agent, is always offered passkeys and sees no change.

- **One rule for three pages.** An iOS shell is offered passkeys exactly when `TRUCEBEARER_IOS_APP_ID` is set. Every other shell (Android, a marker with no platform, the older `Turbo Native iOS` alone) is never offered them, because no other platform has a setting yet; the Android shell's setting and file are settled when it is built (`docs/architecture.md`, "The boundary between the app and the native shells").
- **What a shell not offered passkeys sees** is one sentence, "Passkeys work in your browser on this server, not in this app.", in place of the passkey control. On the sign-in page it follows the introduction and comes before the email form. On the add-a-passkey page it replaces the control and the line about browsers that cannot make a passkey, the page keeps its heading and "Not now", and no introduction promises a passkey here. On the account page it replaces the "Add a passkey" link in the Passkeys section, and the passkeys the account already has stay listed with their "Rename" and "Remove" links, because renaming or removing one is a plain form and works in a shell.
- **Signing in still works.** The emailed link and the typed code sign in as in a browser. A new account made in a shell that is not offered passkeys lands on the home page, not on the add-a-passkey page; where passkeys are offered it lands there as a browser does. A stored return path wins in both cases, and a signed-out visit to `/account`, which is where a shell's Account button goes, or to `/games/new` stores one, so signing in lands on that page (`access.md`, "Accounts and signing in").
- **The passkey endpoints do not change.** The app hides the offer and never blocks a ceremony, so a client that posts to them behaves as a browser does.
- **A shell's pages equal a browser's** apart from the header (`docs/design-system.md`, "Stylesheet rules", the frame inside a native shell), and, on an instance that names no app for the shell's platform, this sentence.

## Keeping the rules in step with the routes

Served rules are worth having only if they cannot drift from the routes they name. `spec/support/native_pages.rb` writes down every GET route of the app and says what the native shell makes of it: a sheet, a push, the start page, or not a page at all (the health check, the manifest, this document, the association file, the style guide). The framework's routes and the cable mount are not pages. The checks run on the real routes in `spec/requests/native_rules_routes_spec.rb`:

- **A new GET route fails the suite until it is classified.** The message names the route and says where to classify it. A page that is a single form or a confirmation is a sheet, and then it also needs a pattern in the rules file; otherwise the table is edited and nothing else changes.
- **A renamed or removed route fails the suite.** The table names no route that does not exist, and every pattern, and every alternative in a group such as `(reveal|reopen|draw)`, must match the path of at least one real route, and a sheet rule's pattern the path of a sheet.
- **Every route resolves to what the table says.** A sheet resolves to `modal`, a push and the start page do not, each tried bare, with a trailing slash and with a query string (the start page only bare, because a shell recognises it by its exact address). So a sheet with no rule fails, a rule left for a page that is now a push fails, and a pattern looser than its page fails because it catches a push.
- **The paths are made from the routes.** Each `:segment` becomes `1`, which meets every constraint a route has, and the router must reach the same controller and action with a `1` for every required part. A route it cannot reach fails the suite with a message naming it, and gets a sample of its own in the table's file; it is never skipped.
- **The checker is tested on made-up routes and rules,** so a change that weakens one of these checks fails there.
- **One thing no check can see:** a modal-style page that someone classifies as a push. The checks cannot tell a form from a page, so the classification is a human decision, and `AGENTS.md`, "Ready for Hotwire Native", and review are the guard.
- **Nothing under the shells' folder is read** by the app, the suite or this document's code: the shell keeps its own bundled copy, and the two are kept by their own sides.
