# Feature 230: Large text on the two native screens, and the "Can't reach" screen announced

**Status:** Approved at Gate A, with AC10 changed to a follow-up Issue
**Issue:** #230
**Branch:** `mobile/230-large-text-voiceover`

## Problem

The iOS shell has two native screens, the Server screen and the "Can't reach" screen (`docs/server.md`). Both use the system's text styles, so their text grows with the person's text size setting. Two gaps remain.

1. **Clipping.** The "Can't reach" screen centers a vertical stack on the middle of its view and has no scroll view. When the text and the two buttons are taller than the screen, as at the largest accessibility text size on a small phone or in landscape, the top and bottom of the stack fall off the screen and cannot be reached. The Server screen already lays out in a scroll view, but nothing checks it at the largest size, in landscape, or with the keyboard up (the field takes focus when the screen appears).
2. **Silence.** When the "Can't reach" screen replaces a page, VoiceOver is not told. Its focus stays on whatever it was on, which is a page the person can no longer see, and the new screen's text is never read.

## Goals

- Both screens are usable at the largest accessibility text size (`AccessibilityXXXL`), in portrait and landscape, on the smallest phone the app supports: every control can be reached and tapped, every line of text can be read in full, and nothing is cut off.
- With the keyboard up, the Server screen's controls can be scrolled into view. After an invalid Save, the message under the field can be scrolled into view too.
- At the system's default text size, the "Can't reach" screen looks as it does today: its content centered in the screen, not scrolling.
- When the "Can't reach" screen appears, VoiceOver is told the screen changed and moves to its message, "Can't reach `<server>`." While it is up, VoiceOver cannot reach the page's content behind it. The native bar (its title, Back and "Server" button) stays reachable, as it is visible above the screen.
- `docs/server.md` states the rule, and `docs/android.md` carries it into the Android plan.

## Non-goals

- Anything about how the screen holds or releases the page behind it, or about a reload that succeeds while the screen is up: that is Issue #231. This feature adds a flag that hides the page's content from VoiceOver while the screen is up, and changes nothing about the page's lifetime.
- Where VoiceOver's focus goes after "Try again" removes the screen. That stays the system's.
- The Server screen's own VoiceOver behavior. A sheet is announced by the system when it is presented, and the screen's message already posts an announcement (`docs/server.md`, "Saving").
- Changing any copy, color or control of either screen, or the library's own error view (a page the server answered with an error, which Hotwire Native draws).
- Pages the web app serves. How they behave at large text is the web app's.
- Landscape for the rest of the app. `Info.plist` already allows it for iPhone; this feature only checks the two native screens in it.

## Decisions

**D1. The "Can't reach" screen scrolls and centers.** Its stack sits in a scroll view that fills the screen.

- When the stack fits, it is centered between the top and bottom of the safe area, as today, and the screen does not scroll or bounce. The content's minimum height is tied to the scroll view's safe-area height, not its frame, so a stack that fits never scrolls.
- When it does not fit, the content starts at the top with its top edge reachable (a stack centered with `top >=` and `bottom <=` limits, or a minimum-height container, never one centered by its middle alone), so the message is in view first and the buttons are reached by scrolling.
- The stack's width is pinned to the view's layout margins, so the message wraps and in landscape the content stays clear of the notch and the home indicator's side.
- A button's title wraps and is never cut off at any size; at the default size the buttons look as they do today. The screenshots show this, because the buttons carry explicit labels and a UI test cannot see a cut title.

The plan records how the layout is built.

**D2. The screen announces itself, through a poster that can be replaced.** `ConnectionErrorView` takes a closure that posts an accessibility notification, with the system's `UIAccessibility.post(notification:argument:)` as its default. When the view is added to a page (`cover(_:)`), it posts `.screenChanged` with its message label as the argument, so VoiceOver moves to the message. This is an ordinary parameter with a production default, in the same way `ServerChecking` is passed to the server form; it is not test-only code (`mobile/AGENTS.md`, "Standing rules").

- **Timing.** A connection can fail while a push is still animating, and the system posts its own `.screenChanged` when a transition ends, which would move focus off the message. So the post waits for the page to settle: while the page's view controller has a `transitionCoordinator`, the post is made in that coordinator's completion handler (also when the transition is cancelled), and never after a fixed delay. A page that is not yet in a window posts when its view first moves into one. A page that is already in a window with no transition running posts at once. The view finds its page's view controller through the responder chain, or `cover(_:)` takes the view controller; the plan picks which.
- **Once per showing.** A screen is announced once each time it is shown, so another failure that shows a new screen announces again. A screen removed before its post is due ("Try again", or a replacement by a newer screen) posts nothing. A screen that leaves and re-enters the window (a page pushed over it, then Back) is not announced again, because it was never replaced.
- **The notification is made with `@MainActor`** isolation, as the app's other UI code is.

**D3. The screen hides the page's content from VoiceOver.** `accessibilityViewIsModal` is true on the screen, so VoiceOver does not reach the page's content, which is a sibling of the screen, while it is up. The native bar belongs to the navigation controller, not to the page's view, so Back and "Server" stay reachable, which is wanted: they are visible and usable. A unit test checks that the flag is set; what it does on a device is checked by hand (D5).

**D4. The Server screen changes only if a test shows it must.** The Server screen is checked first, by the UI tests of D5, at the largest size in portrait and landscape with the keyboard up. It is changed only to fix what those tests find. If it already passes, its code is left alone and the tests stay as its guard.

**D5. How it is checked.**

- **Unit tests**, app-hosted, `@MainActor`, with the message label exposed as an internal property. (a) The announcement of D2, in the three cases: a settled page in a window, a page mid-push in a navigation controller (zero posts at once, one after the transition's completion), and a screen removed before its post is due (none). (b) The flag of D3 is set. (c) The layout of D1, in a `UIWindow` on the app's scene whose trait overrides set the text size (`window.traitOverrides.preferredContentSizeCategory`, an iOS 17 API, so no hook in the app), with a fixed address text and a hosting view controller whose `additionalSafeAreaInsets` are asymmetric (for example top 100, bottom 20, left 30, right 10), so that centering on the frame instead of the safe area fails. At the default size the stack's middle equals the safe area's middle within half a point, it stays inside the horizontal safe area, and the content does not scroll. At `AccessibilityXXXL` in a window 667 by 375 points the content starts at the scroll view's top and is taller than its visible height. "Does not scroll" means `contentSize.height <= bounds.height - adjustedContentInset.top - adjustedContentInset.bottom`.
- **UI tests**, in a new `LargeTextUITests` file in `ios/TrucebearerUITests/`, launch with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`, which sets the size for the launch without any test-only code in the app. They set the device orientation and put it back to portrait in teardown, so it never leaks into another test. The Server screen's tests need the software keyboard: a Simulator with a hardware keyboard connected shows none, so each asserts the keyboard exists before relying on it, and the failure message says to turn off "Connect Hardware Keyboard" in the Simulator's I/O menu (the README's test notes say it too). Whether the CI runner shows the software keyboard is the first thing the plan confirms. Their drags start and end inside the scroll area above the keyboard, because the screen dismisses the keyboard on a drag that ends over it.
- **Screenshots** of both screens at that size, in both orientations, on the smallest phone available, and the same with the keyboard up for the Server screen, published to the pull request's folder on the `pr-media` branch (`docs/repository-layout.md`, "Pull request media").
- **By hand, with VoiceOver on a phone** (the Simulator has none, and XCUITest does not honor `accessibilityViewIsModal`): the manual check gains a step, covering both a first load and a failure after a visit from a loaded page. On a phone against the hosted instance the failure is made with Airplane Mode: on before launch for the first load, and on before tapping a link for the failure inside a loaded page. The pull request does not wait for it: Issue #254 tracks the real-iPhone walk, and the README step is how it is done (AC10).

**D6. The smallest phone.** The smallest phone iOS 17.2 supports is a 4.7 inch iPhone SE (2nd or 3rd generation). The installed simulator runtimes start at iOS 26.1, so iOS 17.2 itself cannot be run here. The tests run on a simulator of the iPhone SE (3rd generation), made on iOS 26.3 for this work, and on the iPhone 17e. `ios/bin/ci` and CI keep their default simulator, the iPhone 17; the small-phone run is a local one with `IOS_DESTINATION`, recorded on the pull request, and does not change the script or the workflow. What stays owed to the maintainer is a pass on a real iPhone or an iOS 17.2 simulator, at the largest size in both orientations, with VoiceOver, tracked as Issue #254.

## Acceptance criteria

1. **Unit:** showing a `ConnectionErrorView` on a settled page that is in a window posts one `.screenChanged` notification whose argument is the message label, with the text "Can't reach `<server>`.". Showing a second one over the first (as `cover(_:)` replaces the earlier screen) posts one more, for the second. On a page in a navigation controller whose push is still animating, nothing is posted at once and one notification is posted when the transition completes. A screen removed before its post is due posts nothing.
2. **Unit:** the screen's `accessibilityViewIsModal` is true. This checks the flag and is not evidence of what VoiceOver does.
3. **Unit, layout:** as D5 (c) states: with asymmetric safe-area insets the content at the default size is centered in the safe area, inside it horizontally, and does not scroll; at `AccessibilityXXXL` in a 667 by 375 window it starts at the top and is taller than the visible height.
4. **UI, "Can't reach" at `AccessibilityXXXL`, portrait and landscape:** for the fixture's address, the message is fully on screen at rest, and "Try again" and "Change server" can each be made tappable by scrolling.
5. **UI, Server screen at `AccessibilityXXXL`, portrait and landscape, keyboard up:** the field, "Use the default" and Save can each be made tappable by scrolling, with the keyboard still up.
6. **UI, Server screen at `AccessibilityXXXL`, portrait and landscape:** after an invalid Save the message under the field can be scrolled into view. Saving disables the field, which puts the keyboard away, so no keyboard is expected.
7. **UI, default size:** the existing tests that tap "Try again", "Change server" and Save still pass unchanged.
8. The existing unit and UI tests still pass, and `ios/bin/ci` is green.
9. `docs/server.md` states the rule once, in one short section with an "On iOS" note; `docs/android.md` carries the same rule for Android; `CHANGELOG.md` records the change; the manual check in `README.md` gains a large-text step and a VoiceOver step.
10. **By hand, with VoiceOver, on a real iPhone, after merge** (Issue #254, which goes with the iPhone checks of #244; the pull request does not wait for it): for a first load and for a failure inside a loaded page, VoiceOver moves to the message, cannot reach the page's content, and still reaches Back and the "Server" button. This feature's pull request adds the README step and cites the Issue.
11. **Evidence on the pull request:** screenshots on the `pr-media` branch of both screens at `AccessibilityXXXL` in both orientations on the iPhone SE (3rd generation) simulator, the Server screen with the keyboard up, "Can't reach" in landscape on a notched phone (the iPhone 17e) to show the clearance, and "Can't reach" at the default size; and the command, with `IOS_DESTINATION`, of the small-phone run.

**Definitions.** "Tappable" means the element exists, is hittable, its frame lies inside the app's window, and, with the keyboard up, does not intersect the keyboard's frame. "Fully on screen" means the message's frame lies inside the window with its top at or below the bottom of the navigation bar. "Scrolled into view" means the element's frame lies inside the window and does not intersect the keyboard's frame if one is present. XCUITest cannot read the safe area, so the unit test of D5 (c) checks the horizontal clearance and the screenshots show it.

## Documents

- **`docs/server.md`.** One short section, "Large text and screen readers", after the two screens' sections, states the rule: at the largest text size and in landscape both screens scroll and nothing is cut off; with the keyboard up the Server screen's controls and message scroll into view; when the "Can't reach" screen appears a screen reader is told and moves to its message, and cannot reach the page's content behind it, while the native bar stays reachable. An "On iOS" note names `AccessibilityXXXL`, the scroll view, the `.screenChanged` notification and `accessibilityViewIsModal`.
- **`docs/android.md`.** Under "What it shares with the iOS shell", a short bullet: both screens scroll and nothing is clipped at the largest font scale in portrait and landscape; the "Can't reach" screen is announced by TalkBack when it appears (a window state change or a live region) and hides the page's content behind it; and an instrumented test at the largest font scale is added to "Tests".
- **`README.md`.** A step for large text in the simulator list, and a step for VoiceOver in the iPhone list, written as standing instructions ("on the smallest iPhone you have"), with nothing about what is owed. They stay short, because other pull requests edit the same lists.
- **`CHANGELOG.md`.** One "Fixed" entry under "Unreleased".

## Approaches considered

- **Announcement.** (a) An injected poster with the system's call as its default, tested by a unit test. (b) Call `UIAccessibility.post` directly, which can only be tested through VoiceOver or not at all. The coordinator picked (a).
- **Layout.** (a) A scroll view around the existing stack, with a minimum height so a short stack stays centered. (b) Replace the stack with a table or collection view. (a) is the smallest change that keeps today's look and matches how the Server screen does it. The builder may use another way if it keeps the goals.
- **Checking.** (a) UI tests at the largest size, which test the real app. (b) Unit tests of laid-out views, which are faster but do not see the keyboard, the safe area or rotation. The coordinator picked (a), with unit tests for the announcement and the layout rule.

## Open questions

None. The real-device pass (D6, AC10) is tracked as Issue #254.
