# Feature 052: Brand icons and the web app manifest

**Status:** Approved
**Version:** 1.1.0
**Created:** 2026-11-29
**Last Updated:** 2026-11-29
**Issue:** #52
**Branch:** `web/52-brand-icons`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.1.0 | 2026-11-29 | Approved at Gate A by maintainer ruling, with one change. `display` is `minimal-ui`, not `standalone` (D4, AC-3.1): on iOS a standalone home-screen app keeps its cookies apart from Safari, a seat is held by a cookie, and a player could lose their seat. To make the iOS home-screen icon open a normal Safari tab, the layout's `apple-mobile-web-app-capable` meta (which makes iOS treat the page as a standalone app whatever the manifest says) is removed (D5, AC-1.6). Revisit after sign-in (#42). Iron for `theme_color` and no cache-busting are confirmed (Open Questions 1 and 3). |
| 1.0.1 | 2026-11-29 | Changed after the first Fable review (verdict: approve with changes).<br>• **B1:** an unrouted path never reaches a controller, so `/manifest` and `/service-worker` answer the framework's 404 (the static page in production), not the stranger response (D3, AC-3.7, Error Scenarios).<br>• **B2:** AC-6.2 no longer claims that `web/NOTICE` names every license on the About page (it does not; the existing license spec checks both notice files).<br>• **M1:** AC-2.6 names the helper it exercises. **M2:** AC-2.2 is top level only. **M3:** the manifest link comes from the route helper, and AC-5.1 compares parsed attributes. **M4:** routing ACs test behavior, not a comment, and D3 says what happens to `service-worker.js`. **M5, M6:** installed-app cookies and the toolbar tint are recorded in Open Questions 1 and 2 and in the Story 7 and accessibility wording. **M7:** the CI path-filter gap is stated in D7.<br>• Nits: review-only ACs are labeled, AC-1.5 and AC-4.6 tightened, AC-3.6 also sends cookies, AC-6.1 normalizes whitespace. |
| 1.0.0 | 2026-11-29 | First draft. The coordinator confirmed the route (feature, web only) and four points: one head edit in the layout, favicon links on the static pages and no manifest there, the manifest route on and the service worker off, and `web/NOTICE` updated here while the root `NOTICE` line goes into #130. |

## Problem Statement

The app still wears the Rails starter icons: a red circle for `public/icon.svg` and `public/icon.png`, no `favicon.ico`, an apple-touch icon that is that same circle, a manifest that is written but not served (its route is commented out and its colors are `red`), and a layout that links `/icon.png` as a browser-tab icon. A player who opens a game in a tab, adds the page to a phone's home screen, or installs it sees a placeholder, not the Trucebearer mark.

The brand package merged in #131 (`assets/brand/`) holds finished files for exactly these slots (`assets/brand/rails/`). This Issue puts them in the app, serves a real manifest, and links everything from the `<head>`, without changing the files and without losing their CC BY-SA 4.0 notice.

## Goals

- Every page the app draws, and every static error page, shows the Trucebearer favicon in a browser tab, with an `.ico` fallback.
- Adding the app to an iOS or Android home screen shows the brand icon (the apple-touch icon on iOS; the manifest icons, including the maskable ones, on Android).
- `/manifest.json` is a real, valid web app manifest with the app's name, colors, start URL, scope and the four brand icons (D4).
- The seven brand files in `web/public/` are byte-for-byte the files in `assets/brand/rails/public/`, and a spec fails if one differs (D7).
- The CC BY-SA 4.0 notice for the copies is kept in `web/NOTICE`, and the exact words owed to the root `NOTICE` are written down for #130 (D2).

## Non-Goals

- Turning the service worker on. The route for it stays commented out, `public/` gets no service worker, and nothing registers one. The app stays online-only (see Out of Scope).
- Offline behavior, install prompts, a custom "Add to home screen" screen, or any visible element. This Issue adds no CSS, no component and no `/styleguide` entry.
- Link-preview (`og:image`) tags and the social images in `assets/brand/social/`. They are a separate decision (see Out of Scope).
- The Android, iOS, Windows and store artwork in `assets/brand/masters/`. The shells that would use them do not exist.
- A logo or mark in the page header. The header stays text.
- Editing anything in `assets/` or any root file (`NOTICE`, `docs/`, `.github/`). Root changes are tracked in #130.

## Users and Context

**Primary users:** A player or host on a phone, who sees the favicon in a tab, may add the page to the home screen, and expects the icon there to be the game's own.
**Secondary users:** A self-hoster, whose instance shows the same icons (the artwork is licensed for it and the license says how, `TRADEMARKS.md`). A maintainer who later redraws the mark and needs a failing check when a copy and its master drift apart.
**Usage context:** Browsers fetch these files by themselves, often before any page content, and often without sending the game cookies.
**User mental model:** "The tab and the home-screen tile show the same little mark as the game."

## Decisions

**D1. Seven files, copied unchanged, under the names the brand package gives them.** All are copied from `assets/brand/rails/public/` into `web/public/`:

| File | What it is |
|---|---|
| `favicon.ico` | The favicon, 16, 32 and 48 pixels (new) |
| `icon.svg` | The favicon drawing (replaces the red circle) |
| `icon.png` | The app icon, 512 pixels (replaces the red circle) |
| `icon-192.png` | The app icon, 192 pixels (new) |
| `icon-maskable-192.png` | The maskable icon, 192 pixels (new) |
| `icon-maskable-512.png` | The maskable icon, 512 pixels (new) |
| `apple-touch-icon.png` | The iOS home-screen icon, 180 pixels (new) |

`web/public/` holds no other `.png`, `.svg` or `.ico` file directly in it (the gitignored `public/assets/` folder that precompiling fills is not part of this). `assets/brand/rails/manifest-icons.json` is not copied: it is data that the manifest view (D4) restates, and a spec compares the two (D7). The files are served as static files from the site root, so their URLs are `/favicon.ico`, `/icon.svg` and so on, with no fingerprint (D9). The app never reads `assets/brand/` at run time (`assets/` is outside the Docker build context, as for the unit icons).

**D2. How the notice is kept.** The brand artwork is CC BY-SA 4.0, © 2026 James Thompson (`assets/LICENSE`, root `NOTICE`). `web/NOTICE` already says, under "Artwork", that the logo, wordmark and icons stay CC BY-SA 4.0 "wherever they are copied in this repository, including into this folder", and then names the unit icons as the one kind of copy. A PNG or ICO can't carry a notice of its own and the files must stay byte-identical, so the notice is kept in the notice files:

- **`web/NOTICE` (this pull request).** The "Artwork" paragraph gains a sentence naming the seven files of D1 as unchanged copies of `assets/brand/rails/public/`, under CC BY-SA 4.0 (`assets/LICENSE`). A spec checks that each of the seven names is in the file (AC-6.1).
- **Root `NOTICE` (#130, a root pull request).** Its "Two kinds of file inside web/ are not under that folder's license" paragraph names the font and the unit SVGs as the files in `web/` that are not under AGPL. The seven files are a third kind. The wording owed is: *"The third is the seven brand icon files in web/public/ (favicon.ico, icon.svg, icon.png, icon-192.png, icon-maskable-192.png, icon-maskable-512.png, apple-touch-icon.png). They are unchanged copies of the files in assets/brand/rails/public/ and stay under CC BY-SA 4.0 (see assets/LICENSE)."* The word "two" in the paragraph's first line becomes "three". This spec cannot assert it (a root-only pull request does not run the web specs, and this pull request does not wait for #130), so it is a hand-off to the coordinator, who checks that the file list there matches D1.
- **The About page** reads the license map from the view (spec 051 D7), which says the app's artwork is CC BY-SA 4.0. It already covers the copies and needs no change (AC-6.2).

**D3. The manifest is served from `/manifest.json`, by Rails' own PWA controller, and nothing else.** `config/routes.rb` turns on the manifest route that the generator left commented out, as `get "manifest.json"` to `rails/pwa#manifest`, named `pwa_manifest`, with no format segment and the JSON format preset. `/manifest` (no extension) is not routed: the router raises its routing error, which is the framework's 404 (the static `public/404.html` in production), never a 500. The service-worker route stays commented out, with its comment reworded to say it is off on purpose; so `/service-worker` and `/service-worker.js` are 404 as well. The template `app/views/pwa/service-worker.js` that the generator left stays as it is, unserved and unlinked. `Rails::PwaController` does not inherit from the app's `ApplicationController`, so it reads no game cookie and sets none (checked, AC-3.6). The response keeps Rails' content type for `.json`; every browser reads a manifest served as `application/json`.

**D4. The manifest's fields.** `app/views/pwa/manifest.json.erb` is rewritten (it is the Rails template, with its `red` colors and `Trucebearer.` description):

| Field | Value | Why |
|---|---|---|
| `name` | `Trucebearer` | The app's name as the layout writes it |
| `short_name` | `Trucebearer` | 11 characters, which fits under an icon without truncation; set so a validator sees it |
| `id` | `/` | A stable identity, so a later change of `start_url` does not make a second install |
| `description` | `Enter your secret orders on your phone and have each turn adjudicated, around a physical board.` | One sentence in the app's own words; no rulebook text, no game name |
| `start_url` | `/` | The home page lists the player's saved games and offers resume (spec 028), so an installed app opens where a returning player needs it. No tracking parameter |
| `scope` | `/` | Every page of the app, including `/games/...` and `/join/...`, stays inside the installed window |
| `display` | `minimal-ui` | A seat is held by a cookie. On iOS an app opened from the home screen in standalone mode keeps its cookies apart from Safari's, so a player who joined in the browser could open the icon and find no seat. With `minimal-ui` the iOS icon opens a normal Safari tab, which has the cookie. Maintainer ruling at Gate A; it can be revisited when sign-in (#42) removes the dependence on the cookie |
| `lang` | `en` | The layout's `lang` |
| `theme_color` | `#22262B` | Iron, from `assets/brand/rails/manifest-icons.json` and `assets/brand/tokens/colors.css` (`--tb-iron`) |
| `background_color` | `#22262B` | The same file; the launch screen shows a maskable icon whose dark half is Iron, so the screen and the icon read as one |
| `icons` | the four entries of `manifest-icons.json`: `/icon-192.png` and `/icon.png` (purpose `any`), `/icon-maskable-192.png` and `/icon-maskable-512.png` (purpose `maskable`), each with its `sizes` and `type` | Exactly the brand package's list; the maskable files are the ones whose artwork sits in the safe zone |

No `orientation` (the app does not lock one), no `categories`, no `screenshots`, no `shortcuts`, no `related_applications`.

**D5. The `<head>` carries five tags, in one place.** `app/views/layouts/application.html.erb` is the only layout that draws a page (the mailer layouts are email). The 403 "creating games is turned off" page (`games/turned_off`), the stranger 404 page and the "too many tries" page all render inside it, so one edit covers them. The three lines now in the head (a PNG `icon` link, an SVG `icon` link and an apple-touch link that points at `/icon.png`) and the commented-out manifest line are replaced by:

```
<link rel="icon" href="/favicon.ico" sizes="16x16 32x32 48x48">
<link rel="icon" href="/icon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<%= tag.link rel: "manifest", href: pwa_manifest_path %>
<meta name="theme-color" content="#22262B">
```

The manifest link is written with the route helper, so the route is the one source of the URL; the other four tags are literal HTML. The `.ico` is listed first as the fallback, and the SVG second so that browsers that read SVG favicons choose it. The apple-touch icon is the 180-pixel file, not the 512-pixel one. `theme-color` has no `media` variants, because the app is light only (architecture, "Design system"). The value is the manifest's `theme_color` (D4); a spec asserts the two and the brand package's value are the same (AC-3.4). The layout's `apple-mobile-web-app-capable` meta is removed: on iOS it makes a home-screen copy run as a standalone app (with its own cookies) whatever the manifest's `display` says, which is what D4 rules out. `application-name` and `mobile-web-app-capable` stay as they are; on Android the manifest's `display` is the setting that decides, and an Android copy shares Chrome's cookies either way.

**D6. The static error pages get the two favicon links and nothing else.** `public/400.html`, `404.html`, `406-unsupported-browser.html`, `422.html` and `500.html` are plain files with their own `<head>`, served when the app can't draw a page. Each gets the first two lines of D5 (the `.ico` and the SVG) after its `robots` meta. They get no manifest link, no apple-touch link and no `theme-color`: they are not installable pages and carry their own colors.

**D7. The proof that the files are the brand package's.** A new spec, `spec/assets/brand_icons_spec.rb`, in the style of `spec/assets/icons_spec.rb`:

- reads each of the seven files in `assets/brand/rails/public/` and `web/public/` as bytes and expects them equal, through a small helper, `differing(masters_dir, copies_dir, names)`, that returns the names whose bytes differ;
- expects the image files directly in `web/public/` (`Dir.children`, not recursive; `.png`, `.svg`, `.ico`) to be exactly the seven, so a stray or renamed copy fails;
- reads `assets/brand/rails/manifest-icons.json` and expects the manifest response's `icons`, `theme_color` and `background_color` to equal it, field for field;
- reads each PNG's width and height from its header (bytes 16 to 23, no library) and expects them to equal the `sizes` the manifest declares, and the apple-touch icon to be 180 by 180;
- expects no file under `app/`, `lib/` or `config/` to name `assets/brand` (no run-time read of the root folder).

Request specs fetch each of the seven URLs and expect 200, an `image/` content type, and the same bytes. Like the unit-icon spec, the brand check reads `../assets`, so it needs the whole repository checked out, as it is locally and in CI. `web.yml` runs on `web/**` and `assets/icons/**` only. Until the root pull request #130 adds `assets/brand/**` to its path filters, a pull request that changes only a brand master does not run this spec in CI; the next web pull request does, and it runs locally always.

**D8. No visible element in the page, no CSS.** The one visible effect is outside the page: phone and desktop browsers tint their toolbar with `theme-color` (Open Question 1). The stylesheet budget (32,248 of 32,768 bytes) is not touched, `/styleguide` gets no section, and the component catalog gets no row. `web/docs/design-system.md` gains one short section, "Brand icons and the manifest", that says where the files come from, that the copies are never edited, which colors the manifest and `theme-color` use and why, and how to change an icon (change the master, render, copy again; the spec says if it differs).

**D9. Caching is accepted as it is.** Production serves everything in `public/` with a one-year `cache-control` (`config/environments/production.rb`), and these files are not fingerprinted. A redrawn icon would therefore reach browsers that already have the old one only slowly. Browsers keep their own favicon and home-screen icon caches that no header controls anyway, and the mark is expected to change rarely. If it does change, the change ships the new file under a new name and updates the head and the manifest; that is not built now (Open Question 3).

**D10. Secrecy and the route table.** The new route is a route the app answers, so it is classified in `spec/support/secrecy_routes.rb` as `"GET /manifest.json"`, `shows: :none, revealed: :none`, with a `sweep` path and a `why` text. The route-table guard and the invariance sweep then cover it: it is the same for every viewer and sets no cookie.

**D11. Specs and docs this feature touches.** No earlier spec is amended. Spec 020's plan quotes the old head lines as history; the plan is a record and is not edited. `spec/requests/layout_spec.rb` gains the checks of Story 1 (or a new `spec/requests/brand_head_spec.rb` does; the plan decides, the ACs are the same).

## URLs

| Verb and path | What |
|---|---|
| `GET /manifest.json` | The manifest (new) |
| `GET /favicon.ico`, `/icon.svg`, `/icon.png`, `/icon-192.png`, `/icon-maskable-192.png`, `/icon-maskable-512.png`, `/apple-touch-icon.png` | Static files (the first, and the last four, are new) |

## User Stories

### Story 1: The page links the brand icons (the first test)

**As a** player
**I want** the browser tab and the home screen to show the Trucebearer mark
**So that** I can find the game among my tabs and apps

**Acceptance criteria:**

- [ ] **AC-1.1** *(the first test, a request spec)* Given the home page When a browser requests `/` Then the `<head>` has a `link rel="icon"` to `/favicon.ico` with `sizes` `16x16 32x32 48x48`, a `link rel="icon"` to `/icon.svg` of type `image/svg+xml`, a `link rel="apple-touch-icon"` to `/apple-touch-icon.png`, a `link rel="manifest"` to `/manifest.json`, and a `meta name="theme-color"` of `#22262B`, once each
- [ ] **AC-1.2** Given the same response Then the head has no icon or apple-touch link that points at `/icon.png`, and no `link rel="icon"` of type `image/png`
- [ ] **AC-1.3** Given each `href` of those links When it is requested Then it answers 200 (D1, D3)
- [ ] **AC-1.4** Given the route table Then a route named `pwa_manifest` exists and no route is named `pwa_service_worker` or points at `rails/pwa#service_worker`
- [ ] **AC-1.5** Given the home page response Then it holds no `serviceWorker` and no `service-worker` text, so nothing registers a worker
- [ ] **AC-1.6** Given the home page response Then the head has no `meta name="apple-mobile-web-app-capable"`, and keeps `application-name` (`Trucebearer`) and `mobile-web-app-capable`

### Story 2: The files are the brand package's, byte for byte (D7)

**As a** maintainer
**I want** a failing spec if a copy and its master differ
**So that** the icons never drift from the brand package

**Acceptance criteria:**

- [ ] **AC-2.1** Given the seven files of D1 When each is read as bytes in `assets/brand/rails/public/` and in `web/public/` Then each pair is equal
- [ ] **AC-2.2** Given the files directly in `web/public/` (not its subfolders) Then its `.png`, `.svg` and `.ico` files are exactly the seven names of D1
- [ ] **AC-2.3** Given `assets/brand/rails/public/` Then the spec can see it (the whole repository is checked out), as the unit-icon spec checks of its masters
- [ ] **AC-2.4** Given any file of `app/`, `lib/` or `config/` Then none names `assets/brand` (no run-time read)
- [ ] **AC-2.5** Given each of the seven URLs When requested Then each answers 200 with an `image/` content type and the bytes of the file
- [ ] **AC-2.6** Given two temporary directories holding the same file names, one byte different in one of them (never the real files) When the spec's `differing` helper compares them Then it returns that name and no other

### Story 3: The manifest

**As a** player who adds the app to the home screen
**I want** the installed app to carry its own name, colors and icon
**So that** it looks like the game and opens where I need it

**Acceptance criteria:**

- [ ] **AC-3.1** Given a request for `/manifest.json` Then the response is 200, its body is JSON, and it has `name` and `short_name` `Trucebearer`, `id`, `start_url` and `scope` `/`, `display` `minimal-ui`, `lang` `en`, and the `description` of D4
- [ ] **AC-3.2** Given the manifest's `icons` Then they equal, entry for entry and in order, the `icons` of `assets/brand/rails/manifest-icons.json` (`src`, `sizes`, `type`, `purpose`), and every `src` is a file in `web/public/`
- [ ] **AC-3.3** Given each icon of the manifest When its PNG header is read Then the width and height equal its `sizes`
- [ ] **AC-3.4** Given the manifest, the layout's `theme-color` and the brand package Then `theme_color` and `background_color` equal the package's `theme_color` and `background_color` and the layout's `theme-color`, and each equals `--tb-iron` in `assets/brand/tokens/colors.css`, compared without regard to letter case
- [ ] **AC-3.5** Given the manifest Then no field is `red`, none of `orientation`, `shortcuts`, `screenshots` or `related_applications` is present, and the `description` does not contain the name of the board game the app is a companion for (`web/AGENTS.md` allows it only in plain body text)
- [ ] **AC-3.6** Given a request for `/manifest.json`, once with no cookies and once carrying a host, a seat and a step-in cookie Then neither response has a `Set-Cookie` header, and the two bodies are identical
- [ ] **AC-3.7** Given the router Then `GET /manifest.json` is recognized, and `GET /manifest`, `GET /service-worker` and `GET /service-worker.js` raise `ActionController::RoutingError` from `recognize_path` and answer 404 (never 500) when requested

### Story 4: Every page the layout draws (the 403 included)

**As a** player
**I want** the same icon on every screen, including the ones that refuse me
**So that** a refusal doesn't look like another site

**Acceptance criteria:**

- [ ] **AC-4.1** Given the pages `/`, `/games/new`, `/join`, `/about` and `/styleguide` When each is requested Then each head has the five tags of AC-1.1
- [ ] **AC-4.2** Given `POST /games` with the instance passphrase unset (the 403 "turned off" page) Then the response is 403 and its head has the five tags
- [ ] **AC-4.3** Given a stranger request, such as a game that doesn't exist (the 404 page), Then the response's head has the five tags
- [ ] **AC-4.4** Given a seat page, the host page and every other page the invariance sweep requests that the layout draws (the footer spec's method) Then each head has the five tags, and at least twelve pages are checked
- [ ] **AC-4.5** Given the "too many tries" page (the response that rate-limited routes give) Then its head has the five tags
- [ ] **AC-4.6** Given `app/views/layouts/` Then it holds exactly `application.html.erb`, `mailer.html.erb` and `mailer.text.erb`, so a new layout that draws a page fails this spec until it carries the five tags (the mailer layouts are email)

### Story 5: The static error pages

**As a** player who reaches an error page the app can't draw
**I want** the tab to keep its icon
**So that** the page doesn't show a blank globe

**Acceptance criteria:**

- [ ] **AC-5.1** Given each of `public/400.html`, `404.html`, `406-unsupported-browser.html`, `422.html` and `500.html` Then its `<head>`, parsed, has the `.ico` link and the SVG link of D5 with the same `rel`, `href`, `sizes` and `type` as the layout's
- [ ] **AC-5.2** Given the same five files Then none has a manifest link, an apple-touch link or a `theme-color`, and each still has its own `<style>` and `robots` meta unchanged
- [ ] **AC-5.3** *(review check)* Given the pull request's diff of those five files Then it adds exactly the two lines of D6 to each and removes or changes nothing else (checked by reading the diff at review; no spec holds a copy of the old files)

### Story 6: The notice is kept (D2)

**As the project's maintainer**
**I want** the license of the copies recorded
**So that** the CC BY-SA 4.0 terms of the artwork are met wherever it is copied

**Acceptance criteria:**

- [ ] **AC-6.1** Given `web/NOTICE` Then it names each of the seven files of D1 and says they are unchanged copies of `assets/brand/rails/public/` under CC BY-SA 4.0 with a reference to `assets/LICENSE`, and the existing "Artwork" sentences are kept (the file is read with its line breaks joined, as `license_map_spec.rb` reads it)
- [ ] **AC-6.2** Given the existing `spec/docs/license_map_spec.rb` Then it passes unchanged, and the "Artwork, logo and unit icons" row of the About page's license map still reads CC BY-SA 4.0 with `assets/LICENSE`
- [ ] **AC-6.3** *(review check)* Given the pull request Then it contains no change to the root `NOTICE`, `assets/`, `docs/` or `.github/`, and its description gives the coordinator the wording of D2 for #130
- [ ] **AC-6.4** Given `web/docs/design-system.md` Then it has the "Brand icons and the manifest" section of D8, and the design-system spec still passes

### Story 7: Secrecy, sameness and no visual change

**As the maintainer**
**I want** nothing about a game to leak through the new route and no page to change shape
**So that** this is a safe change whose only visible effect is the toolbar tint

**Acceptance criteria:**

- [ ] **AC-7.1** Given `spec/support/secrecy_routes.rb` Then `GET /manifest.json` is classified `shows: :none, revealed: :none` with a `sweep` and a `why`, and the route-table guard and the invariance sweep pass
- [ ] **AC-7.2** *(review check)* Given the pull request Then no file in `app/assets/stylesheets/` changes (the budget of 32,768 bytes is untouched), `/styleguide` gets no new section, and no view other than the layout and the manifest template changes (the unserved `pwa/service-worker.js` stays as it is)
- [ ] **AC-7.3** Given the existing suites (`bundle exec rspec`) Then all pass, with no spec weakened to make room for the change

## Functional Requirements

### FR-1: The files

`web/public/` holds the seven files of D1, byte-identical to `assets/brand/rails/public/`, and no other `.png`, `.svg` or `.ico` file.

### FR-2: The manifest

`GET /manifest.json` answers the manifest of D4 through `rails/pwa#manifest`. The service worker stays off (D3).

### FR-3: The head

`layouts/application.html.erb` carries the five tags of D5 and nothing that points at `/icon.png` as an icon. The five static error pages carry the two links of D6.

### FR-4: The notice

`web/NOTICE` names the seven files and their license (D2). `web/docs/design-system.md` has the section of D8.

### FR-5: The proof

`spec/assets/brand_icons_spec.rb` and the request specs of Stories 1 to 4 carry the checks of D7.

## Non-Functional Requirements

### Security

- The manifest and the icons are public and identical for every viewer. They read, set and delete no cookie, and hold no token, game data or operator text.
- No new setting, environment variable or dependency. The PNG header is read with the standard library.

### Accessibility and layout

- No change inside the page. The page markup apart from the `<head>` is untouched, so the 360-pixel layouts, the tap targets and the document outline are as they were.
- The manifest's `name` is the app's name, so the installed app's label and the page title read alike.

### Reliability

- A missing icon file fails a spec (Story 2), not a user's tab. A `/manifest` request without an extension is a 404, never a 500 (AC-3.7).

## Error Scenarios

| Situation | Result |
|---|---|
| A copy in `web/public/` differs from its master by a byte | The brand spec fails and names the file |
| An eighth image file is added to `web/public/` | The brand spec fails: the set must be exactly the seven |
| The brand package changes its icon list or colors | The manifest spec fails until the view is updated |
| A PNG is replaced by one of another size | The header check fails against the manifest's `sizes` |
| A browser requests `/manifest` | The framework's 404 (the static `public/404.html` in production); no exception |
| A browser requests `/service-worker` or `/service-worker.js` | The same 404; nothing is registered |
| Static error pages are served by the proxy rather than Rails | They still carry the favicon links (D6) |

## Open Questions

1. **D4 and D5: Iron or Ice for `theme_color`. Settled at Gate A: Iron.** Recommended: Iron `#22262B`, because the brand package states it (`manifest-icons.json`) and the three-way check (AC-3.4) ties the manifest, the head and the package together. The alternative is Ice `#A7C4D4`, the app header's own fill, so that a phone's status bar and the page header read as one surface. It would differ from the package, so the check would hold the manifest to `--tb-ice` instead and the brand file would no longer be the one source. The choice shows: Iron tints the browser toolbar dark above the Ice header of a light-only app, on every page, so this is the one visible effect of the Issue. 
2. **D4: `minimal-ui` rather than `standalone`. Settled at Gate A by maintainer ruling.** Seats are held by a cookie, and on iOS a standalone home-screen app keeps its own cookies, so a player who joined in Safari could open the installed icon and see no saved games. `minimal-ui` opens a normal Safari tab on iOS, and needs the `apple-mobile-web-app-capable` meta removed (D5, AC-1.6). Revisit after sign-in (#42). The manual iPhone check (Issue #71, not a spec) is that the home-screen icon opens Safari and shows the player's saved games.
3. **D9: no cache-busting for redrawn icons. Settled at Gate A: accepted.** Recommended: accept the one-year `public/` cache and rename a file if the mark ever changes. A fingerprinted route would be another moving part for files that rarely change. 

## Out of Scope (Future Considerations)

- A root pull request (#130): the root `NOTICE` words of D2, and the `assets/brand/**` path filters in `web.yml`.
- The service worker and any offline behavior, which needs its own decision about what the app may show without a network, and about the secrecy of cached pages.
- `og:image`, `twitter:card` and the other link-preview tags, which use `assets/brand/social/og-image-1200x630.png`.
- A logo in the page header, and the wordmark or lockups anywhere in the app.
- Android adaptive, iOS dark and tinted, and Windows artwork, which wait for the native shells (MPL-2.0 folders, later).
