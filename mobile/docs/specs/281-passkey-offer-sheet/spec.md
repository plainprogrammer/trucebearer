# After signing in, no sign-in page stays beneath the destination

Issue #281, widened by the maintainer from "show the first sign-in's passkey offer as a sheet" to every destination a sign-in form can redirect to. Side: `mobile/`, iOS now, Android when it is built (`docs/android.md`).

## The problem

A person signs in inside the shell by the typed code. Sign in and "Check your email" are pushed pages, and when the code is accepted the web app redirects to wherever sign-in lands: the offer to add a passkey (a first sign-in with no stored return path), Account (a signed-out visit to `/account` stored it), Create a game (the signed-out home button goes through `/games/new`, a sheet, and signing in returns there), a game page, or the start page. The shell leaves Sign in and Check beneath the destination, or loses the destination, depending on the destination:

| Route | What the person sees today |
|---|---|
| The offer | No sheet. "Your account", with a Sign in page behind it. Back loads Sign in again, which redirects to Account again. |
| Create a game, with Sign in pushed (a warm sheet's push, or any pushed Sign in) | No sheet. "Your account", with Sign in behind it, as above. The person asked to create a game and does not get the sheet. |
| Account | Account pushed over Sign in and Check: Start, Sign in, Check, Account. Three Backs, each landing on Account again, before the start page. |
| Create a game, with Sign in inside the sheet (cold sheet) | Works: the sheet over the start page. |
| The start page | Works: the start page resets the stack. |

Observed on the iPhone 17 simulator, Hotwire Native iOS 1.3.1, against a local `web/` on port 3281, from a clean install each time. The offer route was walked before the web app began storing a return path for the signed-out home button; the other routes after `origin/main` brought in the return paths (#253, #282). With the current web release a shell reaches the offer only when no return path is stored (for example after the 30-minute cookie lapsed), so the fixture tests carry it.

## Cause

The shell's `handle(proposal:)` logged every proposal it received (temporary logging, not committed). For the offer route, in order, with the main stack at the moment the shell is asked:

| # | Proposal | Action | Redirected | Context | Main stack | Sheet up |
|---|---|---|---|---|---|---|
| 1 | `/sign-in` | advance | no | default | Start | no |
| 2 | `/sign-in/check` | advance | yes | default | Start, Sign in | no |
| 3 | `/account/passkeys/new` | advance | yes | modal | Start, **Sign in** | no |
| 4 | `/account` | replace | yes | default | Start, Sign in | **yes** |

The Create a game route over a pushed Sign in has the same sequence with `/games/new` in row 3. The Account route has no row 3 or 4: the proposal is `/account`, `advance`, redirected, default, and the stack is Start, Sign in, **Check** when the shell is asked.

Reading the library (Hotwire Native iOS 1.3.1) explains both shapes:

1. **A form's redirect to a sheet pops the form's page.** When a proposal is a redirect that moves from the main session to a destination that opens as a sheet, `Navigator.session(_:didProposeVisit:)` pops the top of the main stack before it routes the proposal, on the assumption that the top is the controller the redirected visit had pushed and would be orphaned. That holds for a link or typed address that redirects. It does not hold for a form: nothing was pushed for the redirect, the top is the page the form is on, and a form's redirect is proposed with `advance` (a link's with `replace`). The library pops "Check your email", and the delegate is asked only afterwards (row 3's stack has lost it).
2. **The revealed Sign in is restored.** `Session.visitableViewWillAppear` starts a restore visit for a web screen that becomes visible again. Turbo clears its whole snapshot cache when a form that is not a GET succeeds, so the restore has no snapshot to show (and Sign in carries `turbo-cache-control: no-cache` besides) and asks the server: the plain `GET /sign-in`. The person is signed in by now, so the server answers 303 to `/account`.
3. **The restore's redirect arrives while the sheet is up.** Turbo proposes `/account` with `replace` and a redirected response (row 4). In `NavigationHierarchyController`, a default-context destination that arrives while a sheet is presented dismisses the sheet, and because it replaced a modal context it pushes instead of replacing. The sheet is dismissed and Account is pushed on top of Sign in (Start, Sign in, Account). Back restores Sign in, which redirects to Account again.
4. **A form's redirect to a page that pushes is simply pushed.** The library pops nothing for a default-context destination, so Account is pushed over "Check your email", and Sign in and Check stay in the stack. Back reaches Check, whose restore redirects through Sign in to Account, and the library replaces it with Account: once for Check, once for Sign in.

**A Sign in page's controller does not always say so.** When the Account button visits `/account` and the main web view has not booted Turbo yet, the web view follows the redirect itself and proposes nothing, so the controller keeps the address it was made for, `/account`, while it shows Sign in. The library also records the address the web view last held for a controller (`currentVisitableURL`), which is `/sign-in` there. The shell reads both. Observed: the stack logged `Start, @/account, @/sign-in/check` for the Account route.

**Prototypes** (not kept) tested the fix for each shape with the smallest change that could work:

- *A sheet destination:* before the sheet is presented, reset the main stack to the start page with the library's own public `clearAll`. The sheet then shows over the start page, and after the code the server sees the form's redirect fetch and one `GET /` (the reset) and no `GET /sign-in` or `GET /account`. Observed for the offer route, and for Create a game over a pushed Sign in in two runs.
- *A pushed destination:* `clearAll` first and the library's push afterwards did not work. Both visits are on the main session, so the push's visit cancels the reset's, and the restores of the popped pages that follow made the outcome vary between runs (once Account alone with no Back to the start page). What worked, in two runs with the same outcome (observed; the run logs are not kept): drop the sign-in pages from beneath the top controller without showing anything (the top stays on screen, so no page appears and nothing restores), then route the destination again with the `replace` action and the response it already holds, so the library replaces the form's page. The stack is Start, Account; the server sees the redirect's fetch and no sign-in request; one Back shows the start page, which loads then (`GET /`).

**Why the cold-sheet route works.** When Sign in was shown inside the sheet, "Check your email" is pushed over the start page, so the library's pop of Check reveals the start page, whose restore asks the server and shows the page with no redirect. Observed: the sheet appears over the start page, which shows the signed-in state. No sign-in page is on the stack, so nothing needs removing.

**An older quirk, seen again.** A sheet opened after a sheet that showed Sign in keeps the bar title "Sign in" while its content is the Create a game form (cold route, and the warm route after the fix). The title is not this change's and is out of scope here (Issue #293).

## Behavior

**After a form on a sign-in page redirects to a page that is not a sign-in page, no sign-in page stays on the stack, whatever the destination is.** How the destination then shows depends on how the library shows it:

- A destination that opens as a sheet opens over the start page. The shell resets the main stack to the start page, loaded fresh, because the library has already popped the form's page and the page it reveals is a sign-in page.
- A destination that pushes replaces the page the form was on, and the sign-in pages beneath that page are dropped. The stack is the pages the person had before signing in, then the destination, so Back returns to the page the person was on.

What each route ends as:

| Route | Ends as | Sheet | Back |
|---|---|---|---|
| The offer (first sign-in, no stored return) | The sheet "Add a passkey" over the start page, with Close and no Back or Account button | yes | none on the sheet; Close or a swipe shows the start page |
| Account (stored return) | Account over the start page, with Back and the Account button | no | one Back to the start page, which loads then |
| Create a game (stored return, Sign in pushed) | The sheet "Create a game" over the start page | yes | none on the sheet; Close shows the start page, signed in; creating a game pushes the host page over the start page |
| Create a game (Sign in inside the sheet) | Unchanged: the sheet over the start page | yes | as above |
| A game page (a stored game return) | The game page over the pages before sign-in, by the same rule as Account; derived, not walked, because the shell reaches a stored game return only through a seat or host link. If that game page is already beneath the sign-in pages, the library pops to it instead of replacing, which shows the same page | no | one Back to the page before |
| The start page | Unchanged: the start page resets the stack | no | none |
| The emailed link's confirmation form, when the app opens links | As the rows above: the form is on a `/sign-in/link` page, which is a sign-in page | as the destination | as the destination |
| Signing in with a passkey | Unchanged and outside this rule (below) | no | as before |

On the offer sheet: "Not now" closes the sheet and resets the stack to the start page (`navigation.md`, "Sheets"). Adding a passkey is a script on the web page: it asks the server for options, makes the passkey, posts it, clears Turbo's snapshot cache and ends with a Turbo visit to Account with the `replace` action. The library proposes that visit from the sheet, and the destination pushes, so the sheet closes and Account is pushed over the start page, with Back to the start page, which was flagged when the sheet opened and loads fresh. Today this cannot be walked on the simulator (`server.md`, "Signing in inside a shell"): the ceremony fails there until the app is associated with the instance (the association work, Issue #243), so the fixture tests carry it.

After a sign-in form, a person cannot go back into the finished sign-in on any route in the table. Sign in and "Check your email" remain a flow with Back while the person is still signing in: Sign in pushes "Check your email" and Back returns to Sign in.

### What triggers the rule

All of these hold when the shell is asked about a proposal:

- It is a followed redirect proposed with `advance`: a form's redirect. (A link's redirect is proposed with `replace` and keeps the library's behavior.)
- No sheet is presented: the main navigator's root has no presented controller. A form inside a sheet has a sheet presented when its redirect arrives and is the library's to route.
- The page now on top of the main stack is a sign-in page. For a destination that opens as a sheet, the top is Sign in, because the library has already popped the form's page. For a destination that pushes, the top is the form's page itself, such as "Check your email". A controller is a sign-in page when either its initial address or its current address is one.
- The destination is not a sign-in page and is not the start page. A sign-in page is the current server's `/sign-in` or any path under `/sign-in/`, whatever the query string, and not a path that merely begins with the same letters. Sign in's own steps (the email form to `/sign-in/check`, "Send again") are sign-in pages, so they push as they do today. The start page's own rule (`replace_root`) already resets the stack, so acting on it too would load it twice.

The check runs in `handle(proposal:)` after the Sign in push check (which needs `replace` and so cannot match an `advance`) and before the sheet branch flags the page beneath, so the flag lands on the start page the reset leaves on top, not on a sign-in page the reset removes. A destination that pushes is decided by its proposal's context, which the rules give it.

### What it costs

The pages between the start page and the sign-in pages, if any, are dropped for a sheet destination (a warm sheet opened over a pushed page pushes Sign in over that page); a pushed destination keeps them. The sheet destination's reset has one known outcome (the library's own call ends with a visit of the start page), and signing in changes what every page shows. The start page loads again: one extra request on a route that already made several.

## What must not change

- The cold-sheet sign-in: Sign in inside the sheet, "Check your email" pushed over the start page, and a sheet destination shown by the library's own routing. No trigger holds (the top is the start page); a pushed destination replaces Check, which is the same outcome from a shorter stack.
- The warm sheet's redirect to Sign in pushes it (`SheetRedirect.pushesSignIn`); the Account button signed out keeps one Sign in page.
- Sign in's own forms: the email form pushes "Check your email" over Sign in, "Send again" returns to it, and the library's stack rules apply.
- A form that ends on a page that pushes, from a page that is not a sign-in page (creating a game, which the fixture tests cover), pushes as before; "Sign out", a form on Account that redirects to the start page, resets as before (derived from the start page rule, not walked).
- A link or typed address that redirects to a sheet (`replace`) keeps the library's pop of the page it pushed.
- A web release that moves Sign in: the test no longer matches and the library behaves as before the change. Nothing breaks that is not already broken.
- `path-configuration.json` and its table: no change.

## Mechanism

**Chosen: one rule in `ShellCoordinator.handle(proposal:)`, decided by a pure function, with two ways to carry it out.** The rule names the cause, a sign-in page on the stack when a form redirect leaves the sign-in flow, so a landing the web app adds later works without a shell change. The two ways follow from what the library has already done:

- *A sheet destination* (the library has popped the form's page and revealed Sign in): call `navigator.clearAll(animated: false)`, then return the sheet controller as for any modal proposal. `clearAll` is public library API: it pops to the root and starts a replace visit of the start page, which loads it from the server. The sheet is presented by the modal session, so it does not compete with that visit. Whether the restore that Sign in's reveal began has started when this runs is not something the library's code shows, and it does not matter: it is either never started or cancelled by the root's visit.
- *A pushed destination* (the library has popped nothing): set the main stack to the first controller (the start page, always kept), then its other controllers that are not sign-in pages, then the current top, without animation. The top stays on screen, so no page appears and nothing is restored (this relies on UIKit sending no appearance callbacks to a navigation controller's unchanged top when the controllers beneath it change, which the library's source cannot show and the UI tests pin). Then route the destination again with `VisitOptions(action: .replace, response: proposal.options.response)` and return `.reject`; the library replaces the form's page and renders the response it already has. The new proposal has the `replace` action and so passes the rule unchanged, as the nested route of `pushesSignIn` does.

The function lives in `SheetRedirect`, beside `pushesSignIn`, takes the proposal, whether a sheet is presented, the stack's pages (each with its initial and current address), the Sign in address and the start address, and answers `none`, `resetToStart` or `replaceTop` with the pages to keep, in order, so which controllers go is decided in the function and unit-tested without a navigator.

**Why not the alternatives.**

- *A path rule.* A rule sets a page's context and presentation, never what the library does with the stack.
- *Stopping the library's pop.* It runs before the delegate. Stopping it means replacing the session's delegate with one of the shell's that forwards eleven methods to the navigator and skips the pop for this one proposal. The library puts its own delegate back whenever it rebuilds a web view after a web content process ends, and a method a later library version adds would silently fall to the protocol's default instead of the navigator's behavior. And it would not touch the pushed-destination routes, where nothing is popped.
- *`clearAll` for both.* Observed to be unreliable for a pushed destination (above).
- *Popping only the sign-in pages for a sheet destination.* The page it reveals starts a restore of its own, whose outcome the shell cannot know (a page that itself redirects would kill the sheet the same way).
- *A web change.* Out of the app's hands (`AGENTS.md`), and the web app's answers are right: a signed-in `/sign-in` redirects to Account.

**Known gaps, accepted.**

- The mechanism depends on facts of the library and Turbo that the shell does not control: the pop runs before the delegate is asked; a form's redirect is proposed with `advance`; a revealed web screen is restored; and the library replaces the top for a `replace` proposal. The UI tests pin them against real Turbo: a change in one fails them.
- A sign-in page is recognized by its path, so a web release that moves Sign in leaves the library's behavior (above). Nothing newer breaks.
- Signing in with a passkey is not a form: the page's script ends it with a full page load inside the Sign in screen (`location.replace`). No proposal is made, so the rule cannot act, and the landing page loads in the Sign in screen, which stays on the stack under it. It cannot be walked on the simulator today (the association work, Issue #243), and it is not changed here.
- The emailed link's confirmation form is covered by the rule (it is a form on a `/sign-in/link` page) but cannot be reached from the shell until the app opens links (Issue #243); it is not observed.
- A form on a page other than a sign-in page that redirects to a sheet with a page beneath it that restores into a redirect is not covered. The sign-in flow is the only such flow in the app's routes and the sheet table, though the web app's forms were not audited one by one.
- The Create a game sheet that follows a Sign in sheet keeps the bar title "Sign in" (above); out of scope, Issue #293.

## Tests

Unit tests (`ios/TrucebearerTests/`, Swift Testing), for the decision function in `SheetRedirectTests`:

- `resetToStart`: a redirected `advance` proposal in the modal context, no sheet presented, the top page `/sign-in` (the destination `/games/new` or the offer); the top page's initial address is `/account` and its current address is `/sign-in` (the cold-boot Sign in); a query string on the top page.
- `replaceTop`: the same proposal in the default context with the top page `/sign-in/check` (the destination Account), and with the top page `/sign-in/link`. The pages to keep: the first page is always kept, even if its current address is a sign-in page; a second Sign in beneath the top is dropped; a page between the start page and Sign in is kept.
- `none`: a sheet is presented; the action is `replace`; the proposal is not a redirect (absent response, or a response not redirected); an empty stack; the top page is the start page, Account, another origin's `/sign-in`, `/sign-in-help` or any other path; the destination is a sign-in page (`/sign-in/check` from Sign in, `/sign-in` from Check, a path under `/sign-in/` with a query string); the destination is the start page.

UI tests (`ios/TrucebearerUITests/ShellNavigationUITests.swift`), against the fixture server. The fixture gains the pages and answers the real flow needs, and no test-only code is added to the app:

- The start page gains a "Sign in" link to `/sign-in`, which pushes Sign in. The tests choose the stored return through the fixture, not through the route.
- `/sign-in` holds the email form: `POST /sign-in/email` answers 303 to `/sign-in/check`. The responder answers 405 to every `POST` but `/games` today, so each new `POST` is added.
- `/sign-in/check` is "Check your email", with a code form: `POST /sign-in/code` answers 303 to the responder's `codeLandsOn` address (a property a test sets; `/account/passkeys/new` by default), clears the responder's `signedOut` flag (so `/account` and `/games/new` stop redirecting to Sign in) and sets a new flag, "signed in by code". While the new flag is set, `/sign-in` answers 303 to `/account`, as the web app does for a signed-in visitor. The new flag is separate from `signedOut`, which defaults to false, so a rule on `signedOut` would redirect `/sign-in` in tests that never signed in; clearing `signedOut` in the same step keeps the two answers from redirecting to each other. Both pages carry `turbo-cache-control: no-cache` as the web app's do.
- `/account/passkeys/new` is the offer: a heading "Add a passkey", a "Not now" link to `/`, and an "Add a passkey" button whose script calls `Turbo.visit("/account", { action: "replace" })`, as the web page's script does after it registers a passkey.

The tests, in the order they are written. The first seven fail today (every test except the start page as the landing, the unchanged cold sheet landing on a sheet, and Sign in's own steps):

- **The offer opens as a sheet over the start page.** The "Sign in" link pushes Sign in, the email form pushes Check, the code form opens the sheet. The test takes a baseline of the log's `GET /sign-in` and `GET /account` counts before it submits the code, waits for a positive signal (the start page's load count rises, which is the reset's fresh load), then asserts that the sheet shows "Add a passkey" with Close and no Back and no Account button, and that the counts are unchanged from the baseline. A negative alone could pass before the stray requests are made. Its sheet's web view is cold, so the offer is fetched by it.
- **Close leaves the start page**, with its "Server" button, no Back and the signed-in content loaded. **"Not now" leaves the start page**, with no sheet and no Back.
- **Adding a passkey pushes Account over the start page**: the sheet closes, Account has Back and the Account button, and Back shows the start page.
- **Account replaces Check** (`codeLandsOn` is `/account`): Account has Back and the Account button; after the code and again after the Back, no "Sign in" or "Check your email" bar exists; the log shows no `GET /sign-in` and no `GET /sign-in/check` after the code; one Back shows the start page, and its load count rises at the Back (not before it, so an aborted reset load cannot satisfy it).
- **Create a game opens as a sheet over the start page, warm.** Open "New game" from the start page, wait until its "Create" button shows (the sheet's web view is warm), close it, sign the fixture out, tap "New game" again (Sign in is pushed by the warm redirect: this also enters through `pushesSignIn`), then the email form and the code form (`codeLandsOn` is `/games/new`). The sheet shows over the start page, identified by its content (the "Create" button) and Close, not by its bar title, which can still read "Sign in" (the quirk above); Close leaves the start page.
- **The start page as the landing** (`codeLandsOn` is `/`): no Back on the start page, and its load count after the code equals what the unchanged app gives. The test is written first against the unchanged code, to get the number, and then guards the exclusion.
- **Cold sheet, unchanged.** Launched signed out, "New game" shows Sign in in the sheet; the email form pushes Check over the start page; the code form (landing on `/games/new`) shows the sheet over the start page, identified by its "Create" button and Close, and closing it shows the start page. A second cold test lands on `/account`: Account replaces Check, so the stack is the start page and Account. If either test fails before the change in a way the spec does not expect, the spec is revised.
- **Sign in's own steps keep Back.** The email form pushes Check with Back to Sign in; Back shows Sign in.
- Unchanged and still passing: `testAFormOpensAsASheet`, `testBackAfterASheetFinishedElsewhereShowsTheCurrentStartPage`, and the Account and Sign in tests.

## Documents

In the pull request that ships it: `docs/navigation.md` (the opening paragraph's list of the shell's own navigation code; "Pushing, and going back", where "A form the web app sends without Turbo loads in place" describes forms the web app now sends through Turbo: the typed code, the emailed link's confirmation and "Sign out" leave it, while others such as "Dismiss" still load in place; "The Account button", "After signing in", which says the web app stores no return path; "Sheets", for where the offer appears, what each exit does, the cold-sheet bullet that points back at the in-place load, and the new rule beside "A sheet's redirect to Sign in is followed in the sheet, or pushed"), `docs/server.md` ("Signing in inside a shell", whose first bullet says the offer loads under "Check your email"), README's manual check where a step walks the sign-in, and `CHANGELOG.md` "Unreleased", "Fixed".

Issue #283 also rewrites some of these statements. The split: this pull request owns every statement about what the stack holds after a sign-in form (those above, and README steps 4 and 7's sign-in parts); #283 keeps the older-release wording, README step 5 with and without the app id, and the "Dismiss" walk. The pull request says so, and a note goes on #283. The documents state the behavior as present-tense facts; this spec's tables of proposals and its prototypes stay out of them.
