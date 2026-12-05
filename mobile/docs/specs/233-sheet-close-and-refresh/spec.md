# Feature 233: A way out of every sheet, and a fresh page beneath a sheet that finishes elsewhere

**Status:** Draft for review
**Issues:** #233, and #262 folded in at the maintainer's request
**Branch:** `mobile/233-sheet-close-and-refresh`

## Problem

Three things in the iOS shell, found walking it against the real app (#213, #262).

1. **A sheet has no close control.** Swiping it down, or a link on its page such as "Back" or "Not now", is the only way out of "Create a game" and the other forms and confirmations (`docs/navigation.md`, "Sheets"). A person who does not know the swipe, or who uses VoiceOver or Switch Control, has no control to reach.
2. **The page beneath a sheet can come back stale.** When a sheet's form finishes on another page, the library closes the sheet and pushes that page over the page the sheet was opened from. Creating a game ends on the game's host page this way. Going Back restores the start page from Turbo's snapshot cache without asking the server, so it does not list the new game until the person pulls down.
   - The library does try to prevent this: after a form submitted in a sheet it marks the snapshot cache stale (`Session.markSnapshotCacheAsStale()`, read in the 1.3.1 checkout). The mark is consumed when the next page *starts* appearing, which is the pushed page. Turbo, in the web view, stores the page beneath as a snapshot when the pushed page renders, which is after that clear. The stale snapshot is stored after the clear, and Back restores it.
   - A form that redirects (creating a game, sending the sign-in email) is proposed as a redirect, and the library closes the sheet and only then routes the proposal. So the shell is first asked about the pushed page when no sheet is on screen any more.
3. **The UI tests close sheets by dragging the sheet's bar** (#262). The drag sometimes does not register on a loaded machine, so a test fails with no app fault. `dismissSheet` in `ShellUITestHelpers.swift` repeats the drag up to three times, and `ShellNavigationUITests.testAFormOpensAsASheet` has its own single drag.

## Goals

- Every sheet shows a native close control. It dismisses the whole sheet, including from a later step of a sheet that pushed inside itself. The same rule is written for Android.
- Going Back to a page after a sheet above it finished on another page shows current content, with exactly one request for that page at that return.
- `docs/navigation.md` states both rules.
- Every UI test that dismisses a sheet does it through one shared helper that taps the close control. At most one test checks that swiping down still works, and if its helper keeps a retry, a comment says why.

## Non-goals

- A confirmation before closing. The web page owns its drafts (D3).
- Anything about a sheet that redirects to Sign in (Issue #258). That is a separate open question; D5 says how this feature interacts with it.
- Pull to refresh on a sheet (it stays off, because pulling down dismisses a sheet), and a refresh of the page beneath when a sheet finishes *back on that page* (the library already reloads it in place).
- Pages the web app serves, and the library's own error view. Nothing in `web/` changes.
- The Server screen. It is not a Hotwire sheet and already has "Cancel" (`docs/server.md`).
- Building the Android shell (#214). This feature only writes the rule it will follow.

## Decisions

**D1. The shell builds its own sheet controller, with the system Close item.** `handle(proposal:)` returns a `ShellSheetViewController` for a proposal whose context is modal, in place of the library's default controller. It is a `HotwireWebViewController` whose trailing bar item is `UIBarButtonItem(systemItem: .close, primaryAction:)`, with accessibility identifier `sheet-close-button`. Tapping it dismisses the whole sheet, the same dismissal as the swipe, whichever step of the sheet is showing.

- It is on every sheet page and every step the sheet pushes inside itself, because every one of them is a modal-context proposal. A step also has the sheet's own Back, on the leading side, so the two never compete.
- A sheet has no Account button, so the trailing slot is free (`docs/navigation.md`, "The Account button"). The Close item goes there.
- **The library's own option was checked and not used.** Hotwire Native 1.3.1 has `Hotwire.config.showDoneButtonOnModals`, a system *Done* item added in `viewDidLoad` of a controller that has a presenting controller. Done says "I finished and saved", which is wrong for a form a person abandons; its item is built inside the library with no identifier, so a UI test would need a subclass to give it one or find it by position or translated label (`mobile/AGENTS.md`, "Testing"); and its attachment depends on the presenting controller being set while the view loads. A subclass is needed either way, and with one the shell may as well choose the right item. A controller of our own costs about twenty lines and the shell already has two like it (`ShellPageViewController`, `StartPageViewController`).

**D2. VoiceOver and large text follow #230's approach: system controls, no custom sizing.** The `.close` item is the system's, so its label ("Close", translated by the system), its button trait, its hit target and its response to Switch Control and Voice Control are the system's. The shell sets no `accessibilityLabel` on it, so a translated simulator and device read it in their own language, and sets no font or size. A navigation bar's items do not grow with the text size, and iOS shows the item's large content viewer on a long press at accessibility sizes. That is the same posture as #230's native screens, which rely on system text styles and check the result at `AccessibilityXXXL` (PR #257).

- A UI test launches at `AccessibilityXXXL` (with the same `-UIPreferredContentSizeCategoryName` argument PR #257 uses, which needs no code in the app) and checks the close control exists, is hittable and lies inside the window, and then closes the sheet with it.
- What VoiceOver announces on a phone is checked by hand: the manual check gains a clause on the iPhone list ("Close, button" is read, and a double tap closes the sheet), which the VoiceOver walk of Issue #254 covers.

**D1a. The control follows the sheet as it navigates, and when the presentation changes.**

- **A step pushed inside the sheet** (a modal-context proposal while the sheet is up) is a new `ShellSheetViewController` with its own Close item. Close dismisses the whole sheet, not one step; the sheet's own Back on the leading side is how a person goes back one step.
- **A redirect followed inside the sheet** (the cold sheet that meets Sign in, `docs/navigation.md`, "Sheets") is followed in the sheet whatever rule the destination has, so the sheet's controller, with its Close item, shows the destination. Once the sheet has loaded a page, the library instead closes the sheet and replaces the page beneath; no sheet is left on screen then, so no sheet page lacks the control.
- **A page loading in place** inside the sheet (a form the web app sends without Turbo) keeps the controller and so the control.
- **A failed load** inside a sheet leaves the controller, and so the bar and its control, in place under the library's error view or the "Can't reach" screen, so a sheet that cannot load can still be closed.
- **iPhone landscape.** On an iPhone in landscape (compact height) the system presents a page sheet full screen, where no swipe down dismisses it. The Close control is then the only way out, which is a reason the control is on every sheet and not an extra. The shell is iPhone only (`TARGETED_DEVICE_FAMILY = 1`), so no iPad presentation exists; if an iPad target is added, the same controller applies because the control lives in the bar, not in the presentation.

**D3. Closing needs no confirmation.** Closing from the control is the same as swiping the sheet down, which the system already allows without asking, and the web page owns whatever a person typed (its drafts, and the server's own validation). The sheet's `isModalInPresentation` stays false, so no confirmation prompt exists to be reached. A sheet that closes loses nothing the swipe would not.

**D4. The page beneath is refreshed when Back reveals it, not before.** Refreshing earlier would spend a request on a page the person may never return to, and could not be done anyway: while the pushed page is on screen the main web view belongs to it.

- **Trigger: the sheet opening, not its ending.** When a modal-context proposal is handled, the page on top of the main stack, which is the page the sheet opens over, is flagged "load fresh the next time Back reveals it". The shell cannot flag at the sheet's ending, because a form that redirects is proposed after the library has already closed the sheet (Problem), so no state at that moment says a sheet was just up. The opening is the one moment every route to "a sheet finished elsewhere" shares, and it needs no knowledge of how the sheet ends. Flagging is idempotent, so each step a sheet pushes inside itself flags the same page again.
- **Only after a push covered it.** A flagged page counts a reappearance only if it left the screen because a push covered it after it was flagged. In `viewDidDisappear` the page records whether `disappearReason` is `.coveredByPush` (the library's navigation controller sets it on a push and sets `.coveredByModal` when a sheet presents over the page), and only that record is consulted, never the live property, which can already read `.coveredByPush` during the push's own dismissal step. Flagging clears the record, so a push that covered the page before the sheet opened cannot count. On iPhone in landscape the system presents a sheet full screen, and the page beneath then disappears and appears again as the sheet opens and closes; that appearance must not spend the flag.
- **Effect.** The first time the flagged page starts to appear after a push covered it, before it asks the session for its restore visit, the shell clears the web view's Turbo snapshot cache (`Session.clearSnapshotCache()`). The restore visit then finds no snapshot and asks the server, once, and shows the answer. The flag is cleared as it is used. Scroll position is still restored, because a restore visit is what runs. The clear empties the whole cache, so a page deeper in the stack may be requested too when Back reaches it; that is one extra request for current content, never a stale page.
- **A cancelled Back.** An interactive Back swipe that the person cancels also starts the page's appearance. The flag is set again when the transition is cancelled, so the Back that completes still loads fresh. The cancelled attempt has already cleared the cache, so the page above is requested again when it reappears: one extra request in that rare case.
- **Why clearing the cache, not `markContentAsStale()` or a reload.** `markContentAsStale()` and `Session.reload()` reload the session's *topmost* visit, which when Back pops is the page being left, not the one revealed. Clearing the snapshot cache before a restore visit is the library's own mechanism (`visitableViewWillAppear` does the same when the cache is marked stale), moved to the moment when it works.
- **One request.** The start page is requested once when the app starts and once when Back reveals it, never twice for one return. Closing a sheet, with its control or by a swipe, makes no request: the page beneath is still on screen and is not reloaded.
- **The price of opening-time flagging.** A page that opened a sheet and then got the sheet closed with nothing finished is still flagged, so the next Back that reveals it after a push loads it fresh, once. That costs one request for content that did not change. It is accepted because the shell cannot observe how a sheet was dismissed (a swipe tells it nothing, and a form's redirect dismisses the sheet before the shell is asked), and a stale page is the worse fault.
- **A flag for a page that is replaced goes with it.** If the sheet's result replaces the page beneath (the same location, or a redirect that replaces it), the flagged controller is discarded and nothing else is touched.
- The page flagged may be any page a sheet opens over, not only the start page. Only pages that open a sheet are ever flagged.

**D5. Interaction with #258.** The warm sheet that redirects to Sign in closes the sheet first and then replaces the page beneath with Sign in (`docs/navigation.md`, "Sheets"). The start page is flagged when the sheet opens, and then the library replaces it with Sign in, so the flagged controller is discarded and what the person sees is unchanged: this feature does not make #258 better or worse. The cold sheet follows the redirect inside itself and ends by closing and pushing "Check your email", so the start page beneath it, flagged when the sheet opened, loads fresh when Back reaches it: signed in if the person signed in, where it showed the signed-out copy before. The manual check walks both. If the maintainer decides #258 by changing what the warm sheet does, D4 needs no change.

**D6. One helper dismisses sheets in the tests.** `dismissSheet(_:in:)` keeps its name and signature, so every caller is unchanged, and its body taps the sheet's `sheet-close-button` and waits for the sheet to go. It never drags. A second helper, `swipeSheetDown(_:in:)`, holds the drag, and exactly one test uses it. The drag keeps up to three attempts and a comment says why: a test-synthesized press-and-drag that ends before the sheet's pan recognizer has begun leaves the sheet exactly where it was, so repeating it is safe, and the test is the one place that must exercise the gesture. Every other dismissal in the suite is deterministic.

## Acceptance criteria

1. **Unit, the sheet controller:** a `ShellSheetViewController`'s trailing bar item is a system Close item with identifier `sheet-close-button`, no custom accessibility label, and performing its action calls the controller's close closure once. The controller has no leading item of its own (the leading side is the sheet's Back).
2. **Unit, the flag:** a `ShellPageViewController` flagged to load fresh calls its "returning fresh" closure the first time it starts to appear after being covered by a push, and not the second time; it never calls it on an appearance that follows being covered by a sheet (`.coveredByModal`), before it has been covered, or after a push that covered it before it was flagged; re-arming after a cancelled transition is a method the test calls directly (a unit test has no live transition coordinator); and an unflagged one never calls it.
3. **Unit, the trigger:** handling a modal-context proposal flags the page on top of the main stack and handling a default-context proposal flags nothing (the coordinator's decision is a small function over the proposal's context and the top controller, so a unit test can call it without a navigator).
4. **UI, a close control on every presentation:** the sheet opened by a bundled rule ("New game"), a later step the sheet pushes inside itself, and a sheet opened by a served rule (`servedSheetsSecondPage`) each show `sheet-close-button` in their bar.
5. **UI, closing:** tapping the control closes the sheet and returns to the start page, hittable. From a later step it closes the whole sheet, not one step. Closing makes no request for the start page.
6. **UI, the fresh page beneath, through a real form:** from the start page, the sheet's form is submitted with a POST that the fixture answers `303 See Other` to a page that pushes, as the web app answers a created game. Back shows the start page with content the fixture changed in between, and the fixture's log has exactly two requests for the start page after the whole sequence (the launch and the return). A second push and Back that follows, with no sheet opened between, adds no request. The test fails against `main`'s code.
6a. **UI, landscape:** with the device in landscape the sheet shows the close control, hittable inside the window, and tapping it closes the sheet (the orientation is put back to portrait in teardown, as #230's tests do).
7. **UI, large text:** at `AccessibilityXXXL` the close control exists, is hittable, lies inside the window, and closes the sheet.
8. **UI, swipe:** one test dismisses a sheet by swiping it down, and it is the only caller of `swipeSheetDown`. No other test drags a sheet.
9. The existing unit and UI tests still pass and `ios/bin/ci` is green.
10. **Documents:** `docs/navigation.md`, "Sheets", states the close control rule and the fresh-page rule, and its "Back can show the page as it was left" bullet is restated as a present-tense rule that names the one case it does not cover. The other sentences the change makes untrue are corrected (see Documents). `docs/android.md` carries the close rule. The manual check in `README.md` covers the close control (including from a later step and with VoiceOver) and the refreshed page. `CHANGELOG.md` records both under "Unreleased".

**Definitions.** "Later step" is a sheet page that links to itself with a different query, as the order picker does for each step of an order (`docs/navigation.md`, "Sheets").

## Documents

- **`docs/navigation.md`, "Sheets".** The sentence "A sheet has no close button of its own: swiping it down, or a link on its page ... dismisses it" becomes the rule: every sheet, and every step inside one, shows a Close control on the trailing side of its bar that dismisses the whole sheet like swiping it down, with no confirmation because the web page owns its drafts; the control is the system's, so it is labelled and sized by the system. A new bullet states the fresh-page rule: a page that opened a sheet is loaded fresh, once, the next time Back reveals it, and why it is flagged at the sheet's opening. The "Back can show the page as it was left" bullet is rewritten to state that Back restores a page from Turbo's cache except a page that opened a sheet. Three sentences that the change makes untrue are corrected: line 3's list of what a shell's own navigation code does (it gains the sheet's Close control and the flag), the "Not on a sheet" bullet's "only the sheet's own Back to leave it" (the bar carries Close), and the redirect paragraph's "the shell adds no navigation code for them" (the shell adds only the Close control and the flag). The cold-sheet sentence gains the start page being fresh under "Check your email".
- **`docs/android.md`.** Under "What it shares with the iOS shell", a bullet: every sheet shows a close action in its top bar (an X, content description "Close") that dismisses the whole sheet like Back, with no confirmation; the sheet destination the Android library provides (`HotwireWebBottomSheetFragment`) is where it goes, and #214 settles how. A page that opened a sheet is loaded fresh, once, the next time Back reveals it after a push. "Tests" gains the matching sheet-closes-with-its-control and Back-shows-fresh-content cases.
- **`README.md`.** In the simulator steps: step 6 says Back shows the start page *with* the new game; a new clause says "Create a game" closes with the Close control and from a later step of the picker (step 9); step 7 gains the fresh start page after the cold sheet; the iPhone list gains one clause on VoiceOver reading "Close". Small, local edits, because other pull requests edit the same lists.
- **`CHANGELOG.md`.** One "Added" entry (the control) and one "Fixed" entry (the stale page), under "Unreleased".

## Fixture and test-harness changes

All in `ios/TrucebearerUITests/`, kept small because #230 edits the same files.

- **A POST route.** `FixtureResponder` answers `POST /games` with `303 See Other` to `/game`, and serves `GET /game` as an HTML host-page fixture that loads Turbo (Turbo makes no proposal for a non-HTML answer); `/game` pushes under the bundled rules. It reads the request body by its `Content-Length` before answering, so the connection is not reset under the client. `games-new.html` keeps its `post` form, which today has no route.
- **A start page that changes.** The start page fixture shows a count of how many times the fixture has served `/`, so a stale page and a fresh one differ on screen. The count is the log's own, not new state.
- **Sheet fixtures.** `games-new.html` gains a link to `/games/new?step=2`, which the bundled rule opens as a later step inside the sheet, and `/page` is the push a test follows.
- **Helpers.** `dismissSheet(_:in:)` taps the close control (D6); `swipeSheetDown(_:in:)` holds the one retried drag.

## Approaches considered

- **Close control.** (a) The library's `showDoneButtonOnModals`: no code, but it says "Done" for a form that may be abandoned and has no identifier. (b) Our own controller with the system Close item: about twenty lines, a correct label, an identifier. (c) A custom-drawn button: worse for VoiceOver, text size and translation. Pick (b).
- **Refreshing the page beneath.** (a) Eagerly reload the page when the sheet finishes: wastes a request and cannot work while the pushed page owns the web view. (b) `markContentAsStale()` or `reload()`: reloads the topmost visit, which is the page being left. (c) Flag the page and clear the snapshot cache just before its restore visit: one request, only when the person returns, with the library's own mechanism. (d) Disable snapshot caching for all pages: slows every Back. Pick (c).
- **When to flag.** (a) When a push arrives while a sheet is up: misses a form that redirects, because the library closes the sheet first. (b) When a form submitted in a sheet finishes, then at the next push: needs a way to disarm when the person swipes the sheet away after a failed submit, and the shell cannot see a swipe. (c) When a sheet opens over a page: no state to track, covers every ending, at the cost of one unneeded request in the closed-without-finishing case (D4). Pick (c).
- **Test dismissal.** (a) Keep dragging, with a retry: a retry hides a flake. (b) Tap the close control, keeping one drag test with a justified retry. Pick (b).

## Open questions

None. The real-iPhone VoiceOver pass joins Issue #254's walk.
