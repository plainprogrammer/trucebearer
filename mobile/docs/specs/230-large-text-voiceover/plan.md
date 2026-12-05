# Large text and VoiceOver on the native screens: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The "Can't reach" screen scrolls and stays centered, announces itself to VoiceOver, and hides the page's content from it; both native screens are checked at the largest text size.

**Architecture:** `ConnectionErrorView` wraps its stack in a scroll view pinned to the safe area, with a container that is at least as tall as the scroll view, so a short stack is centered and a tall one scrolls from its top. It takes an injected accessibility poster (default `UIAccessibility.post`) and posts `.screenChanged` with its message label once the page is in a window and settled. Unit tests pin the layout and the announcement; a new `LargeTextUITests` file checks both screens at `AccessibilityXXXL`.

**Tech Stack:** Swift 6, UIKit, Swift Testing (unit), XCUITest (UI), Hotwire Native iOS (unchanged).

**Spec:** `mobile/docs/specs/230-large-text-voiceover/spec.md`. Read it first. It holds the decisions (D1 to D6), the acceptance criteria (AC1 to AC11) and the definitions of "tappable", "fully on screen" and "scrolled into view".

## Global Constraints

- Minimum iOS 17.2, iPhone only, Swift 6 language mode. `window.traitOverrides` is the iOS 17 API to use in unit tests.
- Every `.swift` file starts with the three-line MPL-2.0 notice (copy it from any existing file). `swift format lint --strict` must pass; `swift format --in-place --recursive ios` fixes most findings.
- No test-only code in the app. The only app changes for tests are: an injected closure with a production default (the same pattern as `ServerChecking`), internal (not private) properties, and `accessibilityIdentifier`s (the app already sets them).
- Code comments and tests point at a document and section (`mobile/docs/server.md`, "Large text and screen readers") or give the reason. Never cite a spec number or a feature number.
- Do not touch `web/` or any file outside `mobile/`. Do not change `ios/bin/ci` or the workflow.
- Keep edits to shared files (`ShellCoordinator.swift`, `README.md`, `CHANGELOG.md`, the UI-test helpers) small and local: other workers edit them. New UI tests use their own private helpers in `LargeTextUITests.swift`; do not edit `FirstScreen.swift`, `FixtureResponder.swift` or `FixtureServer.swift`.
- Targeted runs use your own derived-data path and the iPhone 17e simulator on iOS 26.3 by id, because the name alone matches several runtimes:
  `xcodebuild test -project mobile/ios/Trucebearer.xcodeproj -scheme Trucebearer -destination "platform=iOS Simulator,id=87CD5FC6-0B5D-4F61-BF54-25793916DBDB" -derivedDataPath mobile/ios/DerivedData CODE_SIGNING_ALLOWED=NO -only-testing:<Target/Suite>` (`DerivedData/` is git-ignored). The iPhone SE (3rd generation) simulator for this work is id `56A6B904-73FA-4A84-AAC2-EA34F67E57C4`.
- A full `ios/bin/ci` run needs a slot from the coordinator; implementers never run it.
- One commit per task, in the repository's style (imperative subject, a body that says why), ending with:
  `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`

## Review Focus

1. A failure that lands before the page is in a window (a first load): the announcement waits for the window, and is not lost. Task 2 tests it.
2. A failure that lands while a push is animating: nothing is posted at once; one post comes in the transition's completion, also if the transition is cancelled. Task 2 tests it.
3. A screen removed ("Try again") or replaced before its post is due posts nothing. Task 2 tests it.
4. A long unbreakable address (an IPv6 origin with a port) at the largest size: the message wraps inside the margins and never widens the content. Task 1 tests it.
5. Rotating while the screen is up re-centers or re-scrolls it: Task 3 rotates after launch, not before, and checks the same assertions.
6. No software keyboard (a Simulator with a hardware keyboard connected): the Server screen's tests fail with a message that says what to turn off, not with a vague timeout. Task 0 does it.

---

### Task 0: Find out early whether CI shows the software keyboard

The Server screen's large-text tests need the software keyboard (spec D5). The plan may not change `ios/bin/ci` or the workflow, so if the CI runner shows none, AC5 cannot pass as written and the maintainer decides. This task finds out first.

**Files:**
- Create: `mobile/ios/TrucebearerUITests/LargeTextUITests.swift` (the file Tasks 3 and 4 extend)

**Interfaces:**
- Produces: `final class LargeTextUITests: XCTestCase` and its private `requireKeyboard(_ app: XCUIApplication)` (Task 4 uses it).

- [ ] **Step 1: Write the test** `testTheServerScreenShowsTheSoftwareKeyboard`: start a `FixtureServer`, launch with `-ServerOrigin <origin>` at the default text size, wait with `waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)`, tap `server-button`, call `requireKeyboard(app)`. `requireKeyboard` waits up to 5 seconds for `app.keyboards.firstMatch`, else fails with "No software keyboard. In the Simulator, turn off I/O > Keyboard > Connect Hardware Keyboard." and returns.
- [ ] **Step 2: Run** `-only-testing:TrucebearerUITests/LargeTextUITests` locally. Expected: pass (if it fails locally, turn off the Simulator's hardware keyboard and say so in your report).
- [ ] **Step 3: Commit** (formatted): subject "Check that the Server screen shows the software keyboard".
- [ ] **Step 4: The supervising agent pushes the branch and opens a draft pull request** (an early draft, the one deviation from the usual finish order, so CI's answer is known early). Tasks 1 to 3 do not depend on the keyboard and may proceed while CI runs; its result must be read before Task 4 starts. If CI shows no keyboard, stop and ask with options.

---

### Task 1: Scrolling, centered layout

**Files:**
- Modify: `mobile/ios/Trucebearer/Shell/ConnectionErrorView.swift`
- Create: `mobile/ios/TrucebearerTests/ConnectionErrorViewTests.swift`

**Interfaces:**
- Produces, on `ConnectionErrorView` (all internal): `let scrollView: UIScrollView` (identifier `error-screen-scroll`), `let stack: UIStackView`, `let message: UILabel` (the "Can't reach …" label). The initializer and `cover(_:)` keep their current signatures in this task.

Layout recipe (D1), so the implementer need not rediscover it:
- The scroll view is pinned to the view's `safeAreaLayoutGuide` on all four sides, `contentInsetAdjustmentBehavior = .never`, so its frame is the safe area and "does not scroll" is `contentSize.height <= bounds.height`.
- Inside it, a plain `UIView` container is pinned to the scroll view's `contentLayoutGuide` on all four sides, with `container.widthAnchor == scrollView.frameLayoutGuide.widthAnchor`, `container.heightAnchor >= scrollView.frameLayoutGuide.heightAnchor` (required), and `container.heightAnchor == scrollView.frameLayoutGuide.heightAnchor` at priority 250 (this breaks the tie so a short stack gets exactly the frame's height).
- The stack is in the container with `centerYAnchor == container.centerYAnchor`, `topAnchor >= container.topAnchor + 24`, `bottomAnchor <= container.bottomAnchor - 24`, and leading and trailing equal to the covering view's `layoutMarginsGuide` (as `ServerViewController.layOut` does), so a stack that fits is centered and one that does not starts at its top.
- Keep `stack.alignment = .center`, so at the default size the buttons look as they do today; a centered stack already limits each arranged view to its width, so titles wrap. Use `.fill` only if a screenshot at the largest size shows a cut title, and then say so in the pull request.

- [ ] **Step 1: Write the failing tests** in `ConnectionErrorViewTests.swift`: a `@MainActor struct ConnectionErrorViewTests` with a private helper `host(size: CGSize, safeArea: UIEdgeInsets, category: UIContentSizeCategory, displayText: String) -> (UIWindow, UIViewController, ConnectionErrorView)` that makes a `UIWindow(frame:)` whose `windowScene` comes from `try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)`, so the layout tests never run in a window with no scene, sets `window.traitOverrides.preferredContentSizeCategory = category`, makes a `UIViewController` with `additionalSafeAreaInsets = safeArea` as the root, makes the window visible, calls `ConnectionErrorView(displayText:onTryAgain:onChangeServer:)` with empty closures, `cover(host.view)`, and `layoutIfNeeded()` on the window. Tests:
  - `aStackThatFitsIsCenteredInTheSafeArea`: size 375 by 667, safe area top 100, bottom 20, left 30, right 10, category `.large`, displayText `play.example.org`. Convert `stack.frame` into the error view's coordinates. Expect `abs(stack midY - safeAreaLayoutGuide.layoutFrame.midY) < 0.5`, the stack's `minX >= layoutFrame.minX` and `maxX <= layoutFrame.maxX`, and `scrollView.contentSize.height <= scrollView.bounds.height`.
  - `aTallStackStartsAtTheTop`: size 667 by 375, `safeArea` zero (a window on the app's scene adds the device's own insets, so assert on `scrollView.bounds`, not on 375), category `.accessibilityExtraExtraExtraLarge`, displayText `http://[2001:db8:85a3::8a2e:370:7334]:3000` (long enough to overflow on any phone). Expect `scrollView.contentSize.height > scrollView.bounds.height` and `abs(stack minY - 24) < 0.5` in the scroll view's content coordinates. If it does not overflow, lengthen the fixed `displayText`; never loosen the expectation.
  - `aLongAddressWrapsInsideTheMargins`: size 375 by 667, category `.accessibilityExtraExtraExtraLarge`, displayText `http://[2001:db8:85a3::8a2e:370:7334]:3000`. Expect `message.frame` (in the error view's coordinates) to lie inside the safe area's horizontal extent, and `scrollView.contentSize.width == scrollView.bounds.width`.
- [ ] **Step 2: Run** `-only-testing:TrucebearerTests/ConnectionErrorViewTests`. Expected: build failure (`stack`, `scrollView`, `message` are not members), which counts as failing.
- [ ] **Step 3: Implement** the recipe above in `ConnectionErrorView.swift`: keep the label and buttons as they are, make `message` (the existing label), `stack` and `scrollView` internal stored properties, and replace the `centerYAnchor` constraints. Set `scrollView.accessibilityIdentifier = "error-screen-scroll"`. Update the class comment to say the screen scrolls when its content is taller than the screen.
- [ ] **Step 4: Run** the same command. Expected: all three pass. Also run `-only-testing:TrucebearerUITests/ServerUITests` (the existing tests over the unreachable-server screen); expected: pass unchanged (AC7).
- [ ] **Step 5: Commit** with `swift format --in-place --recursive mobile/ios` applied: `git add` the two files; subject "Make the Can't reach screen scroll and stay centered".

---

### Task 2: The announcement and the modal flag

**Files:**
- Modify: `mobile/ios/Trucebearer/Shell/ConnectionErrorView.swift`, `mobile/ios/Trucebearer/Shell/ShellCoordinator.swift` (the one call site, line about 80)
- Modify: `mobile/ios/TrucebearerTests/ConnectionErrorViewTests.swift` (the helper's `cover` call, plus the new tests)

**Interfaces:**
- Consumes: Task 1's internal `message`, `stack`, `scrollView`.
- Produces:
  - `typealias Announce = @MainActor (UIAccessibility.Notification, Any?) -> Void`, nested in `ConnectionErrorView`.
  - `init(displayText: String, onTryAgain: @escaping () -> Void, onChangeServer: @escaping () -> Void, announce: @escaping Announce = { UIAccessibility.post(notification: $0, argument: $1) })`.
  - `func cover(_ page: UIViewController)`, replacing `cover(_ view: UIView)`. It adds the screen to `page.view` as now, then announces (below).
  - `accessibilityViewIsModal == true` on the screen, set in `init`.

Announcement rules (D2, from the spec):
- The screen keeps a `weak` reference to its page and a `hasAnnounced` flag. `settleThenAnnounce()` decides: if the page's `transitionCoordinator` is non-nil, call `coordinator.animate(alongsideTransition: nil) { _ in self.postIfStillShown() }` and, when that call returns `false` (the completion may never run), call `postIfStillShown()` at once; otherwise call `postIfStillShown()` at once. No timers.
- `cover(_:)` stores the page and calls `settleThenAnnounce()`. `didMoveToWindow` calls `settleThenAnnounce()` again when `window != nil` and the announcement is still pending, so a view that enters its window as a push starts still waits for the transition. The weak page reference changes nothing about the page's lifetime.
- `postIfStillShown()` does nothing when `superview == nil` (the screen was removed or replaced) or when `hasAnnounced`. When `window == nil` it leaves the announcement pending. Otherwise it posts `.screenChanged` with `message` as the argument and sets `hasAnnounced`. Calling it twice is harmless.
- A screen that already posted never posts again, even if it leaves and re-enters the window.
- `remove(from:)` stays as it is.

- [ ] **Step 1: Write the failing tests** in `ConnectionErrorViewTests.swift`. Add a small `final class` spy recording `[(UIAccessibility.Notification, Any?)]`, and change the helper to take an `announce:` closure and to call `cover(page)`. Tests:
  - `aSettledPageGetsOneScreenChangedWithTheMessage`: expect exactly one call, with notification `.screenChanged` and an argument that `===` `screen.message`, and `screen.message.text == "Can't reach play.example.org."`.
  - `aScreenReplacingAnotherAnnouncesAgain`: cover the same page with a second screen (new spy-sharing instance); expect two calls in total, the second's argument `===` the second screen's `message`, and the first screen no longer in `page.view.subviews`.
  - `thePageContentIsHiddenFromVoiceOver`: `screen.accessibilityViewIsModal == true`. (A comment says this checks the flag; what VoiceOver does with it is a manual check.)
  - `aPageNotYetInAWindowAnnouncesWhenItGetsOne`: build the page and call `cover(page)` before the window shows it (the page's view is loaded with `loadViewIfNeeded()` but not in a window); expect zero calls; then show the window; expect one call.
  - `aPageMidPushAnnouncesAfterTheTransition`: a `UINavigationController` with a root page, as the window's root; show the window and yield one run-loop turn; `pushViewController(page, animated: true)`; `try #require(page.transitionCoordinator != nil)` (the test fails loudly if this OS does not provide it); then `cover(page)`. Expect zero calls right away. Then poll the spy for up to 5 seconds until it has one call; expect exactly one.
  - `aScreenRemovedBeforeItsPostIsDueAnnouncesNothing`: same setup, but call `screen.removeFromSuperview()` right after `cover(page)`; poll until `page.transitionCoordinator` is nil, then yield one more run-loop turn; expect zero calls.
  - `aScreenThatLeavesAndReentersTheWindowAnnouncesOnce`: after the first post, set the window's `rootViewController` to another controller and back (so the screen leaves and re-enters the window); expect still one call.
  The suite is marked `.serialized`, because the polling awaits would otherwise let other `@MainActor` tests run on the same scene in between.
- [ ] **Step 2: Run** `-only-testing:TrucebearerTests/ConnectionErrorViewTests`. Expected: build failure on `announce:` and `cover(page)`.
- [ ] **Step 3: Implement** the interfaces and rules above in `ConnectionErrorView.swift`, and change `ShellCoordinator.swift` to `.cover(page)` (it already holds `page` as the visitable's `UIViewController`; pass nothing else, and leave the rest of that function as it is: how the screen is held and released is not part of this change). Doc comment on `announce` says it is replaceable so a test can check the notification without VoiceOver.
- [ ] **Step 4: Run** the unit suite and `-only-testing:TrucebearerUITests/ServerUITests`. Expected: pass.
- [ ] **Step 5: Commit** (formatted): subject "Announce the Can't reach screen to VoiceOver and hide the page behind it".

---

### Task 3: UI tests for the "Can't reach" screen at the largest size

**Files:**
- Modify: `mobile/ios/TrucebearerUITests/LargeTextUITests.swift` (created in Task 0)

**Interfaces:**
- Consumes: Task 1's `error-screen-scroll` identifier; the existing identifiers `error-try-again`, `error-change-server`; `FixtureServer` (`init(startTitle:)`, `origin`, `stop()`); `waitForFirstScreen(_:in:server:)` from `FirstScreen.swift`.
- Produces, private to `LargeTextUITests`, for Task 4: `launchLargeText(origin: String) -> XCUIApplication`, `rotate(to: UIDeviceOrientation)`, `isTappable(_:in:) -> Bool`, `scrollIntoView(_:in:)`, `scrollToTop(_:)`, and `dragUp(_:)`/`dragDown(_:)`.
- The teardown block that sets the orientation back to portrait is `@MainActor`.

Helper behavior (the definitions are in the spec's "Definitions"):
- `launchLargeText(origin:)`: `XCUIApplication` with launch arguments `["-ServerOrigin", origin, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]`, then `launch()`.
- `rotate(to:)`: sets `XCUIDevice.shared.orientation`, and each test registers `addTeardownBlock { XCUIDevice.shared.orientation = .portrait }` first, so orientation never leaks.
- `isTappable(element, in: app)`: `element.exists && element.isHittable && app.windows.firstMatch.frame.contains(element.frame)` and, when `app.keyboards.firstMatch.exists`, `!element.frame.intersects(keyboard.frame)`.
- `dragUp(scroll)`: press at 0.03 x (inside the layout margin, where no control sits) and 0.8 y of the scroll element, and drag to 0.03 x and 0.2 y with `press(forDuration:thenDragTo:withVelocity: .slow, thenHoldForDuration: 0.3)`, so there is no momentum and frames are stable when read. The drag stays inside the scroll area, never over the keyboard. `dragDown` is the reverse. `scrollToTop(scroll)` repeats `dragDown` until the first arranged element's frame stops changing (at most 8 times). `scrollIntoView(element, in: scroll)` calls `scrollToTop`, then up to 8 `dragUp`s until `isTappable`, then `XCTAssertTrue(isTappable)`, so an element above the viewport after a rotation is found too.
- `rotate(to:)` also waits until the window's width and height have swapped before any frame is read.

- [ ] **Step 1: Write the failing tests**, in `final class LargeTextUITests: XCTestCase` with `continueAfterFailure = false`, a private `unreachableOrigin() throws -> String` that starts a `FixtureServer`, reads its `origin`, stops it, and returns the origin (the same as `ServerUITests.launchOnUnreachableServer`). Tests, each doing portrait first, then rotating to landscape without relaunching and repeating the assertions:
  - `testTheCantReachScreenIsUsableAtTheLargestTextSize`: launch, wait with `waitForFirstScreen(app.staticTexts["Can't reach \(origin)."], in: app, server: nil)`. For each orientation: the message's frame lies inside the window and its `minY` is at or below the navigation bar's `maxY` (the bar from `app.navigationBars.firstMatch` when it exists, else 0), then `scrollIntoView` for `app.buttons["error-try-again"]` and `app.buttons["error-change-server"]` in `app.scrollViews["error-screen-scroll"]`.
  - `testTheCantReachScreenStaysUsableAfterRotatingBack`: portrait, landscape, portrait: after each rotation the two buttons can be scrolled into view.
  - Attach a screenshot (`XCTAttachment(screenshot: app.screenshot())`, `lifetime = .keepAlways`) at the end of each orientation, named by orientation, so the CI result has them.
- [ ] **Step 2: Run** `-only-testing:TrucebearerUITests/LargeTextUITests` on iPhone 17e. Expected: they pass, because Task 1 already fixed the layout. A test that has never failed proves nothing, so first make one assertion deliberately wrong (for example require the message's `minY` to exceed the window's height), see it fail, then restore it, and say in your report which assertion you proved.
- [ ] **Step 3: Run on the iPhone SE (3rd generation) simulator** (id in Global Constraints) and the iPhone 17e. Expected: pass on both. If the buttons are cut off or the content is unreachable on the SE, fix `ConnectionErrorView` in this task and re-run Task 1's unit tests.
- [ ] **Step 4: Commit** (formatted): subject "Check the Can't reach screen at the largest text size".

---

### Task 4: UI tests for the Server screen at the largest size

**Files:**
- Modify: `mobile/ios/TrucebearerUITests/LargeTextUITests.swift`
- Modify, only if a test finds a defect: `mobile/ios/Trucebearer/Server/ServerViewController.swift`

**Interfaces:**
- Consumes: Task 3's helpers; identifiers `server-button`, `server-field`, `server-use-default`, `server-save`, `server-message`; `FixtureServer` for the start page "Fixture start".
- Produces: a private `openServerScreen(_ app:, from:) -> XCUIElement` in the test file; `requireKeyboard(_:)` comes from Task 0.
- The Server screen's scroll view gets `accessibilityIdentifier = "server-scroll"` (a one-line change; the app already sets identifiers), so the test can drag inside it.

- [ ] **Step 1: Write the failing tests**:
  - `testTheServerScreenIsUsableAtTheLargestTextSizeWithTheKeyboardUp`: start a healthy `FixtureServer`, launch with `launchLargeText`, wait with `waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)`, tap `server-button`, `requireKeyboard`. For portrait and landscape (rotate after the screen is up, `requireKeyboard` again): `scrollIntoView` for `app.textFields["server-field"]`, `app.buttons["server-use-default"]` and `app.buttons["server-save"]` in `app.scrollViews["server-scroll"]`, each still with the keyboard up.
  - `testTheServerScreenShowsItsMessageAtTheLargestTextSize`: same launch, scroll the field into view, empty it with its clear button (`field.buttons["Clear text"].tap()`, a private copy of `ServerUITests.replaceText`'s steps, because the field starts with the current server and `typeText` appends), type `play.example.org/games`, `scrollIntoView` Save, tap it, wait for `app.staticTexts["server-message"]` to exist with label "Enter only the host name, with nothing after it.", then `scrollIntoView` it (no keyboard is expected: saving disables the field). Repeat in landscape.
  - Add screenshots named by orientation and keyboard state.
- [ ] **Step 2: Run** `-only-testing:TrucebearerUITests/LargeTextUITests` on iPhone 17e, then on the SE. Expected: the tests fail only if the Server screen is defective. If they pass first time, prove the tests can fail the way Task 3 did (one deliberately wrong assertion, then restored) and leave `ServerViewController` alone apart from the identifier.
- [ ] **Step 3: If a test finds a defect, fix it** in `ServerViewController.swift` (for example a stack that is not reachable under the keyboard), re-run, and say in the commit body what was found.
- [ ] **Step 4: Commit** (formatted): subject "Check the Server screen at the largest text size".

---

### Task 5: Documents

**Files:**
- Modify: `mobile/docs/server.md`, `mobile/docs/android.md`, `mobile/README.md`, `mobile/CHANGELOG.md`

**Interfaces:** none (text only). The wording below is the rule; keep it as present-tense facts, no history, no spec or feature numbers in `server.md` or `android.md`.

- [ ] **Step 1: `server.md`.** After the "The 'Can't reach' screen" section and before "Signing in inside a shell", add `## Large text and screen readers`: at the largest accessibility text size, in portrait and landscape, on the smallest supported phone, both screens scroll and nothing is cut off, every control can be reached and tapped, and a screen that fits stays centered without scrolling. With the keyboard up the Server screen's controls scroll into view, and so does its message after an invalid Save. When the "Can't reach" screen appears, a screen reader is told the screen changed and moves to its message, "Can't reach `<server>`."; the page's content behind it cannot be reached; the native bar (its title, Back and "Server" button) can. Each time a new screen is shown it is announced once. An **On iOS** note: the "Can't reach" screen's stack is in a scroll view pinned to the safe area; it posts `UIAccessibility.Notification.screenChanged` with its message once the page is in a window and no transition is running; `accessibilityViewIsModal` hides the page's content; the UI tests launch with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`.
- [ ] **Step 2: `android.md`.** Under "What it shares with the iOS shell", add a bullet: both screens scroll and nothing is clipped at the largest font scale, in portrait and landscape; the "Can't reach" screen is announced by TalkBack when it appears (a window state change or a live region) and hides the page's content behind it. Under "Tests", add an instrumented test at the largest font scale for both screens.
- [ ] **Step 3: `README.md`.** In "Checking", one sentence: the Server screen's large-text tests need the Simulator's software keyboard, so turn off I/O > Keyboard > Connect Hardware Keyboard. In "The manual check", one step in the simulator list: set Settings > Accessibility > Display & Text Size > Larger Text to the largest accessibility size, open the Server screen and, with the keyboard up and then down, in portrait and landscape, check that every control and the message can be reached by scrolling; make the server unreachable and check the "Can't reach" screen the same way. One step in the iPhone list, written as a standing instruction ("on the smallest iPhone you have"): turn on VoiceOver and make the server unreachable with Airplane Mode, once before launching the app and once before tapping a link in a loaded page; check that VoiceOver moves to the message, that the page's content is not reachable, and that Back and "Server" still are, and **Record** what it does. Use the next free step numbers in each list at the time you edit; other pull requests edit these lists.
- [ ] **Step 4: `CHANGELOG.md`.** Under "Unreleased", add a `### Fixed` section (create it after "Added") with one entry: the "Can't reach" screen and the Server screen work at the largest accessibility text size on a small phone, in portrait and landscape, and VoiceOver is told when the "Can't reach" screen appears (#230).
- [ ] **Step 5: Commit**: subject "Document large text and VoiceOver on the native screens".

---

## Finish (the supervising agent, not an implementer)

Implementation review by a read-only `opus` subagent; delete `mobile/docs/specs/230-large-text-voiceover/` in the same pull request after checking nothing in `docs/` still depends on it; a full `ios/bin/ci` run in a slot, and a local small-phone run recorded on the pull request: `IOS_DESTINATION="platform=iOS Simulator,id=56A6B904-73FA-4A84-AAC2-EA34F67E57C4" ios/bin/ci` (AC11); push; the draft PR is already open from Task 0, so its description is completed here; screenshots (SE both screens in both orientations, the Server screen with the keyboard up, the iPhone 17e landscape for the notch, the default-size "Can't reach") to `pr-media/<PR number>/`; Issue #254 cited in the PR; the SE simulator `tb230-iPhone-SE-3` deleted at the end.

## Self-review

- **Spec coverage:** the early CI keyboard answer (D5) is Task 0. D1 and AC3 in Task 1. D2, D3, AC1, AC2 in Task 2. AC4 in Task 3. D4, AC5, AC6 in Task 4 (the "fix only if a test shows it" rule is Step 3). D5's by-hand step, AC9, the README, AC10 (Issue #254) and CHANGELOG in Task 5 and Finish. AC7 and AC8 are run in Tasks 1 and 2 (existing `ServerUITests`) and the full CI run. AC11 evidence is in Finish. D6 is in Global Constraints and Task 3.
- **Types:** `message`, `stack`, `scrollView`, `Announce`, `cover(_ page: UIViewController)` and the identifiers are named once in Interfaces and used the same way afterward.
- **Proportion:** code appears only as signatures, constraints and assertions; the bodies are the implementer's.
