# Plan: release the page behind the "Can't reach" screen, and clear it when a reload succeeds (#231)

Spec: `spec.md` in this folder (approved). Working document, deleted in the pull request that ships it. Branch `mobile/231-cant-reach-release-and-clear`. Simulator: iPhone 17 Pro `7DA26083-669C-4060-9B8B-2BF5E4B7BEC9`, always passed as `IOS_DESTINATION="platform=iOS Simulator,id=…"`. Every step is test first; one commit per step, each ending with the `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>` line. Files stay narrow, because the #293 worker edits `ShellSheetViewController` (title observation in `visitableDidActivateWebView` / `visitableWillDeactivateWebView`) and may edit `ShellCoordinator`.

Constraint from Gate A: `ShellWebViewController` overrides `visitableDidRender()` only (calling `super` first). It overrides neither activation hook, so #293's observer composes with it.

## Step 1: the release tests (red, then green with step 2)

Files: `TrucebearerTests/ConnectionErrorReleaseTests.swift` (exists, untracked: the Change server test, red on `main`).

`ShellCoordinator.navigator` stays private; the tests reach the library through public routes: `coordinator.showAccount()` pushes a page, `(page as? Visitable)?.visitableDelegate as? Session` reads the session, and `popViewController(animated: false)` on the window's root drives Back.

- Real library, red on `main`: a coordinator on an unreachable server reaches the screen on the first page; switching server releases the page (the page's weak reference goes nil).
- Real coordinator, red on `main`, no network: call `coordinator.visitableDidFailRequest(page, error: .web(…), retryHandler: { _ = page })`, with a handler that holds the page as the library's does, on (a) a page pushed with `showAccount()` and popped, (b) a sheet page presented and dismissed, (c) a failed page in the middle of a stack removed by `setViewControllers`. Each releases the page.
- Pins, green on `main`, labeled as pins: the failed first page and a pushed page are their session's topmost visitable at the time "Try again" is tapped; "Try again" with a covered-then-returned page reaches a spy `VisitableDelegate`'s `visitableDidRequestReload`.
- Targeted run with raw `xcodebuild test -only-testing:TrucebearerTests/ConnectionErrorReleaseTests` (no slot). Each wait is a bounded 10 s poll; the suite stays `.serialized` with a 2-minute limit.
- Every new Swift file starts with the MPL notice.

## Step 2: the retry no longer holds the library's handler

File: `Trucebearer/Shell/ShellCoordinator.swift`, `visitableDidFailRequest`.

- `onTryAgain` becomes `{ [weak visitable] in visitable?.reloadVisitable() }`; the `retryHandler` argument is not used for `.web` errors. The library's own error view for `.http` and `.load` still gets it, and shown over a "Can't reach" screen it removes that screen first (a reload that ends in an HTTP error would otherwise leave the modal screen hiding the library's view from VoiceOver); a unit test pins it.
- A comment gives the reason: the library's handler holds the page, and the screen is a subview of the page.
- Step 1's red tests go green.

## Step 3: clearing the screen when the page renders (red, then green)

Files: `TrucebearerTests/ConnectionErrorViewTests.swift`, `Trucebearer/Shell/ConnectionErrorView.swift`, new `Trucebearer/Shell/ShellWebViewController.swift`, `ShellPageViewController.swift`, `ShellSheetViewController.swift` (one line each: the superclass).

- Tests first: for each of `ShellPageViewController`, `StartPageViewController` and `ShellSheetViewController` in a window with a screen over it, `visitableDidRender()` removes the screen, leaves no subview with `accessibilityViewIsModal`, and posts `.screenChanged` once through the spy; a page with no screen posts nothing; a screen replaced by a second failure is cleared too.
- `ConnectionErrorView` gains `static func clear(from view: UIView)`: removes each screen in the view and has it post `.screenChanged` with a nil argument through its `announce`. The tests assert on the nil argument, because showing a screen posts `.screenChanged` with its message.
- `ShellWebViewController: HotwireWebViewController` overrides `visitableDidRender()`: `super` first, then `ConnectionErrorView.clear(from: view)`. Nothing else.
- Existing `ConnectionErrorViewTests` run unchanged.

## Step 4: UI tests and the fixture's dropped path

Files: `TrucebearerUITests/FixtureResponder.swift`, `FixtureServer.swift`, `ServerUITests.swift` (or a new suite `ConnectionErrorUITests` written as `final class … : XCTestCase {`).

- `FixtureServer.droppedPath: String?` (lock-guarded, as the other settings): a request for that path gets its connection cancelled without an answer, as a refused connection looks to the page; the log records it. Documented in the responder's header comment.
- Test 1: start page loads; `droppedPath = "/page"`; tap "Second page"; the screen shows; clear `droppedPath`; tap "Try again"; the "Second page" bar shows and no screen remains.
- Test 2: the same, then tap the Account button (found by identifier only; the failed page has no title) and Back instead of "Try again": the page shows and the screen is gone. Back starts a restore visit with no snapshot, so Turbo asks the server again.
- Test 3: a sheet. `droppedPath = "/games/new"`; tap "New game"; the screen shows over the sheet; clear it; tap "Try again"; the sheet's page shows. This pins that "Try again" reloads the first page of the sheet's session.
- Assertions on the fixture's log count "at least", because a failed visit makes several requests. If a test turns out not to be feasible, stop and ask the coordinator before dropping it.
- All three tests use the existing timeouts (`pageTimeout`, `controlTimeout`) and find controls by identifier. `bin/ci ui-suite ConnectionErrorUITests` once on my simulator (targeted, no slot).

## Step 5: documents, and the recorded walk

- `mobile/docs/server.md`: "The 'Can't reach' screen" says leaving it releases the page and a reload that succeeds removes it; "Large text and screen readers" says VoiceOver is told when it goes away on its own; "On iOS" says how (`reloadVisitable()` on the weakly held page; `ShellWebViewController.visitableDidRender()`). Present tense, no history, no issue numbers in code comments.
- `mobile/README.md`, the manual check: a step that reproduces the library's own reload. Run the local `web/` server as step 15 of the manual check does, open the app on it, stop the server, tap a link ("Can't reach" shows), start the server again, then end the simulator's web content process: `ps -axo pid,ppid,command | grep WebContentExtension` lists the web content processes of every booted simulator, and the ones whose parent is that simulator's `launchd_sim` (the process whose command line names the simulator's device id) are its own. `kill -9` them. The page loads behind the screen, and the screen goes with it.
- `mobile/CHANGELOG.md`, "Unreleased", "Fixed".
- The recorded walk for the PR: the same steps on my simulator with before (`main`) and after screenshots and the server's request log.
- Delete `mobile/docs/specs/231-cant-reach-release-and-clear/` in the last commit.

## Step 6: verify and finish

- `swift format --in-place --recursive ios` and `bin/ci` checks; ask the coordinator for a full-suite slot, run `bin/ci` once on my simulator, release the slot with the SHA and the result.
- Implementation review by a read-only Fable subagent (at most two rounds), then push, open a draft PR (`gh pr create --draft`), wait for green CI, `gh pr ready`, add the assignee, send `worker_done`.
