# Feature 215: Leave out the page's own header inside the native app

**Status:** Approved (Gate A, by the coordinator under the maintainer's delegation)
**Issue:** #215
**Branch:** `web/215-native-header`

---

## Problem Statement

Inside the native shell (`mobile/`), the native navigation bar already shows the page's title and a Back button. The web page's own header, which holds the app name and one link ("Sign in" or "Account"), doubles the bar: two title rows stacked at the top of every screen, on a screen that is only a few hundred points tall. The header is also the app's one documented place for "Sign in" and "Account" (`docs/behavior/access.md`, "Where sign-in is reached"), so leaving it out needs another way to reach them.

The shell never waits for this change. It works against the web app as it is and against instances that never upgrade, so nothing here may need a shell change.

## Goals

- A request from the native shell gets the page without its header; every other request gets exactly the page it gets today.
- "Sign in" and "Account" stay reachable inside the app, by a route that needs no change in `mobile/` (D1).
- Everything else the header's removal could take with it survives: the page `<title>`, the `main` landmark, the footer, and every banner and flash (D3).
- `docs/design-system.md`, "The frame", states the rule, and request specs and a system spec at a phone width prove it.

## Non-Goals

- Any change in `mobile/` (the shell's rules, its bar, its buttons). The native-bar button in D1 is a `mobile` Issue the coordinator files, and this feature does not depend on it.
- Hiding anything else in the native app: the footer, the action area and the page's own headings stay.
- A native-only stylesheet, a second layout, a bridge component or a new route.
- The navigation-rules endpoint (#216) and any change to which pages are sheets.
- Changing a browser's page in any way, headers and body included.

## Users and Context

**Primary users:** a person playing or hosting through the native app, on a phone, in portrait.
**Secondary users:** the maintainer; whoever builds the Android shell, which sends the same user agent marker.
**Context:** the shell's bar shows the page's `<title>` and a Back button, and its stack always has the home page (`/`) at the bottom, which the rule `^/$` makes the start page (`mobile/docs/navigation.md`, "Pushing, and going back"). The web view sits below the bar, so the page's top unsafe inset is zero.

## Decisions

**D1. How "Sign in" and "Account" stay reachable: a link row on the home page, in the native variant only. Settled by the maintainer.** Under "Join a game" the native home page shows one more secondary button: "Sign in" (to `/sign-in`) when nobody is signed in, "Account" (to `/account`) when someone is. On a phone it sits in the same stack as the other two buttons, one tap from the start page, which Back always reaches. It is not on other pages: from deep inside a game a person goes Back to the start page first. The footer is untouched. Facts that go with the ruling: the signed-out home page already has "Sign in to host a game", which also reaches `/sign-in`, so a signed-out native person has two routes there; the seat page's callout already links "Your account" in some states.

The ruling's end state is a native-bar "Account" button drawn by the shell. That is a `mobile` Issue, filed by the coordinator and never this feature's dependency, and the row must not get in its way: it is one conditional block in the home page and nothing else uses it (no route, no setting, no class, no stylesheet rule, no script), so when the button lands the row is removed by deleting that block and its spec, and no other web change is needed.

**D2. How a native request is detected: turbo-rails' own check.** `hotwire_native_app?` (alias `turbo_native_app?`) is already a helper in every controller and view. It is true when the user agent contains "Hotwire Native" or the older "Turbo Native", which is the marker the shell sends by default (`mobile/AGENTS.md`). The layout and the home page call it directly. No new helper, no setting and no cookie, so nothing collides with other work that might add its own "is this the native app" helper, and a shell keeps working against an instance with no change. The variant depends on that one request header and on nothing else, such as the path or the account.

**D3. What is left out: the `<header class="app-header">` element and what is inside it, and nothing else.** The element holds the app-name link to `/` and the sign-in or account link. What the header never carried, and so is untouched: the `<title>` (in `<head>`, read by the native bar), `<main>` with its flash `role="status"` line, its banner and the step-in bar, the footer, and the action area. There is no skip link in the app today, so none is lost. The landmarks in a native page are `main` and the footer's `contentinfo`, with no `banner`. The app-name link goes too: Back and the start page rule are how a person reaches `/`, so nothing needs the link.

**D4. Caching: no variant can leak into the other.** The two variants differ only in HTML produced per request. No fragment cache, no `fresh_when` and no `stale?` is used by a layout or page, so no stored fragment holds either variant. Most pages send `Cache-Control: no-store` and the rest (About, join, the style guide) Rails' default `max-age=0, private, must-revalidate`; neither lets a shared cache store the page, and a browser's or web view's own cache belongs to that one client. `stale_when_importmap_changes` only feeds an ETag, and no page answers a conditional request. The Turbo Drive snapshot cache lives in one web view. The live streams never carry the layout: the status stream's payload is the seven status rows, and the others send a content-free refresh that each phone answers with its own request, so a native phone's refresh gets the native page. `Vary: User-Agent` is not added: a response that is private to one client does not need it, and it would change a browser's response headers.

**D5. The shell's browser check.** `ApplicationController` has `allow_browser versions: :modern` (Safari 17.2, Chrome 120). A Hotwire Native request is judged by the web view's own user agent with the shell's marker in it. The library sets the marker as the application name, which replaces the default `Mobile/15E148` token, so the iOS agent is exactly `Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Hotwire Native iOS; Turbo Native iOS; bridge-components: []`, with no `Version/` or `Safari/` token; the user agent parser then reads the iOS version from the OS token (17_2 gives Safari 17.2, 16_0 gives 16.0). The Android agent is the WebView's (`... Version/4.0 Chrome/131.0.0.0 Mobile Safari/537.36`) with the marker added. The iOS shell's deployment target is 17.2 and the Android shell uses the system WebView, so a current shell passes; the specs prove it with those two shapes, and a shell on a web view below the floor is turned away exactly as a browser below the floor is, by the same 406 page.

## Functional Requirements

- **FR-1. Detection.** The layout omits the header when `hotwire_native_app?` is true, and draws it exactly as today otherwise.
- **FR-2. A browser's page is unchanged.** For any request whose user agent does not contain "Hotwire Native" or "Turbo Native", every response body is byte for byte what it is today: no new element, class, attribute or whitespace, signed in or out. Headers are unchanged. No stylesheet or script changes, so even the fingerprints in `<head>` stay. Proved by AC-2.1 (once), AC-2.4 (the layout) and AC-2.1b (the home page row is the only other difference).
- **FR-3. The home page row.** In the native variant the home page has one extra link after "Join a game" and before the lost-seat line (which stays the last line below the buttons): text "Sign in" and `href="/sign-in"` when nobody is signed in, "Account" and `href="/account"` when someone is, as `a.button.button--secondary` inside its own `<div>`, so it never shares a line with the buttons above it. Nothing else on the page changes, and no other page has the link.
- **FR-4. What survives.** In the native variant the `<title>` is the page's own, `<main>` and the flash and banner lines inside it are present, `<footer>` is present with its one link, and the action area renders when the page supplies it.
- **FR-5. Other pages.** Static error pages in `public/` and the 406 page have no header today and change not at all. Mailers do not use this layout.
- **FR-6. The style guide.** `/styleguide` keeps its `div.app-header` sample of the frame in both variants (it is a copy, not a landmark) and gains no native sample; with a native agent the page itself loses its real `<header>` like any other.
- **FR-7. No new route, no new setting, no change to any redirect or cookie, no new CSS or JavaScript.**

## Non-Functional Requirements

- Geometry in the native variant at 360 and 390 pixels wide: no sideways scroll, the main area's own top padding is the only space above the first content, the home page's three buttons are each at least 44 pixels high, inside the column, the native row on a line of its own (the buttons are content-wide, as they are today), and the sticky action area still sticks to the bottom on a tall viewport.
- Accessibility: the row is a real link in `main`, reached in order after "Join a game".
- Fewest moving parts: one conditional in the layout, one block in the home page, no stylesheet change.

## Acceptance Criteria

- **AC-1.1** A `GET /` with the iOS shell's user agent (the exact string in D5) answers 200, and the page has no `body > header`, no `.app-header`, and no link whose class is `app-header__name` or `app-header__link`.
- **AC-1.2** The same holds for the Android shape and for a user agent containing only the legacy "Turbo Native" marker.
- **AC-1.3** The same pages, with a native user agent, answer 200 and not 406: proved for the iOS shape at OS 17_2 and the Android shape at Chrome 131 (D5), and a shape below the floor (iOS 16_0, Chrome 100) answers 406 for a native marker and for a plain browser agent alike.
- **AC-2.1** Browser byte-for-byte, proved once, not stored. No golden body is committed (a stored copy of whole pages would fail on every later legitimate edit). As a verification step before the pull request is ready, the browser-agent bodies of `/` (signed out, and signed in if cheap), `/join` and `/sign-in` are captured on `main` and on the branch and diffed with nothing masked but asset digests; the command and its empty diff go in the pull request description.
- **AC-2.4** A standing structural check that costs nothing to maintain: the layout source holds exactly one native conditional (`hotwire_native_app?` appears once), and the block it opens wraps only the `<header>` element, so no other part of the layout can differ by variant.
- **AC-2.1b** Native equals browser minus the header. Over a wider table (the home page signed out and in, a game's seat page, the host page, the join page, the sign-in page, the account page signed in, the About page), the native body equals the browser body with the `<header>…</header>` element, and on the home page the row of FR-3 (found by its `href` and class, never by position), removed, compared after whitespace is normalised.
- **AC-2.2** A request with no user agent at all gets the browser variant.
- **AC-2.3** The `Cache-Control` header of a native and a browser response to the same page are equal, and neither contains `public`. Two requests to the same URL, one of each kind, in either order, each get their own variant.
- **AC-3.1** Native, signed out: the home page's buttons are "Sign in to host a game", "Join a game", then "Sign in" to `/sign-in`. Signed in: "Create a game", "Join a game", then "Account" to `/account`. A browser's home page has only the first two. The spec asserts the ordered list of `[text, href, class]` of the home page's buttons (the two sign-in links differ in class and text), and that the lost-seat line is still the last line below them. No other page, native or not, carries the row.
- **AC-3.2** The native footer holds only "About this instance".
- **AC-4.1** Native pages keep their `<title>`: the home page's is "Trucebearer", a game page's is the page's own, and a flash `notice` and a `banner` still render inside `main`.
- **AC-4.2** The native page has exactly one `main` and one `footer` and no `body > header`.
- **AC-5.1** A system spec (it sets the user agent through the browser's `Emulation.setUserAgentOverride`, in a helper beside `with_viewport`, with a Chrome version of 120 or later so `allow_browser` passes, and clears it afterwards) with a native user agent, at 360 and 390 pixels wide, shows no header, no sideways scroll, three home-page buttons at least 44 pixels high and inside the column, the native row on a line of its own, and an action area that is at the bottom of the viewport on a page with `content_for :actions`.
- **AC-6.1** The documents agree with the rule: `web/docs/design-system.md`, "The frame" (the opening "every page has the same frame: a header" sentence and the "never hides the header … (a native wrapper decides that)" clause are amended, and the rule added), "Accessibility" (landmarks per variant), the `.app-header` catalog line and manual check 4; `docs/behavior/access.md`, "Where sign-in is reached"; and `docs/behavior/games-and-joining.md` where it describes the home page's buttons (the "Create a game" line, the lost-seat line and the route table's "the two buttons").
- **AC-6.2** `web/CHANGELOG.md` has an entry under "Unreleased".
- **AC-6.3** Existing header specs (`spec/requests/layout_spec.rb`, `header_link_spec.rb`, and the helpers that strip `header a.app-header__link`) keep asserting the browser variant unchanged.

## Error Scenarios

- A native user agent on a web view below the browser floor: 406, as for a browser (AC-1.3).
- A browser whose user agent merely contains the word "native" (for example "Native Browser"): the browser variant. Only "Hotwire Native" and "Turbo Native" count.
- A user agent that spoofs the marker on a desktop browser: the native variant, with no extra right granted. The variant changes only what the page shows.
- A signed-in person whose session ends mid-visit: the row follows the next response of the home page, as the header link did.

## The rule the design system gets

"Inside a native shell, the frame has no header: the native bar already shows the title and Back. A request is a shell's when its user agent carries Hotwire Native's marker (`hotwire_native_app?`), and only then does the layout leave out `<header>`. The page's `<title>`, `main`, footer and action area are unchanged and a browser's page is byte for byte the same. The home page then carries the link to sign in or to the account."

## Follow-ups (other sides)

- The native-bar "Account" button (D1's end state), `mobile` Issue #220 (named in the pull request description only, never in code, tests or system documents). When it lands the row is removed from the home page; nothing else in `web/` changes.
- A `mobile` Issue to reword the manual check and `mobile/docs/navigation.md` where they describe the web header and its "Trucebearer" link (README steps 2 and 12 on the shell's branch). Not a dependency.

## Open Questions

None.

## Out of Scope

The shell's own bar and buttons; the rules endpoint (#216); a bridge component; a native-only look for any other part of the page.
