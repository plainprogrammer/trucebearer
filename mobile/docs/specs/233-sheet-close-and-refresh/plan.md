# Sheet close control and fresh page beneath: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every iOS sheet shows a system Close control, a page that opened a sheet loads fresh when Back next reveals it after a push, and the UI tests dismiss sheets through one deterministic helper.

**Architecture:** `ShellCoordinator.handle(proposal:from:)` returns a new `ShellSheetViewController` (a `HotwireWebViewController` with a system Close bar item) for modal proposals and flags the page on top of the main stack as it does. `ShellPageViewController` remembers the flag and a push-cover record, and just before a Back reveals it calls a closure that clears the Turbo snapshot cache, so the library's restore visit asks the server once.

**Tech Stack:** Swift 6, UIKit, Hotwire Native iOS 1.3.1, Swift Testing (unit), XCUITest (UI), the fixture server in `ios/TrucebearerUITests/`.

**Spec:** `mobile/docs/specs/233-sheet-close-and-refresh/spec.md` (the plan argues from it; read it first).

## Global Constraints

- Every `.swift` file starts with the three-line MPL-2.0 notice (`mobile/AGENTS.md`); `ios/bin/ci` checks it.
- Formatting is `swift format`'s defaults: run `swift format --in-place --recursive /Users/james/orca/workspaces/trucebearer/mobile-233/mobile/ios` before each commit; `swift format lint --strict --recursive` must pass.
- Minimum iOS 17.2, iPhone only, Swift 6 language mode. UI code is `@MainActor`.
- The app holds no test-only code: tests change the app only through launch arguments. UI tests never find a system control by its English label; the Close item is found by the identifier `sheet-close-button`.
- No dependency is added. Never change `web/` or files outside `mobile/`.
- Test first. One commit per task, imperative subject, body saying why, ending with the implementing model's own `Co-Authored-By:` line (Sonnet 5.5 implementers use `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`). One git operation per shell call; use `git -C /Users/james/orca/workspaces/trucebearer/mobile-233`; never `cd` in a compound command.
- Docs are present-tense facts with reasons; no history, no spec or Issue numbers cited as authority in code comments, tests or system documents (root `AGENTS.md`, "Specs").
- Targeted runs use only the simulator **iPhone 17 Pro** and the ignored derived-data folder:
  `xcodebuild test -project /Users/james/orca/workspaces/trucebearer/mobile-233/mobile/ios/Trucebearer.xcodeproj -scheme Trucebearer -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath /Users/james/orca/workspaces/trucebearer/mobile-233/mobile/ios/DerivedData -only-testing:<Target/Suite[/test]>`
  Never run the full `ios/bin/ci` (it needs a coordinator slot).
- Library source for reference: `/Users/james/Library/Developer/Xcode/DerivedData/Trucebearer-hbrjmhvvgcwbbjaaqxplugfltnlo/SourcePackages/checkouts/hotwire-native-ios/Source`.

## Review Focus

Failure modes the spec implies; each has a test in the named task.

1. A page flagged twice (a sheet that pushes a step flags it again) must load fresh once, not twice. Task 4 unit test.
2. A page revealed by Back is not flagged again until another sheet opens over it. Task 4 unit test.
3. A full-screen landscape sheet makes the page beneath disappear and appear without a push; that must not spend the flag. Task 4 unit test (`.coveredByModal`).
4. The Close control exists as soon as the controller's view loads, with no page loaded, so a sheet that fails to load can still be closed. Task 2 unit test.
5. The device rotated to landscape: the sheet still shows a hittable Close control that closes it. Task 3 UI test.

## File structure

| File | Change |
|---|---|
| `ios/Trucebearer/Shell/ShellSheetViewController.swift` | New: the sheet page controller with the Close item |
| `ios/Trucebearer/Shell/SheetBeneath.swift` | New: `SheetBeneath.flag(for:onTopOf:)`, the one place that says which proposal flags which page |
| `ios/Trucebearer/Shell/ShellPageViewController.swift` | Flag, push-cover record, `onFreshReturn` closure |
| `ios/Trucebearer/Shell/StartPageViewController.swift` | Passes the new init parameter through |
| `ios/Trucebearer/Shell/ShellCoordinator.swift` | Returns sheet controllers, flags, `closeSheet()`, supplies the cache-clearing closure |
| `ios/TrucebearerTests/ShellSheetViewControllerTests.swift`, `ShellPageFreshReturnTests.swift`, `SheetBeneathTests.swift` | New unit tests |
| `ios/TrucebearerUITests/FixtureResponder.swift`, `Fixtures/index.html`, `game.html` (new), `games-new.html` | POST 303, `/game`, per-request start page, a second step link |
| `ios/TrucebearerUITests/ShellUITestHelpers.swift`, `ShellNavigationUITests.swift`, `ServedRulesUITests.swift` | Helpers and UI tests |
| `docs/navigation.md`, `docs/android.md`, `README.md`, `CHANGELOG.md` (under `mobile/`) | Rules, Android rule, manual check, changelog |

---

### Task 1: Fixture server: a POST that redirects, a host page, a start page that changes

**Files:**
- Modify: `mobile/ios/TrucebearerUITests/FixtureResponder.swift`, `Fixtures/index.html`, `Fixtures/games-new.html`
- Create: `mobile/ios/TrucebearerUITests/Fixtures/game.html`

**Interfaces:**
- Produces: `POST /games` answers `303 See Other` with `Location: /game`; `GET /game` is an HTML page titled "Host page" that loads Turbo; `GET /` shows the text `Start loads: N` where N is the number of `GET / HTTP/1.1 -> ` log lines (the arrow excludes the "sending the answer ... failed" line, as `rulesRequests` does)  the responder has answered, including this one; `/games/new` has a link "Next step" to `/games/new?step=2` and keeps its `post` form to `/games` with the button "Create".

- [ ] **Step 1: Run the existing UI suite for a baseline.** Run `-only-testing:TrucebearerUITests/ShellNavigationUITests`. Expected: PASS (these tests are the safety net for this harness change; this task adds no new test, the tests that use the fixtures arrive in Tasks 3 and 4).
- [ ] **Step 2: Edit the fixtures.** `index.html` gains `<p>Start loads: {{loads}}</p>`. `games-new.html` gains `<p><a href="/games/new?step=2">Next step</a></p>`. `game.html` is a copy of `page.html` with title and heading "Host page".
- [ ] **Step 3: Extend `FixtureResponder`.**
  - `receive(on:buffered:)` waits for the body: after the head is complete it reads the `Content-Length` header (case-insensitive, 0 if absent) and keeps receiving until that many body bytes have arrived, so a POST body is consumed before the answer and the connection is not reset.
  - Remove `"/"` from the static `routes` table; keep the title-substituted index text in a stored `indexTemplate: String` (with `{{loads}}` left in it) and, for `GET /`, answer it with `{{loads}}` replaced by `events.withLock { $0.filter { $0.contains("GET / HTTP/1.1") }.count } + 1` (the answer is recorded after it is built, so the count includes this request).
  - Add `"/game"` to `routes` from `game.html`.
  - In `respond(to:on:)`, before the 405 branch, `POST` to path `/games` answers `Self.response(status: 303, location: "/game")`; any other non-GET stays 405.
  - Update the type's doc comment: it lists `/game`, the POST, and that `/` counts its own loads.
- [ ] **Step 4: Re-run the suite from Step 1.** Expected: PASS, unchanged.
- [ ] **Step 4a: Prove the new routes from the runner, so a harness fault never looks like Task 4's expected failure.** Add a temporary (uncommitted) XCUITest in `ShellNavigationUITests` that starts a `FixtureServer`, uses a `URLSession` from the runner to `GET /` twice and asserts the bodies contain `Start loads: 1` then `Start loads: 2`, then `POST /games` with a small body (a `URLSession` delegate that does not follow redirects) and asserts status 303 with `Location: /game`, and `GET /game` answers 200 HTML. Run it, see it pass, then delete it before the commit.
- [ ] **Step 5: Commit** (`ios/TrucebearerUITests/` only): "Let the fixture server answer a form with a redirect".

---

### Task 2: The sheet controller with a Close item, wired into the coordinator

**Files:**
- Create: `mobile/ios/Trucebearer/Shell/ShellSheetViewController.swift`, `mobile/ios/TrucebearerTests/ShellSheetViewControllerTests.swift`
- Modify: `mobile/ios/Trucebearer/Shell/ShellCoordinator.swift`

**Interfaces:**
- Produces:
  - `final class ShellSheetViewController: HotwireWebViewController` with `init(url: URL, onClose: @escaping () -> Void)` and `required init?(coder:)` marked unavailable (same pattern as `ShellPageViewController`).
  - `ShellCoordinator.closeSheet()` (internal, `@MainActor`): dismisses the navigator's presented sheet, `navigator?.rootViewController.dismiss(animated: true)`.

- [ ] **Step 1: Write the failing unit tests** in `ShellSheetViewControllerTests` (Swift Testing, `@MainActor`, `import HotwireNative`, `@testable import Trucebearer`):
  - `closeItemIsTheSystemCloseItem`: after `loadViewIfNeeded()`, `navigationItem.rightBarButtonItem` exists, its `accessibilityIdentifier == "sheet-close-button"`, its `accessibilityLabel` is not set by the shell (assert `nil`; if UIKit reports a non-nil value for a system item, instead assert the test's own code never sets one and say so in a comment) (the system supplies and translates "Close"), and `navigationItem.leftBarButtonItem == nil`.
  - `closeItemExistsBeforeAnyPageLoads`: the same item is present after `loadViewIfNeeded()` with no visit made (Review Focus 4).
  - `performingTheItemCallsOnCloseOnce`: a counter closure; `item.primaryAction?.performWithSender(item, target: nil)` leaves the counter at 1.
  - And in `ShellNavigationUITests` the UI test `testEverySheetShowsACloseControl`: tap "New game"; the sheet bar `app.navigationBars["New game"]` has `sheet-close-button` and no `BackButton`; tap "Next step"; the bar now has `BackButton` and `sheet-close-button`.
- [ ] **Step 2: Run** `-only-testing:TrucebearerTests/ShellSheetViewControllerTests` (expected: FAIL to compile, `ShellSheetViewController` undefined) and `-only-testing:TrucebearerUITests/ShellNavigationUITests/testEverySheetShowsACloseControl` (expected: FAIL, no `sheet-close-button`).
- [ ] **Step 3: Implement `ShellSheetViewController`.** In `viewDidLoad` (after `super.viewDidLoad()`) set `navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in self?.onClose() })` and its `accessibilityIdentifier`. Doc comment says what the spec's D1 says: why the library's Done option is not used, that Close dismisses the whole sheet, that it is the system's item so its label and size are the system's.
- [ ] **Step 4: Run** `-only-testing:TrucebearerTests/ShellSheetViewControllerTests`. Expected: PASS. (The UI test of Step 1 goes green at Step 6, after the wiring.)
- [ ] **Step 5: Wire it.** In `ShellCoordinator.handle(proposal:from:)`, replace the body of `if proposal.context == .modal { return .accept }` so it reads `if proposal.context == .modal { return .acceptCustom(ShellSheetViewController(url: proposal.url) { [weak self] in self?.closeSheet() }) }` (the `if` stays, so every other page still falls through to the push controller below it; keep the start-page branch first and keep its comment, rewritten to say a sheet gets Close instead of Account). Add `closeSheet()`. Update the class doc comment's mention of what the shell's navigation code does.
- [ ] **Step 6: Run** `-only-testing:TrucebearerUITests/ShellNavigationUITests` (now including `testEverySheetShowsACloseControl`) and `-only-testing:TrucebearerUITests/ServedRulesUITests`. Expected: PASS (sheets still open, still dismiss by drag, still have no Account button).
- [ ] **Step 7: Commit:** "Give every sheet a system Close control".

---

### Task 3: UI tests for the Close control, and the one deterministic dismissal helper

**Files:**
- Modify: `mobile/ios/TrucebearerUITests/ShellUITestHelpers.swift`, `ShellNavigationUITests.swift`, `ServedRulesUITests.swift`

**Interfaces:**
- Consumes: `sheet-close-button` (Task 2), the "Next step" link (Task 1).
- Produces: `dismissSheet(_ sheet: XCUIElement, in app: XCUIApplication, file:line:)` (same signature as today; taps `sheet.buttons["sheet-close-button"]`, waits up to `firstScreenTimeout` for the sheet to go, never drags); `swipeSheetDown(_ sheet: XCUIElement, in app: XCUIApplication, file:line:)` (today's drag with up to three attempts).

- [ ] **Step 1: Write the failing UI tests** in `ShellNavigationUITests` (add an `arguments: [String] = []` parameter to `launchAgainstFixture` that is appended to `-ServerOrigin` arguments):
  - `testTheCloseControlClosesTheWholeSheetFromALaterStep`: open the sheet, tap "Next step", tap `sheet-close-button`; the sheet bar is gone, `Fixture start` exists and `server-button` is hittable.
  - `testClosingASheetMakesNoRequestForTheStartPage`: after launch the log holds one line containing `GET / HTTP/1.1 -> `; open and close the sheet, wait for the start bar to be hittable again, then count; still one.
  - `testTheCloseControlIsReachableInLandscape`: set `XCUIDevice.shared.orientation = .landscapeLeft`, restore `.portrait` in `addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }` (the device object is main-actor isolated under Swift 6); open the sheet; the control exists, is hittable and its frame lies inside `app.windows.firstMatch.frame`; tapping closes the sheet.
  - `testTheCloseControlIsReachableAtTheLargestTextSize`: launch with arguments `["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]`; open the sheet; same hittable and inside-the-window assertions; tapping closes it.
  - `testASheetCanBeSwipedDown`: the only test that calls `swipeSheetDown`; replaces the drag now inside `testAFormOpensAsASheet`.
  - In `ServedRulesUITests.testAServedDocumentChangesAPagesPresentation`, assert `app.navigationBars["Second page"].buttons["sheet-close-button"].exists` before its existing `dismissSheet` call (a served-rule sheet has the control).
- [ ] **Step 2: Run** the UI suites. Expected: the file fails to compile on `swipeSheetDown`, which is the failing state for Step 3. The four Close tests are regression tests for behavior Task 2 already built, so they pass as soon as the file compiles; only the helper rewrite has a real red state (the compile failure, and a `dismissSheet` that still drags). To confirm `testClosingASheetMakesNoRequestForTheStartPage` can fail, temporarily assert two requests, see it fail, then restore the assertion.
- [ ] **Step 3: Rewrite the helpers in `ShellUITestHelpers.swift`.** `dismissSheet` taps the control as above (assert it exists within 5 s first). `swipeSheetDown` takes today's body of `dismissSheet`, with this comment replacing the old doc: a drag synthesized by the test runner can end before the sheet's pan recognizer has begun, which leaves the sheet exactly where it was, so repeating it is safe; this is the only test that exercises the gesture, so it keeps the retry, and every other dismissal taps the control.
- [ ] **Step 4: Make `testAFormOpensAsASheet` use `dismissSheet`** instead of its own drag; confirm `grep -rn "thenDragTo" mobile/ios/TrucebearerUITests` finds the drag only inside `swipeSheetDown`.
- [ ] **Step 5: Run** both UI suites. Expected: PASS.
- [ ] **Step 6: Commit:** "Dismiss sheets in the UI tests through their Close control".

---

### Task 4: The page that opened a sheet loads fresh when Back reveals it

**Files:**
- Create: `mobile/ios/Trucebearer/Shell/SheetBeneath.swift`, `mobile/ios/TrucebearerTests/ShellPageFreshReturnTests.swift`, `SheetBeneathTests.swift`
- Modify: `mobile/ios/Trucebearer/Shell/ShellPageViewController.swift`, `StartPageViewController.swift`, `ShellCoordinator.swift`, `mobile/ios/TrucebearerUITests/ShellNavigationUITests.swift`

**Interfaces:**
- Produces:
  - `ShellPageViewController.init(url: URL, onAccount: @escaping () -> Void, onFreshReturn: @escaping () -> Void)`; `StartPageViewController.init(url:onAccount:onServer:onFreshReturn:)` passes it through.
  - `ShellPageViewController.loadFreshWhenRevealed()` (sets the flag and clears the push-cover record), `transitionWasCancelled()` (sets the flag and the record again), `private(set) var isFlaggedFresh: Bool`.
  - `enum SheetBeneath { @MainActor static func flag(for context: Navigation.Context, onTopOf top: UIViewController?) }`: flags `top as? ShellPageViewController` only when `context == .modal`.

- [ ] **Step 1: Write the failing UI test** `testBackAfterASheetFinishedElsewhereShowsTheCurrentStartPage` in `ShellNavigationUITests`: launch; wait for the text `Start loads: 1`; tap "New game"; tap the web button "Create"; wait up to 15 s for the `Host page` bar; assert it has `BackButton`; tap it; wait for `Start loads: 2`; assert the log holds exactly two `GET / HTTP/1.1`; then tap "Second page", Back, and assert the text is still `Start loads: 2` and the log still holds two. If web text is not found as `app.staticTexts`, use `app.webViews.staticTexts`.
- [ ] **Step 2: Run it.** Expected: FAIL at the wait for `Start loads: 2` after Back (the start page still shows `Start loads: 1`, the stale snapshot), and not earlier at the `Host page` wait: a failure at the `Host page` wait is a harness fault to fix first. This is the proof the test fails against today's behavior; record the output. Also count with the `-> ` suffix filter (`GET / HTTP/1.1 -> `) in the assertions.
- [ ] **Step 3: Write the failing unit tests.**
  - `ShellPageFreshReturnTests` (call `viewDidDisappear(false)` and `viewWillAppear(false)` directly on a page whose `disappearReason` the test sets; call `loadViewIfNeeded()` first if the library needs a view): flagged then disappears with `.coveredByPush` then appears: closure called once, a second appearance calls nothing (Review Focus 2); flagged twice before the cover (Review Focus 1): once; flagged, disappears with `.coveredByModal`, appears: not called, flag still set (Review Focus 3); a push that covered the page before it was flagged does not count (flag, then appear: not called); unflagged page: never called; `transitionWasCancelled()` after a call makes the next cover-and-reveal call it again.
  - `SheetBeneathTests`: `.modal` flags a `ShellPageViewController`; `.default` flags nothing; a nil or non-`ShellPageViewController` top does not crash.
- [ ] **Step 4: Run** `-only-testing:TrucebearerTests`. Expected: FAIL to compile.
- [ ] **Step 5: Implement `ShellPageViewController`.** Store `onFreshReturn`, `isFlaggedFresh`, and a private `wasCoveredByPush`. `viewDidDisappear` (after `super`): if flagged, `wasCoveredByPush = (disappearReason == .coveredByPush)`. `viewWillAppear` (before `super.viewWillAppear`, so the clear precedes the library's restore visit): if flagged and `wasCoveredByPush`, clear both, call `onFreshReturn()`, and register `transitionCoordinator?.animate(alongsideTransition: nil) { [weak self] context in if context.isCancelled { self?.transitionWasCancelled() } }`. The doc comment gives the reasons in the spec's D4 (the pushed page's snapshot, why before `super`, why only a record is consulted).
- [ ] **Step 6: Implement `SheetBeneath` and wire the coordinator.** In `handle(proposal:from:)`, for a modal proposal call `SheetBeneath.flag(for: proposal.context, onTopOf: navigator.rootViewController.topViewController)` before returning the sheet controller. Pass `onFreshReturn: { [weak self] in self?.navigator?.session.clearSnapshotCache() }` when building `ShellPageViewController` and `StartPageViewController` (read `navigator?.session` at call time: the library replaces the session when a web view process ends).
- [ ] **Step 7: Run** `-only-testing:TrucebearerTests` and `-only-testing:TrucebearerUITests/ShellNavigationUITests`. Expected: PASS, including Step 1's test. If Step 1's test still fails, do not loosen it: diagnose the order of the clear and the restore visit with the fixture log.
- [ ] **Step 8: Run** `-only-testing:TrucebearerUITests/ServedRulesUITests` too. Expected: PASS.
- [ ] **Step 9: Commit:** "Load the page beneath a sheet fresh when Back reveals it".

---

### Task 5: Documents, manual check and changelog

**Files:**
- Modify: `mobile/docs/navigation.md`, `mobile/docs/android.md`, `mobile/README.md`, `mobile/CHANGELOG.md`

Write from the spec's "Documents" section, in present tense, with the reasons that are not obvious, no history and no spec or Issue numbers cited as authority.

- [ ] **Step 1: `navigation.md`.**
  - "Sheets" paragraph: replace the "has no close button of its own" sentence with the Close rule (every sheet and every step, trailing side, whole sheet, no confirmation because the web page owns its drafts, system item so system label and size, the only way out in iPhone landscape where the system presents a sheet full screen).
  - A new bullet in the "Finishing a sheet" list, or a short paragraph after it, states the fresh-page rule (page that opened a sheet loads fresh once the next time Back reveals it after a push; flagged at the sheet's opening and why; the accepted cost of one unneeded request when a sheet was closed unfinished).
  - "Back can show the page as it was left" is restated: Back restores from Turbo's cache except for a page that opened a sheet.
  - Correct line 3 (list of shell navigation code: add the sheet's Close control and the flag), the "Not on a sheet" bullet (bar carries Close, not Account) and the redirect paragraph's "the shell adds no navigation code for them" (it adds only Close and the flag). The cold-sheet sentence gains: the start page is fresh under "Check your email".
- [ ] **Step 2: `android.md`.** A bullet under "What it shares with the iOS shell" for the Close action (an X in the top bar, content description "Close", dismisses the whole sheet, no confirmation, `HotwireWebBottomSheetFragment` is the library's sheet and the Android Issue settles how) and the fresh-page rule; matching cases under "Tests".
- [ ] **Step 3: `README.md` manual check** (small, local edits): step 6 says Back shows the start page with the new game; Close is tapped on "Create a game" (the sheet closes, nothing reloads); in step 9 Close from a later step of the picker closes the whole sheet; step 7 notes the start page under "Check your email" is fresh; the iPhone list gains one clause for VoiceOver ("Close, button" is read; a double tap closes the sheet) and rotating to landscape. Add which steps were walked in the PR, not in the README.
- [ ] **Step 4: `CHANGELOG.md`**: one "Added" entry (the control) and one "Fixed" entry (the stale page) under "Unreleased", naming #233; and a "Changed" line for the UI tests' dismissal helper naming #262.
- [ ] **Step 5: Check.** `grep -n "no close button\|only the sheet's own Back\|adds no navigation code" mobile/docs/navigation.md` finds nothing. Run `swift format lint --strict --recursive /Users/james/orca/workspaces/trucebearer/mobile-233/mobile/ios` (docs change nothing there; confirms the tree is clean).
- [ ] **Step 6: Commit:** "Document the sheet Close control and the fresh page beneath a sheet".

---

### Task 6 (the coordinator-side worker, not an implementer): finish

Run after the implementation review: fold anything the review changed into the documents; delete `mobile/docs/specs/233-sheet-close-and-refresh/` (spec and plan) in a commit; run the full `ios/bin/ci` in a coordinator slot; walk the simulator steps of the manual check and record which; open the draft PR with screenshots on `pr-media`.

## Self-review

- **Spec coverage:** D1/D1a Task 2; D2 Tasks 2 (no label) and 3 (large text); D3 nothing to build (no confirmation) and Task 5 states it; D4 Task 4; D5 Task 5 (docs) and Task 4's UI flow (cold sheet in the manual check); D6 Task 3; AC1 Task 2; AC2 Task 4; AC3 Task 4; AC4 to AC8 Task 3; AC6 Task 4; AC9 each task's runs and the final CI; AC10 Task 5. Fixtures Task 1.
- **Types:** `ShellSheetViewController(url:onClose:)`, `closeSheet()`, `SheetBeneath.flag(for:onTopOf:)`, `loadFreshWhenRevealed()`, `transitionWasCancelled()`, `onFreshReturn`, `dismissSheet`, `swipeSheetDown` are named the same wherever they appear.
- **Proportion:** the plan is code-free except signatures; bodies are left to the implementer except the ordering that matters (clear before `super.viewWillAppear`) and the record-not-live-property rule.
