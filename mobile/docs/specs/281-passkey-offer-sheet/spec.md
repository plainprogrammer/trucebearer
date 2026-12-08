# The first sign-in's passkey offer opens as a sheet

Issue #281. Side: `mobile/`, iOS now, Android when it is built (`docs/android.md`).

## The problem

On an instance that offers passkeys to the shell (`TRUCEBEARER_IOS_APP_ID` set), a person who signs in for the first time by typing the emailed code never sees the offer to add a passkey. They end on "Your account", with a Sign in page left on the stack behind it.

Reproduced on the iPhone 17 simulator, Hotwire Native iOS 1.3.1, against a local `web/` on port 3281 with the app id set, from a clean install:

1. On the start page, signed out, the link "Sign in to host a game" pushes Sign in. (The Account button reaches the same stack, but a signed-out visit to `/account` stores a return path, so the typed code then lands on Account and the offer is never in play; the link is the route the Issue describes.)
2. "Email me a link" pushes "Check your email". The typed code is submitted by Turbo (the form is marked `data-session-change`, so the web app lets Turbo send it).
3. `POST /sign-in/code` answers 303 to `/account/passkeys/new`, which the bundled rules open as a sheet. The server log shows that page fetched once (200).
4. No sheet is visible at any point in the next ten seconds. The server then logs a plain `GET /sign-in`, which answers 303 to `/account`, and a `GET /account`. The shell ends on "Your account" whose Back button reads "Sign in"; Back goes to a Sign in page that redirects to Account again (a second `GET /sign-in`), and Back once more reaches the start page.

## Cause

The shell's `handle(proposal:)` logged every proposal it received (temporary logging, not committed). In order, with the main stack at the moment the shell was asked:

| # | Proposal | Action | Redirected | Context | Main stack | Sheet up |
|---|---|---|---|---|---|---|
| 1 | `/sign-in` | advance | no | default | Start | no |
| 2 | `/sign-in/check` | advance | yes | default | Start, Sign in | no |
| 3 | `/account/passkeys/new` | advance | yes | modal | Start, **Sign in** | no |
| 4 | `/account` | replace | yes | default | Start, Sign in | **yes** |

Row 3 is the form's redirect. Check your email was on top of the stack when the form was submitted (row 2 pushed it), and it is already gone when the shell is asked. Reading the library (Hotwire Native iOS 1.3.1) explains every step:

1. **The library pops the form's page.** When a proposal is a redirect that moves from the main session to a destination that opens as a sheet, `Navigator.session(_:didProposeVisit:)` pops the top of the main stack before it routes the proposal, on the assumption that the top is the controller the redirected visit had pushed and would be orphaned. That is true for a link or a typed address that redirects. It is not true for a form: nothing was pushed for the redirect, the top is the page the form is on, and a form's redirect is proposed with `advance` (a link's is proposed with `replace`), which is how the two differ. The library pops "Check your email", and the delegate is asked only afterwards.
2. **Sign in is revealed, and a revealed web screen is restored.** `Session.visitableViewWillAppear` starts a restore visit for a web screen that becomes visible again. Turbo clears its whole snapshot cache when a form that is not a GET succeeds, so the restore has no snapshot to show (and Sign in carries `turbo-cache-control: no-cache` besides) and asks the server: the plain `GET /sign-in`. The person is signed in by now, so the server answers 303 to `/account`.
3. **The redirect of the restore arrives while the sheet is up.** Turbo proposes `/account` with `replace` and a redirected response (row 4). In `NavigationHierarchyController`, a default-context destination that arrives while a sheet is presented dismisses the sheet, and because it replaced a modal context it pushes instead of replacing. The sheet the person was about to see is dismissed, and Account is pushed on top of Sign in (the stack is Start, Sign in, Account).
4. **Back** from Account pops to Sign in, whose restore redirects to Account again, and the library replaces Sign in with it: the loop the Issue reports.

A prototype (not kept) confirmed the cause with the smallest change that tests it: before the sheet is presented, reset the main stack to the start page with the library's own public `clearAll`. The sheet "Add a passkey" then shows over the start page, and the server sees no `GET /sign-in` and no `GET /account` after the code.

**Why the cold-sheet route is expected to be fine.** When the page beneath "Check your email" is the start page (a Sign in shown in a sheet that pushes Check, the cold-sheet path of `navigation.md`), the pop reveals the start page, whose restore asks the server and shows the page, with no redirect, and the sheet appears. Only a Sign in page under the form's page restores into a redirect. This is read from the code, not observed; a UI test covers it (below).

**Another route to the same stack, which this change does not touch.** A signed-out visit to `/account`, which is what the Account button makes, stores a return path (`web/docs/behavior/native-shells.md`, "Passkeys in a shell"), so the typed code lands on Account, not on the offer. That is an `advance` in the default context: the stack becomes Start, Sign in, Check, Account, and Back walks through two pages that each redirect to Account. No trigger below holds. It is named under the known gaps.

## Behavior

On an instance that offers passkeys to the shell, a first sign-in by the typed code, from a Sign in page that was pushed and with no stored return path, shows the offer to add a passkey as a sheet over the start page. The rule is about the sheet, not the offer: any form on a pushed page that redirects to a sheet, with Sign in beneath, opens that sheet the same way. The offer is the only such sheet today.

1. **Where it appears.** The sheet "Add a passkey" slides up over the start page, with Close on its trailing side and no Back and no Account button, as any sheet has. The start page beneath is loaded again as the sheet opens, so it shows the signed-in state. The Sign in and "Check your email" pages are not on the stack: the sign-in they belonged to is finished.
2. **"Not now"** closes the sheet and resets the stack to the start page, as `navigation.md` ("Sheets", "To the start page") already says.
3. **Closing the sheet** with Close or a swipe leaves the start page, with its "Server" button and no Back.
4. **Adding a passkey** is a script on the web page: it asks the server for options, makes the passkey, posts it, clears Turbo's snapshot cache and ends with a Turbo visit to Account with the `replace` action. The shell's library proposes that visit from the sheet; the destination pushes, so the library closes the sheet and pushes Account over the start page, with Back and the Account button. Back returns to the start page, which was flagged when the sheet opened and so loads fresh (`navigation.md`, "Sheets"). Today this cannot be walked on the simulator (`server.md`, "Signing in inside a shell"): the ceremony fails there until the app is associated with the instance (the association work, Issue #243), so the fixture tests carry it.
5. **Back** has nowhere to go from the offer: there is no Back on the sheet, and once the sheet is closed the start page is the only page. On this route a person cannot go back into a finished sign-in.

### What triggers the reset

All three must hold when the shell is asked about a proposal:

- It is a followed redirect proposed with `advance` in the modal context: a form's redirect to a sheet.
- No sheet is presented. A proposal that comes from the sheet's own session has a sheet presented when it arrives, and a form in a sheet that redirects to another sheet stays in the sheet.
- The page now on top of the main stack, after the library's pop, is the current server's Sign in page: its origin and its path exactly `/sign-in`, whatever its query string. The shell reads the top controller's initial address.

"No sheet is presented" is read as the main navigator's root having no presented controller. The check runs inside the modal branch of `handle(proposal:)`, after the Sign in push check (which needs `replace` and so cannot match an `advance`) and before the page beneath is flagged, so the flag lands on the start page the reset leaves on top, not on the Sign in page the reset removes. Then the shell resets the main stack to the start page with a fresh load, and presents the sheet over it.

### What a reset costs

The pages between the start page and Sign in, if any, are dropped. Pages between can exist (a warm sheet opened over a pushed page pushes Sign in over that page), and they are dropped on purpose. The reset has one known outcome (the library's own call ends with a visit of the start page), whereas popping only Sign in reveals whatever lies under it and leaves its restore to settle on its own.

## What must not change

- The cold-sheet sign-in (`navigation.md`, "Sheets"): Sign in inside the sheet, "Check your email" pushed over the start page, and the offer opening over the start page by the library's own routing. No trigger holds (the page beneath is the start page).
- The warm sheet's redirect to Sign in pushes it (`SheetRedirect.pushesSignIn`); the Account button signed out keeps one Sign in page.
- A form that ends on a page that pushes (creating a game) pushes; a form in a sheet that redirects to a page that does not open as a sheet closes the sheet as before.
- A link or typed address that redirects to a sheet (`replace`) keeps the library's pop of the page it pushed.
- A web release that moves Sign in or the offer: the Sign in test no longer matches and the library behaves as it does today. Nothing breaks that is not already broken.
- `path-configuration.json` and its table: no change.

## Mechanism

**Chosen: a rule in `ShellCoordinator.handle(proposal:)`, decided by a pure function, that calls `navigator.clearAll(animated: false)` before it builds the sheet.** The function sits in `SheetRedirect`, beside `pushesSignIn`, and is unit-tested without a navigator. `clearAll` is public library API. It dismisses a presented sheet (none here), pops to the root, and starts a replace visit of the root page, which loads the start page from the server. Whether the restore that Sign in's reveal began has started yet when this runs is not something the library's code shows, and it does not matter: the restore is either never started or cancelled by the root's visit, and in the prototype no `GET /sign-in` and no `/account` redirect arrived. The shell then returns the sheet controller as it does for every modal proposal, and the library presents it over the start page. The page that opened the sheet is flagged as always (`SheetBeneath`).

**Why not the alternatives.**

- *A path rule.* A rule sets a page's context and presentation, never what the library does with the stack. The offer is already a sheet; the fault is what happens beneath it.
- *Stopping the library's pop.* It runs before the delegate. Stopping it means replacing the session's delegate with one of the shell's that forwards eleven methods to the navigator and skips the pop for this one proposal. The library puts its own delegate back whenever it rebuilds a web view after a web content process ends, and a method a later library version adds would silently fall to the protocol's default instead of the navigator's behavior. That is more code and more ways to drift than one rule.
- *Popping only the Sign in page.* It would keep any pages between the start page and Sign in, but the page it reveals starts a restore of its own, whose outcome the shell cannot know (a page that itself redirects would kill the sheet the same way), and it needs a loop where Sign in could be on the stack twice. The reset is one call with one outcome.
- *A web change.* Out of the app's hands (`AGENTS.md`), and the web app's answers are right: a signed-in `/sign-in` redirects to Account.
- *Letting the stack keep Sign in and suppressing the restore.* The shell has no way to tell the restore's redirect from a real one; the flag approach of `pushesSignIn` would guess.

**Known gaps, accepted.**

- The mechanism depends on three facts of the library and Turbo, none of which the shell controls: the pop runs before the delegate is asked; a form's redirect is proposed with `advance`; and a revealed web screen is restored. The new UI tests pin all three against real Turbo: a library or Turbo change that alters one fails them.
- The test for Sign in is the exact path, so a Sign in page reached through a query string, such as a return address, still matches, and a moved one does not (above).
- A form redirect to a sheet from a pushed page with a page other than Sign in beneath is not covered. The offer is the only sheet the bundled rules open from a form on a pushed page, as far as the app's routes and the sheet table show; the web app's forms were not audited one by one.
- The route through the Account button (above) ends on Account with Sign in and Check beneath it. It is not this change's: it needs the web app's landing, or a shell rule for the stored return path, and is raised as its own Issue.
- The emailed link's confirmation form is also a Turbo form that signs the person in, and the pop would reveal "Check your email", whose restore redirects through Sign in to Account: the same stack and the same loss of the sheet. The shell has no associated domains, so the link opens the browser, not the app (`server.md`), and the case does not arise until it does; it is recorded for the association work (Issue #243).

## Tests

Unit tests (`ios/TrucebearerTests/`, Swift Testing), for the decision function in `SheetRedirectTests`:

- Resets: a redirected `advance` proposal in the modal context, no sheet presented, and the top page is Sign in; also with a query string on the top page's address.
- Does not reset: a sheet is presented; the action is `replace`; the proposal is not a redirect (absent response, or a response not redirected); the context is `default`; no top page; the top page is the start page, `/sign-in/check`, another origin's `/sign-in`, or any other path.

UI tests (`ios/TrucebearerUITests/ShellNavigationUITests.swift`), against the fixture server. The fixture gains the pages and answers the real flow needs, and no test-only code is added to the app:

- The start page gains a "Sign in" link to `/sign-in`, as the real start page shows a signed-out visitor "Sign in to host a game". The link is the route to the offer with no stored return path; the Account button is not used for it, because the real web app stores one for it.
- `/sign-in` holds the email form: `POST /sign-in/email` answers 303 to `/sign-in/check`. The responder's `POST` handling today answers 405 to everything but `/games`, so each new `POST` is added to it.
- `/sign-in/check` is "Check your email", with a code form: `POST /sign-in/code` answers 303 to `/account/passkeys/new`, clears the responder's `signedOut` flag (so `/account` and `/games/new` stop redirecting to Sign in) and sets a new flag, "signed in by code". While the new flag is set, `/sign-in` answers 303 to `/account`, as the web app does for a signed-in visitor. The new flag is separate from `signedOut`, which defaults to false, so a rule on `signedOut` would redirect `/sign-in` in tests that never signed in; clearing `signedOut` in the same step keeps the two answers from redirecting to each other. Both pages carry `turbo-cache-control: no-cache` as the web app's do.
- `/account/passkeys/new` is the offer: a heading "Add a passkey", a "Not now" link to `/`, and an "Add a passkey" button whose script calls `Turbo.visit("/account", { action: "replace" })`, as the web page's script does after it registers a passkey.

The tests, in the order they are written. The first five fail today for the Issue's reason:

- **The offer opens as a sheet over the start page.** The start page's "Sign in" link pushes Sign in, the email form pushes Check, the code form opens the sheet. The test takes a baseline of the log's `GET /sign-in` and `GET /account` counts before it submits the code, waits for a positive signal (the start page's load count rises, which is the reset's fresh load), then asserts that the sheet shows "Add a passkey" with Close and no Back and no Account button, and that the counts are unchanged from the baseline. A negative alone could pass before the stray requests are made. This sheet's web view is cold, so the offer is fetched by it; the warm test below renders it from the response.
- **Close leaves the start page.** Closing the sheet shows the start page with its "Server" button, no Back, and the signed-in content loaded.
- **"Not now" leaves the start page**, with no sheet and no Back.
- **Adding a passkey pushes Account over the start page**: launched signed out and reaching the offer through the start page's "Sign in" link, the sheet closes, Account has Back and the Account button, and Back shows the start page, whose load count rises as it loads fresh.
- **The reset applies when Sign in was pushed by the warm sheet's redirect**, a second route to the same stack (`pushesSignIn`): the same offer over the start page. Its sheet web view is warm, so the offer comes from the form's response and is not fetched again.
- **Cold sheet, unchanged.** Launched signed out, "New game" shows Sign in in the sheet; the email form pushes Check over the start page; the code form shows the offer as a sheet; closing it shows the start page. If this test fails before the change, the expectation above is wrong and the spec is revised.
- **Guard: a form that ends on a pushed page still pushes** (`testAFormOpensAsASheet`, `testBackAfterASheetFinishedElsewhereShowsTheCurrentStartPage` and the existing Account and Sign in tests, unchanged and passing).

## Documents

In the pull request that ships it: `docs/navigation.md` (the opening paragraph's list of the shell's own navigation code; "Pushing, and going back", where "A form the web app sends without Turbo loads in place" describes forms the web app now sends through Turbo; "The Account button", "After signing in", which says the web app stores no return path; "Sheets", for where the offer appears and what each exit does, its cold-sheet bullet that points back at the in-place load, and the new rule beside "A sheet's redirect to Sign in is followed in the sheet, or pushed"), `docs/server.md` ("Signing in inside a shell", whose first bullet says the offer loads under "Check your email"), README's manual check where a step walks the sign-in (steps 4, 5 and 7 describe in-place loads), and `CHANGELOG.md` "Unreleased", "Fixed". The documents state the behavior as present-tense facts; this spec's table of proposals and its prototype stay out of them. Before they are rewritten, the other typed-code routes (a stored return path, a code that lands on the start page, "Sign out") are observed on the simulator, so the documents describe what the shell does and not only the offer route. This spec and its plan are deleted there, with the lasting rules folded into `navigation.md`.
