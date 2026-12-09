# Release the page behind the "Can't reach" screen, and clear the screen when a reload succeeds (#231)

Side: `mobile/` (iOS shell). Working document: the pull request that ships it folds its rules into `mobile/docs/server.md` and deletes this folder.

## Why

Two edges of the "Can't reach" screen (`mobile/docs/server.md`, "The 'Can't reach' screen"). Both were checked against the pinned Hotwire Native iOS 1.3.1.

1. **A page is never released.** The library hands the shell a retry handler when a page fails. The handler holds the page and its session. The screen holds the handler and is a subview of the page's view, so page → view → screen → handler → page is a cycle. Only "Try again" breaks it, because it removes the screen. Leaving by "Change server" or Back leaves the page and its web view's session alive for the life of the app.
   Evidence: `ConnectionErrorReleaseTests` drives the real library against a port nothing listens on, reaches the screen, switches server, and the page is still alive 30 s later. The test fails on `main`.
2. **A reload that succeeds leaves the screen up.** After the web view's process ends, the library reloads the page by itself (at once in the foreground, on return to the foreground from the background). A successful reload calls `visitableDidRender()` on the page. Nothing in the shell removes the screen then, so it covers a page that has loaded until "Try again" is tapped.
   Evidence: a walk on the simulator against a local server. A page loads, a link to a page the server drops shows the screen, the server is restored, and this simulator's web content process is ended. The server logs `GET /page 200`, the bar title becomes the new page's title, and the screen still covers it.

## Behavior

- **Leaving the screen any way lets the page go.** "Change server" (when the switch happens), Back, closing a sheet whose page failed, replacing or clearing the stack, and "Try again" all end with the page and its session released once nothing else holds them. No exit path needs its own handling, because the screen no longer holds anything that holds the page.
- **A reload that succeeds removes the screen,** whatever started it: the library after the web process ended, a restore when Back returns to the page, a pull-to-refresh, or "Try again". The page is then reachable by VoiceOver again (the screen's modal flag goes with it), and VoiceOver is told the screen changed, because the person did nothing to cause it.
- **"Try again" still reloads the page** the screen covers, exactly as before, and a reload that fails again shows the screen again as a new screen, announced again.
- **Nothing from the large-text and VoiceOver rules changes:** the screen is announced once when it shows, scrolls at the largest text size, hides the page from VoiceOver while it shows, and "Cancel" on the Server screen leaves it in place.

## Design

- The screen no longer holds the library's retry handler. "Try again" reloads through the public `Visitable.reloadVisitable()` on the page, which the screen holds weakly (it already does). The page's `visitableDelegate` is the session that visited it and is weak, so nothing retains the page, and the library keeps choosing the session and the reload semantics. No library code is copied. The retry handler the library passes is not used.
  - What this relies on: `reloadVisitable()` reloads only a page that is its session's topmost visitable. The library sets that when a page starts to appear, which is before a page's request can fail, so the failed page is the topmost one in every case the shell has (first load, a pushed page, a sheet, a restore on Back). A unit test against the real library pins this for the first load and a pushed page.
- A new `ShellWebViewController` (a `HotwireWebViewController`) becomes the base of `ShellPageViewController` and `ShellSheetViewController`, and so of the start page. It overrides `visitableDidRender()` and removes the page's "Can't reach" screen, and nothing else.
- `ConnectionErrorView` takes a `retry` closure that reloads, drops its stored handler, and gains a method that removes it and posts `UIAccessibility.Notification.screenChanged` through its existing `announce` parameter.
- No new dependency and no test-only code in the app.

Rejected: keeping the library's handler and releasing it when the page leaves. It needs three leave signals (a stack pop, a sheet's dismissal, the window's root being replaced, which sends none), each with its own UIKit timing, and a missed exit leaks silently.

## Tests (test first)

Unit tests (Swift Testing, hosted), in `ConnectionErrorReleaseTests` and `ConnectionErrorViewTests`:

- Real library: a coordinator on an unreachable server reaches the screen on the first page; switching server releases the page (weak reference goes nil). A second page pushed over it fails; popping it releases it.
- Real library: the failed page is its session's topmost visitable, and "Try again" asks the server again (the screen is replaced by a new one after the second refusal).
- Real navigation controller with a screen over a page: Back releases the page; closing a sheet (present, then dismiss) releases it; replacing the stack releases a failed page in the middle of it; a page covered by a push still reloads from "Try again" after it comes back.
- `visitableDidRender()` removes the screen from a page, leaves no view with the modal flag, and posts the screen-changed notification once; a page with no screen is unaffected.
- The existing `ConnectionErrorViewTests` (layout, announcement) pass unchanged.

UI tests (against the fixture server, which gains a way to drop one path's connection):

- A page fails with the screen over it, the server is restored, and "Try again" shows the page.
- A page fails with the screen over it, the server is restored, and the person goes to Account and back (a restore visit); the screen is gone and the page shows.
- The existing screen tests (`ServerUITests`, `LargeTextUITests`) run unchanged.

The library's own reload after its web process ends cannot be started from a UI test (a test cannot end the process, and the app holds no code for tests), so the pull request carries a recorded simulator walk of it, with the server's log, and the manual check in `mobile/README.md` gains the step.

## Documents

- `mobile/docs/server.md`, "The 'Can't reach' screen" and "Large text and screen readers": states both behaviors and the iOS mechanism.
- `mobile/README.md`: the manual check step.
- `mobile/CHANGELOG.md`, "Unreleased", "Fixed".
- This spec folder is deleted in the pull request that ships it.

## Not in scope

- The library's own error view for HTTP errors (it keeps its behavior).
- Android.
