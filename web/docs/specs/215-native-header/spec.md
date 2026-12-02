# Feature 215: Leave out the page's own header inside the native app

**Status:** Draft (Decision D1, how "Sign in" and "Account" stay reachable, is pending the maintainer's ruling)
**Issue:** #215
**Branch:** `web/215-native-header`

---

## Problem Statement

Inside the native shell (`mobile/`), the native navigation bar already shows the page's title and a Back button. The web page's own header, which holds the app name and one link ("Sign in" or "Account"), doubles the bar: two title rows stacked at the top of every screen, on a screen that is only a few hundred points tall. But the header is the only place the app links to sign-in and to the account page (`docs/behavior/access.md`, "Where sign-in is reached"), so removing it without a replacement would strand a person in the app with no way to sign in or reach their account.

The shell never waits for this change. It works against the web app as it is and against instances that never upgrade, so nothing here may need a shell change.

## Goals

- A request from the native shell gets the page without its header; every other request gets exactly the page it gets today.
- "Sign in" and "Account" stay reachable inside the app, by a route that needs no change in `mobile/` (D1, pending).
- Everything else the header's removal could take with it survives: the page `<title>`, the `main` landmark, the footer, and every banner and flash (D3).
- `docs/design-system.md`, "The frame", states the rule, and the rule is proved by request specs and a system spec at a phone width.

## Non-Goals

- Any change in `mobile/` (the shell's rules, its bar, its buttons). A native "Account" button is at most a follow-up `mobile` Issue (D1, Option D).
- Hiding anything else in the native app: the footer, the action area and the page's own headings stay.
- A native-only stylesheet, a second layout, a bridge component or a new route.
- The navigation-rules endpoint (#216) and any change to which pages are sheets.
- Changing a browser's page in any way, headers and body included.

## Users and Context

**Primary users:** a person playing or hosting through the native app, on a phone, in portrait.
**Secondary users:** the maintainer; whoever builds the Android shell, which sends the same user agent marker.
**Context:** the shell's bar shows the page's `<title>` and a Back button, and its stack always has the home page (`/`) at the bottom (`mobile/docs/navigation.md`, "Pushing, and going back"). The web view sits below the bar, so the page's top unsafe inset is zero.

## Decisions

**D1. How "Sign in" and "Account" stay reachable. PENDING the maintainer.** Options, with a phone-width sketch of each in words:

- **A (recommended). A link in the footer, on every page.** In the native variant the footer, which the layout already draws on every page, holds a second link beside "About this instance": "Sign in" when nobody is signed in, "Account" when someone is. On a phone: at the end of every page, under the main area and above the sticky action area, in the same 44-pixel row as "About this instance". Always on the page; on a long page it takes a scroll to the end. One partial, no route.
- **B. A link row on the home page only.** In the native variant the home page shows one quiet "Sign in" or "Account" link under "Join a game". On a phone: one tap from the start page, which Back always reaches, but not visible from inside a game.
- **C. A and B together.** More moving parts, and two places that must say the same thing.
- **D. A button in the native bar.** The shell would draw it. This needs a `mobile` change, so it can only be a follow-up `mobile` Issue, and it never helps an instance or a shell that does not have it. It may be filed in addition to A, B or C, never instead of them.

The rest of this spec is written for A. If the ruling is B or C, only FR-3, AC-3.x and the footer part of the design-system text change.

**D2. How a native request is detected: turbo-rails' own check.** `hotwire_native_app?` (alias `turbo_native_app?`) is already a helper in every controller and view. It is true when the user agent contains "Hotwire Native" or the older "Turbo Native", which is the marker the shell sends by default (`mobile/AGENTS.md`). The layout calls it directly. No new helper, no setting and no cookie, so nothing collides with other work that might add its own "is this the native app" helper, and a shell keeps working against an instance with no change. A page's variant depends on that one request header and on nothing else, such as the path or the account.

**D3. What is left out: the `<header class="app-header">` element and what is inside it, and nothing else.** The element holds the app-name link to `/` and the sign-in or account link. What the header never carried, and so is untouched: the `<title>` (in `<head>`, read by the native bar), `<main>` with its flash `role="status"` line, its banner and the step-in bar, the footer, and the action area. There is no skip link in the app today, so none is lost. The landmarks in a native page are `main` and the footer's `contentinfo` (no `banner`): the design system's "the layout owns the landmarks (`header`, `main`)" line says "in a browser" afterward. The app-name link goes too; the shell's Back and the start page rule (`^/$` replaces the stack) are how a person reaches the start page, so nothing needs the link.

**D4. Caching: no variant can leak into the other.** The two variants differ only in the layout's HTML, produced per request. No fragment cache, no `fresh_when` and no `stale?` is used by a layout or page, so no stored fragment holds the header. The pages carry Rails' default `Cache-Control: max-age=0, private, must-revalidate`, which a shared cache must not store, and a browser's or web view's own cache belongs to that one client. The ETag Rails derives from the body differs between the two variants. The Turbo Drive snapshot cache lives in one web view. The live streams never carry the layout: the status stream's payload is the seven status rows and the reveal, host-flag and other streams send a content-free refresh, which each phone answers with its own request, so a native phone's refresh gets the native page. `Vary: User-Agent` is not added: a response that is private to one client does not need it, and it would change a browser's response headers.

**D5. The shell's browser check.** `ApplicationController` has `allow_browser versions: :modern` (Safari 17.2, Chrome 120). A Hotwire Native request is judged by the web view's own user agent, with the shell's marker after it. The iOS shell's deployment target is 17.2 and the Android shell uses the system WebView, so a current shell passes; the specs prove it with the user agent shapes both shells send, and a shell on a web view below the floor is turned away exactly as a browser below the floor is, by the same 406 page.

## Functional Requirements

- **FR-1. Detection.** The layout omits the header when `hotwire_native_app?` is true, and draws it exactly as today otherwise.
- **FR-2. A browser's page is unchanged.** For any request whose user agent does not contain "Hotwire Native" or "Turbo Native", a page's response body is byte for byte what it is today, with no new element, class, attribute or whitespace, signed in or out. Headers are unchanged. The stylesheet gains rules for the native footer (a new fingerprinted file); that is the only difference a browser sees.
- **FR-3 (pending D1).** In the native variant the footer holds "Sign in" (`/sign-in`) when nobody is signed in and "Account" (`/account`) when someone is, as links of at least `--tap-min` by `--tap-min`, after "About this instance", in one wrapping row.
- **FR-4. What survives.** In the native variant the `<title>` is the page's own, `<main>` and the flash and banner lines inside it are present, `<footer>` is present, and the action area renders when the page supplies it.
- **FR-5. Other pages.** Static error pages in `public/` and the 406 page have no header today and change not at all. Mailers do not use this layout.
- **FR-6. The style guide.** `/styleguide` shows the browser variant of the frame, as today, and gains no native sample.
- **FR-7. No new route, no new setting, no change to any redirect or cookie.**

## Non-Functional Requirements

- Geometry in the native variant at 360 and 390 pixels wide: no sideways scroll, the first content starts under no empty band (the main area's own top padding is the only space above it), the footer links are at least 44 pixels in both directions and keep `--space-2` between them, and the sticky action area still sticks to the bottom on a tall viewport.
- Accessibility: the footer links are real links in the existing `contentinfo` landmark and read in order: "About this instance" then the account link.
- Fewest moving parts: one conditional in the layout, one in the footer partial, a few lines of CSS, and no new file under `app/` other than specs.

## Acceptance Criteria

- **AC-1.1** A `GET /` with a user agent of the iOS shell's shape (a web view user agent followed by "Hotwire Native iOS; Turbo Native iOS; bridge-version/...") answers 200 and the page has no `header` element, no `.app-header`, and no link whose class is `app-header__name` or `app-header__link`.
- **AC-1.2** The same holds for the Android shape and for a user agent containing only the legacy "Turbo Native" marker.
- **AC-1.3** The same pages, with a native user agent, answer 200 and not 406 (`allow_browser`): proved for the iOS shape at Safari 17.2 and the Android shape at Chrome 131 (D5), and a shape below the floor answers 406 for both a native and a plain browser agent.
- **AC-2.1** For every route in a table covering the home page, a game's seat page, the host page, the join page, the sign-in page, the account page (signed in) and the About page, the body served to a browser user agent equals a body captured before the change, as a stored fixture of the layout around a fixed `main`, or as the same page minus nothing: the native body equals the browser body with the `<header>…</header>` element removed (and the native footer link, FR-3, removed), after whitespace is normalised.
- **AC-2.2** A request with no user agent at all gets the browser variant.
- **AC-2.3** The `Cache-Control` header of a native and a browser response to the same page are equal, and neither contains `public`. Two requests to the same URL, one of each kind, in either order, each get their own variant (no leak through the response).
- **AC-3.1** (pending D1) Native, signed out: the footer holds "About this instance" then a "Sign in" link to `/sign-in`. Signed in: "Account", to `/account`. A browser's footer holds only "About this instance".
- **AC-4.1** Native pages keep their `<title>`: the home page's is "Trucebearer", a game page's is the page's own, and a flash `notice` and a `banner` still render inside `main`.
- **AC-4.2** The native page has exactly one `main` and one `footer` and no `header`.
- **AC-5.1** A system spec with a native user agent, at 360 and 390 pixels wide, shows no header, no sideways scroll, footer links at least 44 pixels in height and width, and an action area that is at the bottom of the viewport on a page with `content_for :actions`.
- **AC-6.1** `web/docs/design-system.md`, "The frame", states the rule (below), the "Accessibility" landmarks line and the `.app-header` catalog line agree with it, and `docs/behavior/access.md`, "Where sign-in is reached", names both places.
- **AC-6.2** `web/CHANGELOG.md` has an entry under "Unreleased".

## Error Scenarios

- A native user agent on a web view below the browser floor: 406, as for a browser (AC-1.3).
- A browser whose user agent merely contains the word "native" (for example "Native Browser"): the browser variant. Only "Hotwire Native" and "Turbo Native" count.
- A user agent that spoofs the marker on a desktop browser: the native variant, with no extra right granted. The variant changes only what the page shows.
- A signed-in browser whose session ends mid-visit: the footer link follows the next response, as the header link did.

## The rule the design system gets

"Inside a native shell, the frame has no header: the native bar already shows the title and Back. A request is a shell's when its user agent carries Hotwire Native's marker (`hotwire_native_app?`), and only then does the layout leave out `<header>`. The page's `<title>`, `main`, footer and action area are unchanged, a browser's page is byte for byte the same, and the footer then carries the link to sign in or to the account."

## Open Questions

- **D1, the ruling on how "Sign in" and "Account" stay reachable.** Pending. [NEEDS CLARIFICATION]
- Whether to file the follow-up `mobile` Issue for a native Account button (Option D). The maintainer's call; the spec does not depend on it.

## Out of Scope

The shell's own bar and buttons; the rules endpoint (#216); a bridge component; a native-only look for any other part of the page.
