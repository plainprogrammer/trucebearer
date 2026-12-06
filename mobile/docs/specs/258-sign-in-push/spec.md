# Sign in pushes when a warm sheet redirects to it

Issue #258. Side: `mobile/`, iOS now, Android when it is built (`docs/android.md`). The maintainer chose the Issue's second option: the shell keeps the start page.

## The problem

A signed-out person taps "Create a game". `/games/new` is a sheet whose page redirects to Sign in.

- **The first time since launch** (or since the server last changed) that a sheet loads a page, its web view has not booted Turbo yet. The library loads the page as a cold boot, the web view follows the redirect itself, and the sheet shows Sign in. No visit is proposed, so the shell is not involved. This is fine and stays as it is.
- **Once the sheet's web view has loaded a page**, Turbo does the fetch. It follows the redirect and proposes a visit to `/sign-in` with the `replace` action and `response.redirected` true. The library (`Navigator.session(_:didProposeVisit:)`) sees a redirect from the modal session to a page that does not open as a sheet, dismisses the sheet, and routes the proposal. `replace` rewrites the top of the main stack, which is the start page. The person is left on Sign in with no Back and, because it is not the start page, no "Server" button.

What the shell can see when the replace proposal reaches `ShellCoordinator.handle(proposal:)` (observed in the simulator against the fixture server on Hotwire Native iOS 1.3.1):

| Signal | Value at the proposal |
|---|---|
| `proposal.options.action`, `proposal.options.response?.redirected` | `replace`, `true` |
| `proposal.context` | `default` (Sign in is not a sheet) |
| Presented view controller of the main stack | none: the sheet is already dismissed |
| `navigator.modalSession.activeVisitable`, and the modal web view's URL | nil, and the sheet's original address (`/games/new`), not the destination |
| `navigator.modalRootViewController.viewControllers` | still holds the sheet that was dismissed |

Nothing in the proposal says which session it came from. The Account button's signed-out redirect (`/account` to `/sign-in`) arrives as the same kind of proposal from the main session, and it must keep replacing: the library's replace is what keeps one Sign in page there (`navigation.md`, "The Account button").

## Behavior

When a sheet's page redirects, the library has dismissed the sheet, and the destination is the Sign in page, the shell pushes Sign in onto the main stack instead of letting the library replace the page beneath. The result:

1. The stack is the page the person tapped from (the start page), then Sign in. Sign in has the platform's Back and the Account button, as any pushed page has.
2. Back returns to the page beneath. On the start page the "Server" button shows. That page was flagged when the sheet opened, so it loads fresh when Back reveals it (`navigation.md`, "Sheets"), and shows the signed-in state if the person signed in meanwhile.
3. Sending the sign-in email pushes "Check your email" on top. The typed code loads the start page under that screen. Back goes to Sign in, then the start page.

### What is "Sign in"

The destination counts as Sign in when its origin is the current server's and its path is exactly `/sign-in`, ignoring any query string. The web app's later steps (`/sign-in/check` and the rest) never arrive as a redirect out of a sheet, so they are not listed.

**The shell does not rely on this path.** `docs/architecture.md`, "What a shell relies on from the app", lists three things the app keeps stable, and a sign-in path is not one of them. `/sign-in` is the second web path the shell names in code, beside `/account` (`ServerAddress.accountURL`), and both sit in `ServerAddress`: a new `signInURL` is the one place the sign-in path is written. If a web release moves Sign in elsewhere, the redirect's destination no longer matches, the shell falls back to the library's replace, which is the behavior before this change, and nothing breaks. `navigation.md` says so.

### How narrow it is

The shell changes the outcome for one case only: a warm sheet redirected to `/sign-in`. Everything else out of a sheet is the library's behavior, unchanged:

- A form that finishes on another page (creating a game, `POST /games` then the host page) is proposed with the `advance` action, so it already pushes. The shell's condition requires `replace`, so it is untouched.
- A redirect to a page that opens as a sheet stays in the sheet.
- A redirect out of a warm sheet to any other page that pushes (for example the page beneath, or the game page) keeps replacing the page beneath. The Issue reports no harm there, and a push would pile a second copy of the page beneath onto the stack.
- The first-tap, cold case is unchanged: no proposal exists, so the sheet shows Sign in with Close and no Back or Account button. The spec does not argue for changing it. After the person closes that sheet, their next tap is warm and pushes.
- Redirects in the main stack (the Account button signed out, a pushed page sending a signed-out visitor to Sign in) keep the library's replace.

## Mechanism

**Chosen: `ShellCoordinator.handle(proposal:)`, with a record that a sheet opened and no other proposal has been handled since.** The sign-in page cannot be given a rule that keeps Back, because a path rule sets a page's context, presentation and similar properties and never the visit's action, and the action is what makes the library replace. A rule would also apply to every route to Sign in, including the main-stack redirects that must replace.

How it works:

- The coordinator holds one flag, `sheetOpenedSinceLastProposal`. `handle(proposal:)` reads and clears it first, for every proposal. When it accepts a modal proposal (a sheet or a step inside one) it sets the flag again.
- A redirect out of a sheet is the next proposal the coordinator handles after the sheet's own, because the sheet's visit is the only visit the shell has proposed that has not finished. A main-stack redirect (the Account button, a pushed page's redirect) is always preceded by the proposal that started its visit, which clears the flag, so by the time the redirect arrives the flag is clear.
- A pure function decides: push when all of these hold: the flag was set, the action is `replace`, `response.redirected` is true, the context is `default` (Sign in is not a sheet under the rules in force), and the destination is Sign in as defined above. It lives in its own small type, like `SheetBeneath`, so it is unit-tested without a navigator.
- To push, `handle(proposal:)` returns `.reject` and calls `route` on the `navigator` it was given, with `VisitOptions(action: .advance)`. The nested proposal has no redirect response, so it passes the decision unchanged and is built as a pushed page. The library does nothing after `.reject` (it returns when no controller is built), so the nested route is the only navigation. The sheet is already dismissed when the proposal arrives, so the push lands on the main stack. The page is fetched again by the main session; the one extra request is the price of a push.
- The library's own stack rules still apply to the pushed proposal, as `navigation.md` says they do: if Sign in is already on top it is replaced by itself, and if Sign in is the page beneath the top the stack pops to it. Neither is a duplicate Sign in.

No render signal is used. Turbo renders a redirected response before it proposes the redirect, and the web view's render message can reach the sheet while it is still animating out, so "has not rendered" is not a reliable mark of the redirecting sheet.

**Why not the alternatives.** The shell cannot subclass the navigator, and the redirect method sits in an extension that cannot be overridden. Accepting the replace and then rebuilding the stack by hand would put the start page back after it was torn down, with a visible flash. A web change (Issue option 3) is not pursued.

**The flag's known gaps, accepted.**

- A sheet closed by hand (Close or a swipe) leaves the flag set until the next proposal. Every navigation the person starts passes through `handle(proposal:)`, which clears it, so the flag cannot outlive the person's next tap. Two things start a visit with no proposal, so the flag is still set when their redirect arrives: a Back restore (a person closes a sheet, goes Back to a page below it that is not in Turbo's cache, and that page redirects to Sign in), and a refresh of the page already showing, such as the results page's live refresh arriving signed out while a sheet was opened over it. In both the redirect pushes Sign in over the page, where the library would have replaced it. Sign in is still reachable and has its Back; the cost is one extra page in a very rare path, and no state is lost.
- The mechanism depends on the library dismissing the sheet before it calls the delegate, and on Turbo proposing a followed redirect with `replace` and a redirected response (Hotwire Native iOS 1.3.1, and the Turbo build the served web release loads). The warm UI test pins both: a change in either fails it.

## What must not change

- Cold first sheet: Sign in inside the sheet, with Close.
- The Account button signed out: one Sign in page, one Back to the page the person was on (`testSignedOutAccountRedirectReplacesInsteadOfPushing`, `testTappingAccountOnSignInStaysOnOnePage`).
- A sheet form that ends on a pushed page, with Back loading the page beneath fresh (`testBackAfterASheetFinishedElsewhereShowsTheCurrentStartPage`).
- The Account button on a sheet: none.
- `path-configuration.json` and its table: no change.

## Tests

Unit tests (`ios/TrucebearerTests/`, Swift Testing), for the decision function:

- Pushes: the flag set, a redirected `replace` proposal in the `default` context, destination `/sign-in`; also with a query string.
- Does not push: the flag clear; the action is `advance`; the response is not a redirect, or absent; the context is `modal`; another origin's `/sign-in`; `/sign-in/check`; any other path; the start page.

UI tests (`ios/TrucebearerUITests/`, `ShellNavigationUITests`), against the fixture server, which gets one change: while `signedOut` is true, `/games/new` answers `303 See Other` to `/sign-in`, as `/account` does. The test changes the fixture's state in the server it controls, so no launch argument is needed.

- **Warm push.** (Written first; it must fail on the current code because Sign in has no Back, and the pull request says so.) Signed in, open "New game", wait until its page has loaded (its "Create" button shows, so the sheet's web view is warm and the test does not silently take the cold path), close the sheet, sign the fixture out and tap "New game" again. Sign in shows pushed, with Back and the Account button and no Close. The start page's request count then reads 1; Back lands on the start page with its "Server" button, and the count reads 2 once it has loaded fresh (the page was flagged when the sheet opened). Written first, it fails today: no Back.
- **Account on the pushed Sign in.** On the pushed Sign in page, the Account button leaves one Sign in page (the library pops to it), and Back from there reaches the start page.
- **Cold, then warm.** Launched signed out, the first tap shows Sign in inside the sheet, with Close, no Back and no Account button. Closed, the second tap pushes Sign in with Back, as in README step 7.
- **False-positive guard.** After a sheet was opened and closed by hand (the Close control in one test run, the swipe in another), a signed-out Account tap still replaces: one Sign in page, Back to the start page.
- Unchanged and still passing: `testSignedOutAccountRedirectReplacesInsteadOfPushing`, `testTappingAccountOnSignInStaysOnOnePage`, `testBackAfterASheetFinishedElsewhereShowsTheCurrentStartPage`.

The "Check your email" step and the typed code have no fixture page; they are walked in the manual check (README step 7), not here.

## Documents

In the pull request that ships it: `docs/navigation.md` (its opening paragraph, which lists the shell's own navigation code and gains this case; "Sign-in pushes"; "A sheet follows a redirect", which drops its reference to the Issue; and the Account button's "One page" and "Not on a sheet" paragraphs where they describe the replace), README step 7 (also without the Issue reference), and CHANGELOG "Unreleased", "Fixed". This spec and its plan are deleted there, with the lasting rules folded into `navigation.md`.
