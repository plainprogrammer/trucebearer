# Reach "Sign in" and "Account" from the native bar (Issue #220)

Status: approved. The maintainer settled the one product question: sheets carry no button (below).

## Why

Inside a shell the web app leaves out its own page header (web #215), and that header held the only link to "Sign in" and "Account" on every page. Until this ships the web app shows the link on the home page only, for native requests, so it is one tap from the start page and out of sight inside a game. The shell should carry the link itself, in the native bar, so that one tap reaches "Account" when signed in and "Sign in" when not.

## Goals

- From the start page and from any pushed page (the maintainer's reading of the Issue's "any screen"), one tap on a native bar button reaches Account when signed in and Sign in when not.
- The shell holds no account state and makes no request of its own to find out.
- The button never collides with the start page's "Server" button, with Back, or with the sheet close control that Issue #233 adds.
- The rule is written in `mobile/docs/navigation.md` and binds both shells.

## Non-goals and anti-goals

- No signed-in indicator, name or avatar in the bar. The page that opens says who is signed in.
- No bridge component, no JavaScript evaluation, no cookie reading, no new request. A shell stays thin (`docs/architecture.md`, "The boundary between the app and the native shells").
- Never hide or replace anything a page shows. A page that still draws its own header keeps it.
- No change to `web/`. Anything wanted from there becomes an Issue.
- Not built here: the sheet close control (#233) and the Android shell (#214). This spec states where they sit so they fit.

## What the web app serves today (read only)

| Request | Signed out | Signed in |
|---|---|---|
| `GET /account` | 303 to `/sign-in` (`require_account`) | the Account page |
| `GET /sign-in` | the Sign in page | 303 to `/account` |

So either address resolves the person's state by itself. Both routes exist at every release that has accounts.

## Approaches

1. **One button, one fixed target `/account`; the web app resolves it. (Chosen.)** Signed in, the page is Account. Signed out, the app redirects to Sign in, which the library replaces in place, so the stack gets one page. No state in the shell, nothing extra on the wire, works against every instance. Cost: the button cannot say "Sign in" or "Account"; it has one neutral label.
2. **The shell learns the state and switches label and target.** It would need a page-provided signal (a meta tag the web app does not serve, a bridge component the shell rules out, or reading the cookie, which is the account state the shell must not hold) and would show a wrong label when the signal is stale after signing in or out inside a push. More parts, a web change, and a shell that cannot work against an older instance. Rejected.
3. **Bring the link back into every page for native requests.** Undoes web #215, whose point is that the bar and the page read as one surface. Rejected.

## The design

### The button

- A bar button on the trailing (right) side of the navigation bar: the SF Symbol `person.crop.circle`, VoiceOver label "Account", accessibility identifier `account-button`. The label is the same whether or not the person is signed in, because the shell does not know; the page it opens says which one it is. An icon rather than text so it never crowds a long page title or Back.
- A tap routes the current server's `/account` through the navigator, as if a link to it had been tapped. The page pushes (it matches no sheet rule). Signed out, `/account` redirects to `/sign-in`, which also pushes; the library re-proposes a followed redirect as a replace, so the stack holds the one Sign in page and Back returns to the page the person was on.
- A tap while Account is already on top replaces it with itself. A tap while Sign in is on top pushes `/account`, the redirect to `/sign-in` then lands on the page directly below the top one, which the library resolves by popping, so the one Sign in page stays. Both are the library's own stack behavior (`navigation.md`, "Pushing, and going back"), no shell code.
- A person who signs in after tapping the button lands where the web app sends a fresh sign-in (a return path an earlier page stored, else the passkey offer on a first sign-in, else the start page), not on Account: the web app stores no return path for `require_account`. The button promises to reach Account or Sign in, nothing more. The landing improves once web Issue #253 ships, which stores `/account` as the return path for a signed-out visit; the shell does not depend on it.

### Where it appears

- **The start page and every page that pushes** (a proposal in the default context). The library routes by that context, so it is exactly the screens that land on the main stack. The rule is about the screen, not the page it shows: a screen opened by a default-context visit carries the button whatever page later loads in it (a form the web app sends without Turbo loads in place, `navigation.md`), and a sheet's screen never does, whatever loads in it. The sheet's redirect to Sign in therefore shows with no button on a cold-booted sheet, where the library follows the redirect inside the sheet; on a warm sheet the library may instead close it and replace the page below, with the button. The manual check walks both.
- **Not on a sheet** (a proposal in the modal context). The Issue says "any screen"; the maintainer narrowed that to the start page and pushed pages. A sheet is one form or confirmation a person finishes or dismisses; an Account page pushed inside it would leave them in a modal flow whose only way out is the sheet's Back. To reach Account from a sheet, close it first (swipe down, or the close control #233 adds), then tap the button.
- **Not on the native Server screen**, which is its own sheet outside the navigator, nor on the in-app Safari browser for other hosts.
- **The "Can't reach" screen and the library's error view** cover the page beneath a navigation bar that still carries the button. A tap there only fails again; it is harmless and is left alone.

### How it sits beside the other bar controls

| Side | Start page | Pushed page | Sheet |
|---|---|---|---|
| Leading | "Server" | Back | Back inside a sheet's own stack |
| Trailing | Account | Account | empty (the button is absent), so nothing blocks a trailing control later |

The button takes the trailing slot, which no screen uses today, so it coexists with Server and Back, both leading. The sheet has no Account button, so whatever control Issue #233 adds to a sheet, on either side, cannot collide with it, and its pull request writes that control's rule. Nothing here is written into `navigation.md` about a close control that does not exist yet. (The library's optional Done button for modals, off by default, would use the trailing slot of a sheet; the shell does not turn it on.)

### Against an instance that still draws its own header

An instance older than web #215 draws its header, with its own "Sign in" or "Account" link, in a shell too. Then the page shows its link under the bar, and the bar shows the button: two ways to the same page. That is harmless, and the shell does not hide the page's link (thin shells). Nothing detects such an instance. Both resolve through `/account` or `/sign-in`, which every release with accounts serves.

### The home-page link row

The row in `web/app/views/home/index.html.erb` shown for native requests duplicates the button once the shell ships. It should go, as web Issue #252. That is safe because the shells are in no release and are not distributed, so no installed shell lacks the button. Until the web change ships, the start page shows both, which is harmless.

### Code shape (iOS)

- `ServerAddress` gets `accountURL` (`/account` on the origin), beside `startURL`, with a unit test.
- One view controller class, a `HotwireWebViewController` subclass, carries the trailing button and calls an `onAccount` closure. `StartPageViewController` becomes a subclass of it and keeps adding only the "Server" button.
- `ShellCoordinator.handle(proposal:)` returns the start page controller for the start URL, the library's default controller for a modal-context proposal, and the account-button controller for every other proposal. `onAccount` calls `self?.navigator?.route(store.current.accountURL)` through the coordinator's own weak-captured `navigator` property, not the `from navigator` parameter, so a controller of an old navigator never keeps it alive after a server switch.

## Tests

Fixtures: pages `/account` (title "Account") and `/sign-in` (title "Sign in"). The fixture server runs in the test runner's process, so the test switches it with a property on the responder, as `healthStatus` already works, and needs no launch argument and no test-only app code: a `signedOut` flag makes `/account` answer 303 with a `Location` of `/sign-in` (the responder gains a `Location` header and the 303 reason). The start page links to `/page` (a push) and `/games/new` (a sheet) already.

UI tests (XCUITest):

- The start page has the Account button (trailing) and the Server button (leading) together.
- Signed in: tap Account on the start page, "Account" shows; Back returns to the start page.
- Signed out: tap Account from the start page, "Sign in" shows; the redirect replaced rather than pushed, so one Back returns to the start page, with the "Server" button hittable (no second page was left on the stack).
- Signed out, on Sign in: tap Account again; "Sign in" still shows and one Back returns to the start page.
- From a pushed page (`/page`): the button is there, and a tap reaches Account with Back returning to that page.
- A sheet (`/games/new`) has no Account button: the assertion is on the sheet's own bar, `app.navigationBars["New game"].buttons["account-button"]`, because the start page's bar stays in the hierarchy beneath the sheet and does carry one.

Unit tests: `ServerAddress.accountURL` for the default and a custom origin.

## Documents

- `navigation.md`: a new rule, "The Account button" (what it is, the fixed target and why one button is enough, where it appears and not, how it sits beside Server and Back, that a sheet has none, older instances). Two existing sentences it makes false are corrected in the same change: the opening line that a shell's navigation code goes no further than the Server button, switching servers and the "Can't reach" screen, and the "Sign out" note, whose start page now has the Account button but still no "Server" button. The documents' reliance on the web header's "Trucebearer" link, which a shell's pages no longer draw, belongs to Issue #223 and is not touched here.
- `android.md`: one line saying the Android shell carries the same button as a trailing top-bar action on the same screens, with the same fixed target.
- `server.md` is untouched except that "Signing in inside a shell" can name the button as the way to Sign in.
- `README.md`'s manual check gets the button added to the steps that sign in, and a step for the warm-sheet redirect above (a small edit; #223 also edits it).
- `CHANGELOG.md`: one "Added" line under Unreleased.

## Left to the builder

The symbol's weight and tint (it takes `BarText` like the Server button), and how the redirect test waits for the page.
