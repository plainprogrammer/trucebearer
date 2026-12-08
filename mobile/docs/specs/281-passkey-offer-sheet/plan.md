# After signing in, no sign-in page stays beneath the destination: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** After a form on a sign-in page redirects away from the sign-in pages, the iOS shell leaves no Sign in or "Check your email" page beneath the destination, whether the destination is a sheet or a page that pushes.

**Architecture:** A pure function in `SheetRedirect` decides, from the proposal and the main stack's pages, whether to do nothing, reset the stack to the start page (sheet destination), or replace the top page after dropping the sign-in pages beneath it (pushed destination). `ShellCoordinator.handle(proposal:)` carries the decision out with `Navigator.clearAll` or `setViewControllers` plus a nested `replace` route.

**Tech Stack:** Swift 6, Hotwire Native iOS 1.3.1, Swift Testing (unit), XCUITest against the fixture server (UI).

**Spec:** `mobile/docs/specs/281-passkey-offer-sheet/spec.md` (read it first; this plan does not repeat its reasoning).

## Global Constraints

- Side: `mobile/` only. Never change `web/`.
- Every `.swift` file starts with the three-line MPL-2.0 notice (`mobile/AGENTS.md`). `swift format lint --strict` must pass (`swift format --in-place --recursive ios` fixes most findings).
- The app holds no test-only code; tests change behavior only through launch arguments and the fixture server. UI tests find system controls by identifier or position, never by English label; the app's own strings (and the fixture's) may be matched.
- No copied library code or rules text; no spec number in code, tests or docs. Comments point at `mobile/docs/navigation.md` by section.
- "Trucebearer" is one word; nothing is named after "Diplomacy" or "Dip".
- Tests first: each behavior's test is written and seen to fail for the stated reason before its code.
- Targeted test runs need no slot. A full `mobile/ios/bin/ci` needs a slot from the coordinator (`orca orchestration ask`, then "slot released" with the SHA and result). Simulator: `iPhone 17` only.
- Commit per task, each message ending with the line `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. One git operation per shell call.

## Review Focus

Inputs the spec implies that no single task's headline test covers, most likely first:

1. A cold-sheet sign-in that lands on a page that pushes: the stack is only Start, Check, and the rule must leave Start, Account (Task 3, `testAColdSheetSignInLandingOnAccountReplacesCheck`; unit case "first page always kept" in Task 1).
2. Sign in's own steps: the email form's redirect to `/sign-in/check` and "Send again" back to it must not trigger (Task 1 `unchanged` cases, Task 3 `testSignInsOwnStepsKeepBack`).
3. The start page as the landing (`/`) must not be loaded a second time by the rule (Task 3 `testTheStartPageAsTheLandingIsNotLoadedAgain`).
4. A form inside a sheet that redirects while a sheet is presented must stay the library's (Task 1 `unchanged` case "sheet presented").
5. A path that only begins with the same letters as Sign in (`/sign-in-help`) and another origin's `/sign-in` must not count as sign-in pages (Task 1).

---

## File Structure

- Modify `mobile/ios/Trucebearer/Shell/SheetRedirect.swift`: add `StackPage`, `SignInReset`, `signInReset(...)`, `isSignInPage(...)`.
- Modify `mobile/ios/Trucebearer/Shell/ShellCoordinator.swift`: act on the decision in `handle(proposal:)`.
- Modify `mobile/ios/TrucebearerTests/SheetRedirectTests.swift`: the unit-test table.
- Modify `mobile/ios/TrucebearerUITests/FixtureResponder.swift`, `FixtureServer.swift`; create `Fixtures/sign-in-check.html`, `Fixtures/passkeys-new.html`; modify `Fixtures/sign-in.html`, `Fixtures/index.html`.
- Modify `mobile/ios/TrucebearerUITests/ShellUITestHelpers.swift` (shared request-count helpers, moved out of `ShellNavigationUITests`), `ShellNavigationUITests.swift` (use them).
- Create `mobile/ios/TrucebearerUITests/SignInRedirectUITests.swift`: a new suite; `bin/ci` lists suites from the source, so nothing else is edited.
- Docs, last: `mobile/docs/navigation.md`, `mobile/docs/server.md`, `mobile/README.md`, `mobile/CHANGELOG.md`; delete `mobile/docs/specs/281-passkey-offer-sheet/`.

---

### Task 1: The decision function

**Files:**
- Modify: `mobile/ios/Trucebearer/Shell/SheetRedirect.swift`
- Test: `mobile/ios/TrucebearerTests/SheetRedirectTests.swift`

**Interfaces:**
- Produces, in `SheetRedirect.swift` (internal):
  - `struct StackPage: Equatable { let initial: URL; let current: URL }` — a main-stack controller's initial address and the address its web view last held (`Visitable.initialVisitableURL`, `currentVisitableURL`).
  - `enum SignInReset: Equatable { case unchanged; case resetToStart; case replaceTop(keeping: [Int]) }` — `keeping` holds indices into the stack, ascending: the first page, every other page that is not a sign-in page, then the top (no repeats).
  - `SheetRedirect.signInReset(_ proposal: VisitProposal, sheetPresented: Bool, stack: [StackPage?], signIn: URL, start: URL) -> SignInReset` — `nil` entries are controllers that are not web pages; they are never sign-in pages.
  - `SheetRedirect.isSignInPage(_ url: URL, signIn: URL) -> Bool` — same scheme, host and port as `signIn`, and path equal to `signIn`'s path or beginning with it followed by `/`; the query string is ignored.

- [ ] **Step 1: Write the failing tests** in `SheetRedirectTests` (a `// MARK:` group or an extension, using the file's `proposal(...)` helper; add a `stack` helper that builds `StackPage` values from path strings on `http://127.0.0.1:59999`). Tests, named for the behavior, with the spec's values:
  - `resetToStart`: redirected `advance` proposal to `/games/new` with `properties: ["context": "modal"]`, `sheetPresented: false`, stack `[/, /sign-in]` ⇒ `.resetToStart`; the same to `/account/passkeys/new`; a modal destination with top `/sign-in/check` ⇒ `.resetToStart` (the emailed-link shape); a top page whose initial is `/account` and current is `/sign-in` ⇒ `.resetToStart`; a top page `/sign-in?x=1` ⇒ `.resetToStart`.
  - `replaceTop`: redirected `advance` to `/account` (default context), stack `[/, /sign-in/check]` ⇒ `.replaceTop(keeping: [0, 1])`; stack `[/, /account(initial)+/sign-in(current), /sign-in/check]` ⇒ `.replaceTop(keeping: [0, 2])`; stack `[/, /page, /sign-in, /sign-in/check]` ⇒ `.replaceTop(keeping: [0, 1, 3])`; a first page whose current address is `/sign-in` is still kept (`keeping` starts with 0); top `/sign-in/link` ⇒ `.replaceTop`; a second Sign in beneath the top is dropped: `[/, /sign-in, /sign-in/check, /sign-in, /sign-in/check]` ⇒ `keeping: [0, 4]`; a one-page stack whose only page is a sign-in page, with a redirected `advance` default-context proposal ⇒ `keeping: [0]`; destination `/game` with the `default` context likewise.
  - `unchanged` (one test each; the name avoids `Optional.none`): `sheetPresented: true`; action `.replace`; `response: nil`; response not redirected; empty stack; top page is `/`, `/account` (stack `[/, /sign-in, /account]`, which proves a sign-in page beneath a non-sign-in top does nothing), `/sign-in-help`, `http://127.0.0.1:59998/sign-in` (another port), a `nil` entry; destination `/sign-in/check` from top `/sign-in`; destination `/sign-in` from top `/sign-in/check`; destination `/sign-in/check?x=1` from top `/sign-in`; destination `/` (the start page); the Account proposal with `properties: ["presentation": "pop"]` and stack `[/, /sign-in/check]`.
  - `isSignInPage`: `/sign-in`, `/sign-in/check`, `/sign-in/link?token=1`, `/sign-in?x=1` are; `/sign-in-help`, `/signin`, `/account`, `/` and another origin's `/sign-in` are not.
- [ ] **Step 2: Run them and see them fail to compile (missing types).**
  Run: `cd mobile/ios && xcodebuild test -project Trucebearer.xcodeproj -scheme Trucebearer -destination "platform=iOS Simulator,name=iPhone 17" CODE_SIGNING_ALLOWED=NO -only-testing:TrucebearerTests/SheetRedirectTests 2>&1 | grep -E "error:|TEST (SUCCEEDED|FAILED)"`
  Expected: build errors naming `StackPage`, `SignInReset`, `signInReset`.
- [ ] **Step 3: Implement the types and the two functions** in `SheetRedirect.swift`. `signInReset` answers `.unchanged` unless all hold: `!sheetPresented`; `proposal.options.action == .advance`; `proposal.options.response?.redirected == true`; the stack is not empty and its last entry is a non-nil `StackPage` with `initial` or `current` a sign-in page; `proposal.url` is neither a sign-in page nor equal to `start`; and `proposal.presentation == .default` (a served rule with another presentation is left to the library). It then answers `.resetToStart` for `proposal.context == .modal`, else `.replaceTop(keeping:)` as defined above. Doc comments point at `mobile/docs/navigation.md`, "Sheets", and say a path rule cannot do this (as `pushesSignIn`'s does).
- [ ] **Step 4: Run the unit tests; all pass.** Same command as Step 2. Expected: `** TEST SUCCEEDED **`, and `SheetRedirectTests` shows the old tests plus the new ones.
- [ ] **Step 5: Format and commit.**
  Run: `cd mobile/ios && swift format lint --strict --recursive Trucebearer TrucebearerTests` (expect no output), then `git add mobile/ios/Trucebearer/Shell/SheetRedirect.swift mobile/ios/TrucebearerTests/SheetRedirectTests.swift` and commit "Decide when a sign-in form's redirect leaves sign-in pages on the stack".

---

### Task 2: The fixture's sign-in flow

**Files:**
- Modify: `mobile/ios/TrucebearerUITests/FixtureResponder.swift`, `FixtureServer.swift`, `ShellUITestHelpers.swift`, `ShellNavigationUITests.swift`
- Modify: `Fixtures/index.html`, `Fixtures/sign-in.html`
- Create: `Fixtures/sign-in-check.html`, `Fixtures/passkeys-new.html`, `SignInRedirectUITests.swift` (a first test only)

**Interfaces:**
- Produces on `FixtureResponder` and `FixtureServer`: `var codeLandsOn: String { get set }` (default `"/account/passkeys/new"`: where `POST /sign-in/code` redirects).
- Produces in `ShellUITestHelpers.swift`, in the existing `extension XCTestCase`: `func requestCount(to path: String, in server: FixtureServer) -> Int` (log lines containing `GET <path> HTTP/1.1 -> `), `func startPageLoads(_ server: FixtureServer) -> Int` and `@MainActor func waitForRequests(to path: String, count: Int, server: FixtureServer, file:line:)`, both moved unchanged in behavior out of `ShellNavigationUITests`, whose private copies (`startPageLoads`, `waitForRequests`, near its top) are deleted so the names do not clash; it then calls the shared ones.
- Fixture pages and answers (all `Cache-Control: no-store` as the responder does): `GET /sign-in/check` (title "Check your email", a form with a prefilled hidden `code` value and a "Check code" submit button posting to `/sign-in/code`; no test types into a web field) and `GET /account/passkeys/new` (heading "Add a passkey", a "Not now" link to `/`, and an "Add a passkey" button whose script calls `Turbo.visit("/account", { action: "replace" })`); both with `<meta name="turbo-cache-control" content="no-cache">`. `/sign-in` gains the same meta and a form with a prefilled hidden `email` value and an "Email me a link" submit button posting to `/sign-in/email`. `index.html` gains `<p><a href="/sign-in">Sign in</a></p>`. `POST /sign-in/email` answers `303` to `/sign-in/check`. `POST /sign-in/code` answers `303` to `codeLandsOn`, sets `signedOut = false` and sets a new private flag "signed in by code". While that flag is set, `GET /sign-in` answers `303` to `/account`. The responder's POST handling answers 405 to every other POST except `/games`, as today.

- [ ] **Step 1: Write the failing test** `testSignInsOwnStepsKeepBack` in `SignInRedirectUITests` (a `final class SignInRedirectUITests: XCTestCase {` suite with a `launchAgainstFixture(signedOut:codeLandsOn:)` helper like `ShellNavigationUITests`'s and a `submitEmail(_ app:)` helper): launch signed out, tap the start page's "Sign in" link, wait for the "Sign in" bar with a Back button, tap "Email me a link" (under `app.webViews`), wait for the "Check your email" bar, assert it has a Back button, tap Back, assert the "Sign in" bar shows.
- [ ] **Step 2: Run it; it fails** (no "Sign in" link on the start page).
  Run: `... -only-testing:TrucebearerUITests/SignInRedirectUITests/testSignInsOwnStepsKeepBack`. Expected: `** TEST FAILED **` at the first tap, "No matches" for the link.
- [ ] **Step 3: Implement the fixture changes and the helper move** as listed under Interfaces. Run `ShellNavigationUITests` once afterwards to prove the move and the new start-page link changed nothing: `... -only-testing:TrucebearerUITests/ShellNavigationUITests` — all 23 pass.
- [ ] **Step 4: Run the new test; it passes.**
- [ ] **Step 5: Commit** "Give the fixture server a sign-in flow that ends where a test says".

---

### Task 3: The UI tests that fail today

**Files:**
- Modify: `mobile/ios/TrucebearerUITests/SignInRedirectUITests.swift`

**Interfaces:**
- Consumes: Task 2's fixture and helpers; `dismissSheet(_:in:)`, `waitForPushedSignIn`-style waiting (copy the few lines; the original is private to `ShellNavigationUITests`).
- Also: a sheet's bar is found as `app.navigationBars.containing(.button, identifier: "sheet-close-button").firstMatch`, never by title, because the bar can still read "Sign in" after a Sign in sheet; `dismissSheet` takes that element.
- Produces, in `SignInRedirectUITests`: `submitEmail(_ app: XCUIApplication)` (taps "Email me a link" under `app.webViews`, so the nav bar's Back button labelled "Sign in" is never matched, and waits for the "Check your email" bar), `submitCode(_ app: XCUIApplication)` (taps "Check code" under `app.webViews`), `signInThroughTheLink(_:)` (taps the start page's "Sign in" link, `submitEmail`, `submitCode`) and `submitSignInForms(_:)` (`submitEmail`, `submitCode`). Baselines of request counts are taken between `submitEmail` and `submitCode`, because the link tap and the email form make `GET /sign-in` and `GET /sign-in/check` themselves.

- [ ] **Step 1: Write the tests**, each with the assertions listed; every wait names its positive signal before any negative assertion.
  - `testTheOfferOpensAsASheetOverTheStartPage`: `codeLandsOn` default; tap the "Sign in" link, `submitEmail`; baselines `requestCount` of `/sign-in` and `/account` taken now, before the code is submitted; `submitCode`; `waitForRequests(to: "/", count: 2, ...)` (the reset's load); the `Add a passkey` bar exists with `sheet-close-button`, without `BackButton` and `account-button`; both counts equal their baselines.
  - `testClosingTheOfferLeavesTheStartPage`: after the above, `dismissSheet`; the "Fixture start" bar exists with `server-button` hittable and no `BackButton`.
  - `testNotNowOnTheOfferLeavesTheStartPage`: tap the `Not now` link in the sheet; the sheet bar is gone; "Fixture start" bar with `server-button`, no `BackButton`.
  - `testAddingAPasskeyPushesAccountOverTheStartPage`: tap the `Add a passkey` button; the "Account" bar (the fixture's `/account` title) has `BackButton` and `account-button`; no sheet bar exists; record `startPageLoads`; tap Back; the "Fixture start" bar shows and `waitForRequests` sees `startPageLoads` reach recorded + 1.
  - `testAccountReplacesCheckYourEmail`: `codeLandsOn = "/account"`; tap the link, `submitEmail`; baselines for `/sign-in` and `/sign-in/check` taken now; `submitCode`; the "Account" bar with `BackButton` exists and its Back button's label is "Fixture start" (the fixture's own string; this discriminates before the Back step); no "Sign in" and no "Check your email" bar exists; the two counts equal their baselines; record `startPageLoads`; one Back shows "Fixture start" with `server-button` and no `BackButton`, no "Sign in" or "Account" bar; `waitForRequests` sees `startPageLoads` reach recorded + 1 (it rises at the Back, not before).
  - `testCreateAGameOpensAsASheetOverTheStartPageWhenSignInWasPushedByAWarmSheet`: signed in; open "New game", wait for the `Create` button (the sheet is warm), `dismissSheet`; `server.signedOut = true`; tap "New game"; wait for a "Sign in" bar with `BackButton` (pushed); `codeLandsOn = "/games/new"`; `submitSignInForms`; the `Create` button exists inside the sheet and `sheet-close-button` exists; the "Fixture start" bar exists; `dismissSheet` on the sheet's bar; "Fixture start" with `server-button`, no `BackButton`.
  - `testAColdSheetSignInLandingOnAccountReplacesCheck`: launch signed out, `codeLandsOn = "/account"`; tap "New game"; the "Sign in" bar with `sheet-close-button` (cold: Sign in inside the sheet); `submitSignInForms`; "Account" bar with `BackButton`; no "Check your email" bar; one Back shows "Fixture start".
  - `testAColdSheetSignInStillOpensTheSheetOverTheStartPage` (guard, passes today): the same cold route with `codeLandsOn = "/games/new"`: the `Create` button and `sheet-close-button` exist, "Fixture start" exists; `dismissSheet`; "Fixture start" with `server-button`.
  - `testTheStartPageAsTheLandingIsNotLoadedAgain` (guard, passes today): `codeLandsOn = "/"`; `signInThroughTheLink`; wait for the "Fixture start" bar with no `BackButton`; `waitForRequests(to: "/", count: N, ...)`, wait one second, then assert `startPageLoads(server)` is still N, where N is the value the unchanged app gives: determine it by running the test once on the current code and write it in with a comment saying what it counts.
  - Keep `testSignInsOwnStepsKeepBack` from Task 2.
- [ ] **Step 2: Run the suite against the unchanged app; see the right failures.**
  Run: `... -only-testing:TrucebearerUITests/SignInRedirectUITests`. Expected: the seven tests above that the spec lists as failing today fail (the offer, close, not now, adding a passkey, account, warm Create a game, cold Account) and the three guards pass. The offer test stops at `waitForRequests(to: "/", count: 2)` (no reset load comes); the warm Create a game test fails at the `Create` button missing, or at the start bar after a briefly shown sheet (Account is pushed over Sign in); the Account tests fail at the Back button's label or at the Back step, which lands on "Check your email"; the cold Account test the same. A test that fails for another reason is fixed before going on.
- [ ] **Step 3: Commit** "Test where the stack ends after a sign-in form's redirect".

---

### Task 4: Act on the decision

**Files:**
- Modify: `mobile/ios/Trucebearer/Shell/ShellCoordinator.swift`

**Interfaces:**
- Consumes: `SheetRedirect.signInReset`, `StackPage`, `SignInReset` (Task 1); `ServerAddress.signInURL`, `.startURL`.
- Produces: no new API; `handle(proposal:)` behavior only.

- [ ] **Step 1: Implement in `handle(proposal:)`**, directly after the `SheetRedirect.pushesSignIn` check and before the start-page check: read `let pages = navigator.rootViewController.viewControllers.map { ($0 as? Visitable).map { StackPage(initial: $0.initialVisitableURL, current: $0.currentVisitableURL) } }` and `sheetPresented = navigator.rootViewController.presentedViewController != nil`; then
  ```swift
  switch SheetRedirect.signInReset(proposal, sheetPresented: sheetPresented, stack: pages,
                                   signIn: store.current.signInURL, start: store.current.startURL) {
  case .unchanged: break
  case .resetToStart: navigator.clearAll(animated: false)
  case .replaceTop(let keeping):
    let all = navigator.rootViewController.viewControllers
    navigator.rootViewController.setViewControllers(keeping.map { all[$0] }, animated: false)
    navigator.route(proposal.url, options: VisitOptions(action: .replace, response: proposal.options.response))
    return .reject
  }
  ```
  Do not add `@preconcurrency import HotwireNative` unless the compiler demands it for reading `Visitable`, and say why in a comment if it does. Comments give the reasons (not the history): the library has popped the form's page for a sheet destination and pops nothing for a pushed one; the nested route carries `replace` and so passes the rule unchanged; `clearAll` is the library's one public primitive that ends in a visit of the start page. Update the doc comment on the `sheetOpenedSinceLastProposal` flag only if its text is now wrong (it is not).
- [ ] **Step 2: Run the new suite; all pass.** Same command as Task 3 Step 2 (add `CODE_SIGNING_ALLOWED=NO` to every `xcodebuild` line here, as `bin/ci` does). Expected: every test passes. If one does not, diagnose (do not loosen the test): the spec's mechanism notes say which library facts each test pins.
- [ ] **Step 3: Run the two neighbouring suites** (the library paths this touches): `... -only-testing:TrucebearerUITests/ShellNavigationUITests` (all 23 pass) and the unit target `-only-testing:TrucebearerTests` (all pass).
- [ ] **Step 4: Format check and commit.** `swift format lint --strict --recursive ios` clean; commit "Remove the sign-in pages from the stack when a sign-in form redirects away".

---

### Task 5: Documents, retire the spec, walk it

**Files:**
- Modify: `mobile/docs/navigation.md`, `mobile/docs/server.md`, `mobile/README.md`, `mobile/CHANGELOG.md`
- Delete: `mobile/docs/specs/281-passkey-offer-sheet/` (spec and plan)

- [ ] **Step 1: Bring `origin/main` in** when the coordinator says #284 has merged (`git fetch`, `git merge origin/main`; one git call per shell call; the coordinator gives the number of the pull request to wait for, so confirm it). Re-read `navigation.md` "Pushing, and going back" and "Sheets" and README steps 4, 5, 7, 12 before editing: #284 rewrote them.
- [ ] **Step 2: Edit the documents** (present tense, each fact once with its reason, no history, no spec or Issue number for the rule, no tables of proposals):
  - `navigation.md`: the opening paragraph's list of the shell's own navigation code gains the sign-in reset; "Pushing, and going back": the "A form the web app sends without Turbo loads in place" bullet describes the forms that still load in place (for example "Dismiss") and says the typed code, the emailed link's confirmation and "Sign out" go through Turbo; "The Account button", "After signing in": the web app stores a return path (Account, Create a game, a game) and the offer to add a passkey is the landing only when none is stored, and the stack after sign-in is as the new section says; "Sheets": where the offer appears and what each exit does (Not now, Close, adding a passkey), the cold-sheet bullet no longer pointing at the in-place load, and a new subsection, next to "A sheet's redirect to Sign in is followed in the sheet, or pushed", stating the rule (triggers, the two carry-outs, why one rule, what it leaves alone, the passkey sign-in and emailed-link gaps).
  - `server.md`, "Signing in inside a shell": first bullet says what loads after the typed code and that no sign-in page stays beneath it.
  - `README.md` manual check: step 4's sign-in parts (typed code lands where the web app sends it, no sign-in page left beneath, one Back) and step 7's cold and warm sign-in endings; leave step 5 with the passkey and the "Dismiss" walk to #283.
  - `CHANGELOG.md`, "Unreleased", "Fixed": one entry stating the fixed behavior in the person's terms.
- [ ] **Step 3: Delete the spec folder** (`git rm -r mobile/docs/specs/281-passkey-offer-sheet`) in the same commit as the documents.
- [ ] **Step 4: Leave the note on #283** (`gh issue comment 283 --body '...'`, handles in backticks): this pull request owns the statements about what the stack holds after a sign-in form (navigation.md loads-in-place bullet, "After signing in", the cold-sheet bullet, server.md first bullet, README steps 4 and 7's sign-in parts); #283 keeps the older-release wording, README step 5 and the "Dismiss" walk.
- [ ] **Step 5: Commit** the documents and the deletion ("Document where the stack ends after signing in; retire the spec").
- [ ] **Step 6: Full local suite.** Ask the coordinator for a slot; run `cd mobile/ios && bin/ci`; record the test counts and the SHA; send "slot released" with SHA and result. Expected: green, with the UI-test count equal to the old count plus ten.
- [ ] **Step 7: Walk it in the simulator** (`iPhone 17`, erased first, local `web/` on 3281 with `TRUCEBEARER_IOS_APP_ID` set, no UI-test fixture): the Account route and the warm and cold Create a game routes with a throwaway UI test that is not committed (as the earlier walks did); record the stack and Back for each in the pull request. The offer route is carried by the fixture tests alone (the current web release shows it only when no return path is stored); say so in the pull request.

---

## Self-review (run before Gate B)

- Spec coverage: behavior table rows (offer and exits, Account, warm and cold Create a game, start page, game page, emailed link, passkey sign-in) map to Task 3 tests or the named known gaps; "what must not change" maps to the three guards and the neighbouring suites in Task 4 Step 3; the Documents section and the #283 split map to Task 5.
- The spec's test list had one start-page guard, one cold test on a sheet destination and one on a pushed destination: Task 3 has all three.
- Names used across tasks: `StackPage`, `SignInReset` (`unchanged`, `resetToStart`, `replaceTop(keeping:)`), `signInReset`, `isSignInPage`, `codeLandsOn`, `requestCount`, `startPageLoads`, `waitForRequests`, `submitEmail`, `submitCode`, `signInThroughTheLink`, `submitSignInForms`.
