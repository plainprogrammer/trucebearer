# Sign in pushes when a warm sheet redirects to it: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A warm sheet whose page redirects to Sign in pushes Sign in onto the stack, so Back reaches the page beneath, instead of replacing that page.

**Architecture:** `ShellCoordinator.handle(proposal:)` keeps one flag, "a sheet opened and no other proposal has been handled since". A small pure type, `SheetRedirect`, decides from that flag and the proposal whether the proposal is a redirect out of a sheet to Sign in. When it is, `handle` returns `.reject` and routes the same URL as an `advance` visit on the navigator it was given, which pushes.

**Tech Stack:** Swift 6, Hotwire Native iOS 1.3.1, Swift Testing (unit), XCUITest (UI) against the fixture server.

**Spec:** `mobile/docs/specs/258-sign-in-push/spec.md`

## Global Constraints

- Side: `mobile/` only. Never change `web/`. No dependency added.
- The app holds no test-only code; tests change behavior only through the fixture server's state or launch arguments.
- Every `.swift` file starts with the three-line MPL-2.0 notice (`mobile/AGENTS.md`, "Standing rules"). `swift format` defaults; `ios/bin/ci` lints strictly.
- Test first: each behavior's test is written and seen failing before its code.
- UI tests find system controls by position or identifier, never by their English label. Sheets are closed with `dismissSheet` (Close control) except the swipe tests (`testASheetCanBeSwipedDown` and the swiped-sheet Account guard).
- The sign-in path is written once, in `ServerAddress.signInURL`, beside `accountURL`.
- Lasting rules go into `mobile/docs/navigation.md`; no cited spec numbers, no history ("an earlier version did…") in it. The pull request deletes `mobile/docs/specs/258-sign-in-push/`.
- Simulator and `xcodebuild` runs wait for the coordinator's "simulators free"; a full `bin/ci` needs a slot from the coordinator.

## Review Focus

Failure modes the spec implies; each has the test that pins it in the task named.

1. A sheet opened and closed by hand, then a signed-out Account tap: must still replace, one Sign in page (Task 1, the two after-a-closed-sheet tests).
2. A destination that only looks like Sign in: `/sign-in/check`, another origin's `/sign-in`, `/sign-in-help`, a query string on `/sign-in` (Task 3).
3. The served rules turning Sign in into a sheet: the proposal's context is `modal`, so nothing is pushed (Task 3).
4. The first, cold tap followed by a close and a second tap, the exact README step 7 path: the second tap pushes (Task 1).
5. A sheet opened over a page that is itself pushed, not the start page: Back returns to that page (Task 1).

## File Structure

- Create `ios/Trucebearer/Shell/SheetRedirect.swift`: the pure decision.
- Modify `ios/Trucebearer/Server/ServerAddress.swift`: `signInURL`.
- Modify `ios/Trucebearer/Shell/ShellCoordinator.swift`: the flag and the push.
- Create `ios/TrucebearerTests/SheetRedirectTests.swift`; modify `ios/TrucebearerTests/ServerAddressTests.swift`.
- Modify `ios/TrucebearerUITests/FixtureResponder.swift` (the `/games/new` redirect while signed out), `Fixtures/page.html` (a link to New game), `ShellNavigationUITests.swift`.
- Docs: `docs/navigation.md`, `README.md` (step 7), `CHANGELOG.md`.

## Task 1: UI tests, written to fail

**Files:** Modify `ios/TrucebearerUITests/FixtureResponder.swift` (`path == "/account" || path == "/games/new"` while `signedOut`; update its doc comment), `Fixtures/page.html` (add `<p><a href="/games/new">New game</a></p>`), `ShellNavigationUITests.swift`.

**Interfaces:** Consumes the file's `launchAgainstFixture(signedOut:arguments:)`, `startPageLoads`, `waitForRequests`, and the shared `dismissSheet` and `swipeSheetDown`. Produces two private helpers in `ShellNavigationUITests`:

- `warmTheSheet(_ app: XCUIApplication, closing: Close)`, where `enum Close { case control, swipe }`: taps "New game", waits for the "New game" bar (the title is set when the sheet's web view finishes its cold boot, which is what makes the next sheet load warm) and then the "Create" button, and closes the sheet with `dismissSheet` or `swipeSheetDown`.
- `waitForPushedSignIn(_ app: XCUIApplication) -> XCUIElement`: returns the "Sign in" bar once its `BackButton` exists (waits up to 15 s). A Sign in bar with Close and no Back is the sheet animating out, so tests gate on Back, never on request counts.

- [ ] **Step 1:** Add the fixture route and the page link. Add tests, all in `ShellNavigationUITests`:
  - `testAWarmSheetThatRedirectsToSignInPushesIt`: launch signed in; `warmTheSheet(closing: .control)`; `server.signedOut = true`; tap "New game"; `waitForPushedSignIn`; assert it has `account-button` and no `sheet-close-button`; tap Back; assert "Fixture start" with `server-button` hittable and `Start loads: 2` shown, `startPageLoads == 2`.
  - `testAccountOnAPushedSignInLeavesOneSignInPage`: the same setup; on the pushed Sign in, tap `account-button`; wait until the server has logged three `/sign-in` requests (the sheet's, the push's, the Account redirect's); the Sign in bar still has Back (`waitForExistence`, because the pop trails the third request); tap it; "Fixture start" shows.
  - `testTheFirstSheetShowsSignInInsideItAndASecondTapPushesIt`: launch signed out; tap "New game"; the Sign in bar has `sheet-close-button`, no `BackButton`, no `account-button`; `dismissSheet`; tap "New game" again; `waitForPushedSignIn`; Back; "Fixture start" shows.
  - `testASignedOutAccountTapAfterAClosedSheetStillReplaces` and `testASignedOutAccountTapAfterASwipedSheetStillReplaces`: launch signed in; `warmTheSheet` with `.control`, respectively `.swipe`; `server.signedOut = true`; tap the start bar's `account-button`; `waitForPushedSignIn` (the library's replace leaves Sign in over the start page, with Back); Back lands on "Fixture start" and the stack has no second Sign in or Account page.
  - `testAWarmSheetOverAPushedPageReturnsToThatPage`: launch signed in; `warmTheSheet(closing: .control)`; tap "Second page"; wait for its bar; `server.signedOut = true`; tap its "New game"; `waitForPushedSignIn`; Back lands on the "Second page" bar.
- [ ] **Step 2:** Reword the comments that say one test swipes: in `ShellNavigationUITests.swift` and in `ShellUITestHelpers.swift` (`swipeSheetDown`), they now say that `testASheetCanBeSwipedDown` and the swiped-sheet Account guard are the tests that swipe. (The CHANGELOG sentence is reworded in Task 5.)
- [ ] **Step 3:** `ios/bin/ci build`, then, from `mobile/ios`, run each new test through the same `xcodebuild` flags `bin/ci` uses (its `scheme` function: project, scheme, destination, `CODE_SIGNING_ALLOWED=NO`), with `test-without-building -derivedDataPath DerivedData -only-testing:TrucebearerUITests/ShellNavigationUITests/<name>`. Expected today: `testAWarmSheet…PushesIt` fails at `waitForPushedSignIn` (no Back: the start page was replaced); `testAccountOnAPushedSignIn…` fails the same way; `testTheFirstSheet…SecondTapPushesIt` fails at its second `waitForPushedSignIn`; `testAWarmSheetOverAPushedPage…` fails at its final assertion only (today Sign in replaces "Second page", so Sign in has a Back that lands on the start page, not on "Second page"); the two after-a-closed-sheet tests pass already (guards). Record the failure messages: the pull request quotes the warm test's.
- [ ] **Step 4:** Commit "Test that a warm sheet's redirect to Sign in keeps Back" (the failing tests are expected at this commit; Task 4 makes them pass).

## Task 2: `ServerAddress.signInURL`

**Files:** Modify `ios/Trucebearer/Server/ServerAddress.swift` (beside `accountURL`), `ios/TrucebearerTests/ServerAddressTests.swift` (beside `accountURLIsTheOriginFollowedByAccount`).

**Interfaces:** Produces `var signInURL: URL` on `ServerAddress`: the origin followed by `/sign-in`.

- [ ] **Step 1:** Add the test `signInURLIsTheOriginFollowedBySignIn` with the same input table as the account test, expecting each origin plus `/sign-in`.
- [ ] **Step 2:** Run `ios/bin/ci build`; expect a compile failure (no `signInURL`).
- [ ] **Step 3:** Add `var signInURL: URL { url(path: "/sign-in") }` with a doc comment: the page the web app redirects a signed-out visitor to; the shell names the path to recognise that redirect, and if a web release moves it the shell falls back to the library's replace (`docs/navigation.md`, "Sheets").
- [ ] **Step 4:** `ios/bin/ci build`; expect the unit tests to pass.
- [ ] **Step 5:** Commit "Name the sign-in address beside the account address".

## Task 3: `SheetRedirect`, the decision

**Files:** Create `ios/Trucebearer/Shell/SheetRedirect.swift`, `ios/TrucebearerTests/SheetRedirectTests.swift`.

**Interfaces:** Consumes `ServerAddress.signInURL`. Produces

```swift
enum SheetRedirect {
  /// True when `proposal` is a followed redirect, proposed with `replace`, in the default
  /// context, to the sign-in page, and a sheet opened since the last proposal.
  static func pushesSignIn(_ proposal: VisitProposal, sheetOpened: Bool, signIn: URL) -> Bool
}
```

The destination matches when scheme, host, port and path equal `signIn`'s; the query string is ignored. Proposals are built in tests with `VisitProposal(url:options:properties:)`, `VisitOptions(action: .replace, response: VisitResponse(statusCode: 200, redirected: true))` and `properties: ["context": "modal"]` where the context matters.

- [ ] **Step 1:** Write `SheetRedirectTests` (Swift Testing, `@MainActor` not needed). Pushes: flag set, redirected `replace`, default context, `signIn` itself; the same with `?next=1`. Does not push, one test each: flag clear; action `advance`; `response` nil; `redirected` false; context `modal`; `/sign-in/check`; `/sign-in-help`; another origin's `/sign-in`; the start page URL.
- [ ] **Step 2:** `ios/bin/ci build`; expect a compile failure (no `SheetRedirect`).
- [ ] **Step 3:** Implement `SheetRedirect.pushesSignIn` as above with a doc comment citing `docs/navigation.md`, "Sheets".
- [ ] **Step 4:** `ios/bin/ci build`; expect the unit tests to pass.
- [ ] **Step 5:** Commit "Decide when a redirect out of a sheet should push Sign in".

## Task 4: Wire the coordinator

**Files:** Modify `ios/Trucebearer/Shell/ShellCoordinator.swift`.

**Interfaces:** Consumes `SheetRedirect.pushesSignIn(_:sheetOpened:signIn:)`, `ServerAddress.signInURL`. Adds `private var sheetOpenedSinceLastProposal = false`.

- [ ] **Step 1:** In `handle(proposal:from:)`, first read the flag into a local and clear it; if `SheetRedirect.pushesSignIn(proposal, sheetOpened: local, signIn: store.current.signInURL)`, call `navigator.route(proposal.url, options: VisitOptions(action: .advance))` on the `navigator` parameter and return `.reject`. In the modal branch, set the flag after building the sheet. In `start()`, clear the flag (a new navigator has no sheet). Add doc comments: why a path rule cannot do this, why the push is a re-route, and the flag's known gaps (`docs/navigation.md`, "Sheets").
- [ ] **Step 2:** `ios/bin/ci build`; run the Task 1 tests; expect all pass. If the warm-push test still fails with the sheet-origin proposal not reaching the decision (flag clear), stop and return to the spec; do not add a second signal.
- [ ] **Step 3:** Run the suites that exercise navigation: `ios/bin/ci ui-suite ShellNavigationUITests` and `ServedRulesUITests`; expect pass, including the three tests the spec lists as unchanged.
- [ ] **Step 4:** `swift format lint --strict` via `ios/bin/ci build`'s checks. Commit "Push Sign in when a warm sheet redirects to it".

## Task 5: Documents, and retire the spec

**Files:** Modify `docs/navigation.md`, `README.md`, `CHANGELOG.md`; delete `docs/specs/258-sign-in-push/`.

- [ ] **Step 1:** `docs/navigation.md`: the opening paragraph's list of the shell's own navigation code gains "and the push of Sign in when a warm sheet redirects to it"; "Sign-in pushes" gains the warm-sheet case; the Account button's "One page" and "Not on a sheet" paragraphs stay true (check each sentence that says the redirect replaces); rewrite "A sheet follows a redirect, in one of two ways" as present-tense facts: cold first load follows the redirect inside the sheet; a warm sheet's redirect to Sign in pushes Sign in over the page beneath, with Back and the Account button; the start page beneath loads fresh on Back; what the push covers and leaves to the library (the spec's "How narrow it is"); the path is the shell's own, not a stable web path, with the fallback to the library's replace; the flag's known gaps in one sentence each. Remove "Issue #258". Remove the sentence that says the shell adds only the Close control and the fresh-page flag to the library's behavior.
- [ ] **Step 2:** `README.md` step 7: the second tap now pushes Sign in with Back and the Account button; Back reaches the start page with its "Server" button and loads fresh; the sign-in email then pushes "Check your email" on top; the typed code loads the start page under it. Drop the Issue reference. Keep **Record**.
- [ ] **Step 3:** `CHANGELOG.md`, "Unreleased", "Fixed": one entry for #258, and the entry about the swipe ("One test keeps the swipe") is reworded to say two tests keep it.
- [ ] **Step 4:** `git rm -r mobile/docs/specs/258-sign-in-push`; check `grep -rn "#258" mobile/` leaves only the changelog.
- [ ] **Step 5:** Commit "Document the sign-in push and retire its spec".

## Task 6: Manual check, full suite, review, pull request

- [ ] **Step 1:** Walk README step 7 in the simulator against a local `web/` server (`mobile/README.md`, "In the simulator, against a local server"); record what is seen, with screenshots, for the pull request.
- [ ] **Step 2:** With a slot from the coordinator, run the full `mobile/ios/bin/ci`; send "slot released" with the SHA and result.
- [ ] **Step 3:** Merge `origin/main` if it moved. Read-only Fable review of the implementation (diff, spec in git history, `navigation.md`); handle findings.
- [ ] **Step 4:** Push, open a draft pull request (body: the failing-first quote, the manual walk, the Fable outcome; ends with the Claude Code line), wait for green CI, `gh pr ready`, assign `@me`, and send `worker_done`.

## Self-review

Spec coverage: behavior and narrowness (Tasks 3 and 4; tests in Tasks 1 and 3), the path not relied on (Task 2, doc in Task 5), cold case unchanged (Task 1), what must not change (Task 4 step 3), documents (Task 5). Names agree across tasks: `signInURL`, `SheetRedirect.pushesSignIn(_:sheetOpened:signIn:)`, `sheetOpenedSinceLastProposal`, `warmTheSheet`.
