# Feature 431: The live home page and policies, built by Jekyll

**Type:** architectural
**Status:** Approved
**Version:** 1.0.4
**Created:** 2027-01-01
**Last Updated:** 2027-01-01
**Branch:** `site/431-live-site`

---

## Problem Statement

`trucebearer.app` shows a site made outside this repository. What `site/` builds is an older page, so the live source can't be reviewed or tested here, and publishing `site/` would put the old page back. The live site also repeats its styles, logo and footer in three files, and lacks the description, link preview, icons and 404 page the old one had.

## Goals

- `site/` builds the live site: the home page, the privacy policy, the terms of service, and a 404 page in the same design.
- A visitor can't tell the built site from the live one, apart from the differences listed under "Agreed differences".
- Each style, logo, footer, outbound address, map shape and piece shape is written once.
- A host can send a content security policy with no `unsafe-inline`.
- Every font, drawing, glyph and data file has a named source and license.

## Non-Goals

- Any change to the design, or to any word but those under "Agreed differences".
- Bringing the demo up to date with web 0.7.0. The pull request drafts an Issue for it.
- Publishing, or sending headers. The README documents a policy that works; nothing ships it.
- Rewriting how the map or the demo draws.
- Files outside `site/`. The pull request lists the wording that root files need.

## Users and Context

**Primary users:** a visitor, mostly on a phone, who has heard of Trucebearer; a person in the app who opens a policy.
**Secondary users:** whoever maintains the site.
**Usage context:** one visit, often by a shared link.
**User mental model:** a front page to scroll, one button to play, and plain policies.

**Words.**
- *The source* is `/Users/james/Downloads/Trucebearer-Teaser-Site/`, byte for byte what the live site served on 2027-01-01.
- *The reference* is a copy of the source with only the agreed differences a comparison would see: the footer links, and the cue hidden with reduced motion. Its diff from the source goes in the pull request.
- *The demo* is the "Join a game and take a turn" player: eleven scenes under five steps. *The map* is the background that plays a game as the page scrolls. *The cue* is "Scroll to move the pieces".
- *A stopped clock* is a page whose `performance.now` and animation frames are replaced before it loads and moved by hand, in equal steps, on both sites.

## Agreed differences

This table goes in the pull request, because the spec is deleted when it ships.

| What | Live | Built |
|---|---|---|
| Home page footer | No policy links | "Privacy policy" and "Terms of service" after "Source code", as on the policies |
| Demo without JavaScript | An empty box and a "Play" button that does nothing | In their place, the paragraph "A player scans the host’s code, picks France, orders two armies and a fleet, submits, sees the results after the host reveals, and moves the pieces on the board." |
| The cue | Always shown | Hidden, keeping its space, without JavaScript and with reduced motion, where it is untrue |
| Empty stretches without JavaScript | The sections over the map are 135% and 190% of the window's height | 70% and 100% |
| Missing address | An empty reply | A branded 404 page |
| Head | No description on the home page, no preview, one icon, a leftover `claude:search` field | Description, preview fields and image, canonical link, three icons, one theme color; no `claude:search` |
| Text size | Fixed pixels | The same size by default, and follows the reader's own setting |
| Keyboard in the demo | Tab stops on buttons drawn inside the picture, which do nothing | It skips them |
| Focus ring on the footer's links | Orange on the dark ground, 2.6 to 1 | White, 15.2 to 1, as on the other links on the dark ground |
| Optional links | None | None while blank; quiet buttons when filled in (FR-7) |
| Logo link on the policies | `./` | `/` |
| Notes to the author in the policies' HTML | Served as comments | Kept in the source, not served |

## User Stories

### Story 1: See the same home page

**As a** visitor **I want** the page I know **so that** nothing about the move is visible to me.

AC-1.1 to AC-1.3 are checked with every optional link blank.

- [ ] **AC-1.1** Given the built site and the reference, each with a stopped clock When both are photographed at 360x780, 768x1024 and 1440x900 (two device pixels to each CSS pixel in the first two), at 15 evenly spaced scroll positions from top to bottom, and every 1.5 seconds through the whole demo Then the pages have the same scroll height and every pair passes the picture rule (FR-6).
- [ ] **AC-1.2** Given reduced motion and the same three sizes When the page is scrolled to 5 evenly spaced positions Then the map keeps its first moment, the demo shows its first picture and does not start by itself, the cue is not visible and the headline has not moved, and every pair passes the picture rule.
- [ ] **AC-1.3** Given a keyboard When Tab is pressed from the top Then focus goes, in order and visibly, to "Pause" or "Play", the demo's five steps, "Play Now", and the footer's links; Enter and Space work each button.
- [ ] **AC-1.4** Given the demo is playing When it leaves the screen Then it stops, and it goes on when it returns, unless the visitor paused it.
- [ ] **AC-1.5** Given the demo or the map is on screen When the window is resized across 960 pixels Then each redraws for the new size at the same moment of the demo and of the game.
- [ ] **AC-1.6** Given the demo When it reaches its end Then it starts again; when a step is chosen while it is paused Then it plays from there; while it plays Then the current step alone has `aria-current="step"`, and at 960 wide or less the caption under it shows the current caption's words.
- [ ] **AC-1.7** Given a default text size of 32 pixels and a window 360 wide When the home page, a policy and the 404 page are read from top to bottom Then no text outside the demo's picture is cut off, overlaps other text or runs past the window's edge.

### Story 2: Read it without JavaScript

**As a** visitor whose browser runs no script **I want** the words and links **so that** the page is still complete.

- [ ] **AC-2.1** Given JavaScript is off When the home page opens Then every heading, paragraph and link is there, the demo's paragraph stands in its place, and no `button` element, empty box or cue shows, and the sections over the map are 70% and 100% of the window's height, or as tall as their words need.
- [ ] **AC-2.2** Given JavaScript is off When a policy or the 404 page opens Then it looks the same as with JavaScript on.

### Story 3: Read the policies

**As a** person in the app **I want** the policy links to work and say what they say now.

- [ ] **AC-3.1** Given the built policies and the source's When the text of each page's `body` is taken, with markup and comments removed and runs of space made one Then the two are equal, character for character, for both pages; and so are the targets of their links in order, once `./` is read as `/`, `privacy.html` as `/privacy.html` and `terms.html` as `/terms.html`.
- [ ] **AC-3.2** Given the build Then `privacy.html` and `terms.html` are at the root of the output, and no `privacy` or `terms` folder is.
- [ ] **AC-3.3** Given 360, 768 and 1440 wide When the built and source policies are photographed whole Then each pair has the same size and is identical.
- [ ] **AC-3.4** Given a policy When its footer is read Then the link to that same page has `aria-current="page"` and the other policy's has not.

### Story 4: Share it, and get lost

- [ ] **AC-4.1** Given any page Then its head has a description, `og:title`, `og:description`, `og:image`, `twitter:card`, three icons and the theme color `#22262b`; any page but the 404 also has `og:url` and a canonical link.
- [ ] **AC-4.2** Given each page Then its title is "Trucebearer", "Privacy policy · Trucebearer", "Terms of service · Trucebearer" or "Page not found · Trucebearer". The home and 404 pages are described as "Enter your secret orders on your phone and have each turn adjudicated, around a physical board."; each policy by the live page's own description.
- [ ] **AC-4.3** Given a policy Then its canonical link and `og:url` are `https://trucebearer.app/privacy` or `https://trucebearer.app/terms`, the addresses that answer without a redirect on the live host.
- [ ] **AC-4.4** Given the 404 page Then it says "That page isn’t here.", links to `/` with "Go to the home page" in the style of "Play Now" on the dark ground, with no pale band, and has the shared footer.
- [ ] **AC-4.5** Given the 404 page served for `/a/b/c` Then its styles, logo and links still work, because every address in it starts at the root.

### Story 5: Change one thing in one place

**As a** maintainer **I want** each part once **so that** a change is small and can't drift.

- [ ] **AC-5.1** Given the site's sources Then the play, source and contact addresses are link targets only through `_data/links.yml`, and the footer, logo and head are each in one file. (The policies also name `play.trucebearer.app` in their sentences; those are words.)
- [ ] **AC-5.2** Given the map data file Then its 76 area shapes, the neutral shape and all 81 unit positions equal those in `assets/map/classic-realistic.svg` and `classic-realistic.anchors.json`, and no map path is in any other script.
- [ ] **AC-5.3** Given the scripts Then the army and fleet drawings and the seven power colors are each written in one script, the drawings equal `assets/icons/`, and the colors equal those in the demo's stylesheet, which are the app's.
- [ ] **AC-5.4** Given an optional link is blank, spaces or half-written Then the home page shows nothing for it. Given all are whole Then their buttons follow "Play Now" in this order, by Tab too: guide, App Store, Google Play, supporters; each is at least 44 pixels tall, shows its focus, and its words have a contrast of 4.5 to 1 or better.
- [ ] **AC-5.5** Given a style attribute, `<style>`, inline `<script>` or event-handler attribute in a page, or a `style=` or `setAttribute('style'` in a script When the specs run Then they fail.
- [ ] **AC-5.6** Given the moved scripts and the source's, with the source's six data lines left out (`map.js` 5, 9, 10 and 11, `film.js` 169 and 170) and the data files with them When they are compared Then every line that differs falls under an edit named in FR-2. The comparison goes in the pull request.

### Story 6: Host it strictly

- [ ] **AC-6.1** Given a server that sends `default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'` When each page is opened and the demo is played from start to end, all eleven scenes, in both layouts Then the browser reports no violation and no script error, and AC-1.1's demo pictures, taken again under this policy, pass the picture rule against the reference.
- [ ] **AC-6.2** Given any page When it loads Then it asks no other host for anything and sets no cookie.

## Functional Requirements

### FR-1: Pages
**Must:** build `index.html`, `privacy.html`, `terms.html` and `404.html` from one base layout; the policies and the 404 page share a second layout, the dark title band.
**Must not:** repeat a head, logo or footer in a page.

### FR-2: Scripts are divided by what makes them change
**Must:** keep apart the map's shapes, the recorded game, the map's drawing code, the demo's phone and app screens, the demo's scenes, and the home page's own behavior. Moved code keeps its logic. These are the only edits:

1. The one object that holds the demo and the one function that wraps the map are taken apart, so their parts can stand in separate files, and the page's own script moves from the page to a file.
2. The recorded game, piece drawings, power colors, shapes and positions are read from the shared data.
3. The demo's board, which is a string of finished markup in the source, is put together from the shared shapes into the same markup.
4. A style in a markup string becomes a class, or is set through `element.style` when it is computed. The one place that finds an element by the text of its style attribute finds it by a class.

**Must not:** put a line longer than 2,000 characters in a file that also holds code, or load the map's shapes twice.

### FR-3: No inline code
**Must:** put every fixed style in a stylesheet and set every computed one through `element.style`.

### FR-4: Text sizes
**Must:** give text outside the demo's picture in `rem` and set no root size. The demo's picture is drawn at one size and then scaled, so its text stays in pixels.

### FR-5: Policies
**Must:** move the words exactly, including "Effective date: not set yet" and "US$50 (not confirmed yet)" with its highlight.
**Must not:** change a word until the coordinator sends the approved one (Open Questions).

### FR-6: The picture rule
A pair with any part of the demo's picture in the window passes when at most 500 pixels differ at all and none differs by more than 24 of 255 in any channel. Any other pair must be identical.

**Why:** the live site was photographed twice and compared with itself. At one device pixel to each CSS pixel, 219 of 222 pairs were identical; the other three had 13, 13 and 337 pixels different, by at most 20 of 255. Again at AC-1.1's pixel ratios, with the reference, 198 of 201 were identical; the other three had 40, 47 and 1,157, by at most 11. All six had the demo in view: the browser smooths edges slightly differently while layers fade. The limit stays at 500, below the worst of these, because a rare false failure only costs a second photograph. Sizes in `rem` are exact here (18 px is 1.125 rem), so they need no allowance.

**Must:**
- Show first that the comparison fails on planted faults: a block moved by one pixel; a large color changed by 3 of 255; a small one changed by 3, once in the footer's links and once inside the demo's picture (one outcome tag). Record which pictures catch each, and whether the last gets through.
- Photograph a failing pair again. It passes only if it then meets the rule, or if the live site against itself fails the same picture. Otherwise it is fixed. A limit is never raised.

**Known limit:** with the demo in view, a change to fewer than 500 pixels, all by 24 or less, gets through. Only Chrome is compared this way, so the home page and a policy are also looked at by eye in Safari on an iPhone simulator.

**By eye, in Chrome, at 360 and 1440 wide:** the home page, both policies, the 404 page, the page without JavaScript, and the closing section with every optional link filled in.

### FR-7: Optional links
**Must:** show each as an outlined button under "Play Now", in the closing section: the words "Read the guide", "Download on the App Store", "Get it on Google Play", or the supporter's name, white on the dark ground with a 2-pixel Ice `#a7c4d4` edge, in 1.125rem semibold ("Play Now" is 1.5rem), with the same white focus ring.
**Must not:** bring back the old page's "Get the app" and "Support the project" headings or its sentence "Trucebearer is free and open source."

### FR-8: Sources and licenses
**Must:** the README names, for each, where it came from, its license and how to refresh it, or that it is fixed.

| Piece | Source | License |
|---|---|---|
| Fraunces | Already in `site/` | OFL 1.1, `OFL.txt` |
| IBM Plex Mono Medium, Latin | `@ibm/plex-mono` 2.5.0, the same file the app serves | OFL 1.1, its own text published beside it |
| Map shapes and positions | `assets/map/classic-realistic.svg` and its anchors | CC BY-SA 4.0 |
| Recorded game | The seven-agent playtest of 2026-12-24, Spring 1901 to Fall 1904: every order and result from the app's database. Played by AI agents. No names. A fixed recording; its records are not in the repository | CC BY-SA 4.0 |
| Piece drawings | `assets/icons/` | CC BY-SA 4.0 |
| Five glyphs in the demo | Tabler Icons v3.53.0 | MIT, its text published beside the scripts |
| The demo's app screens | Rebuilt from `web/`'s views and stylesheets | Pending (Open Questions) |

**Must not:** say that people played the recorded game.

### FR-9: The old page goes
**Must:** remove `_includes/table.html`, `assets/site.css` with its light and dark colors, `assets/brand/wordmark.svg`, the old page's headings and sections in `index.html`, and the specs that only checked them (the table artwork, the theme contrast pairs, "moves nothing", the two theme colors). Specs that still hold are kept and widened to the new pages.

### FR-10: The documents say what is true
**Must:** rewrite `site/docs/page.md`, `site/AGENTS.md` and `site/README.md` for the new site, and change these rules:

| Rule now | Becomes |
|---|---|
| No `script` element; nothing animates | Scripts from files on this site only; motion follows reduced motion |
| No `<style>`, no `style` attribute, nothing from another host, no cookies | Stays: no `style` attribute in a page or in a script's markup. A script may set `element.style`, which the tested policy in the README allows |
| Light and dark | One look |
| Colors only through classes | Colors in stylesheets, but for the map and the pieces on both boards, whose scripts draw them |
| Every pairing of text and ground is 4.5 to 1 or better | Stays, and a spec computes the new pairings |
| Text in `rem` | Stays, but for the demo's picture |
| "Diplomacy" only in the description paragraph and the disclaimer | Also in the policies' sentences; never in a title, heading, button, `alt`, `aria-label` or `meta` field |
| A blank link renders nothing; every published file is listed | Stay |

The README's "Hosting" says that `/privacy` and `/terms`, which the canonical links name, need a host that serves a page without its `.html`, as the live one does.

## Design and Contracts

### Data Model

`_data/links.yml` gains `contact`, the policies' email address. The other entries stay. `contact` is always filled in, like `play` and `source`.

### Interface Contracts

- **Addresses:** `/`, `/privacy.html`, `/terms.html`, `/404.html`, and everything else under `/assets/`, besides `icon.svg`, `favicon.ico` and `apple-touch-icon.png` at the root. Pages link to each other as `/privacy.html` and `/terms.html`, which work on any host. The live site's `/film.js`, `/map.js`, `/film.css`, `/fonts/` and `/img/` are not kept: only its own pages used them.
- **Front matter of a titled page:** `title`, `description`, `address` (the canonical path) and, for a policy, `effective`. The 404 page also has `heading`, because its heading differs from its title. Any page may name its `styles` and `scripts`, so that only the home page loads the map and the demo.
- **Styles:** one sheet for every page (fonts, colors, logo, links, footer), and one each for the home page, the titled pages, the demo, and the page without JavaScript.
- **Logo:** not a link on the home page, with the alternative text "Trucebearer"; a link home on the others, with "Trucebearer home".

## Non-Functional Requirements

### Performance
- The page, its stylesheets, scripts, fonts and two logo drawings (not the icons), text packed with `gzip -9` and fonts as they are, come to at least 20,000 bytes less than the source's 140,792.
- At 360 wide, one scroll of the whole page with the processor slowed 6 times has no frame longer than 33 ms. The live page's longest is 18 ms. This is measured in headless Chrome on a Mac, not on a phone, and is reported so.

### Security
- AC-6.1 and AC-6.2.

### Reliability
- The specs use the standard library and RSpec only. Pictures, the policy check and the speed measurement are made by hand with a browser before the review, and their results go in the pull request. They need a browser and the source folder, so they are not part of CI.

## Error Scenarios

| Scenario | Expected Behavior |
|---|---|
| A master in `assets/` changes | The specs name the copy that is out of date |
| A new file would be published unnoticed | `publishing_spec.rb` fails |
| A host does not serve `404.html` by itself | The README says so: Cloudflare's Workers static assets need `not_found_handling` set to `"404-page"`. Which Cloudflare product serves the site is not known here |
| The fonts don't load | Georgia and the system's monospace font stand in |

## Open Questions

Each is with the maintainer. Work goes on with the value given.

1. **The license of the scripts and the demo's stylesheet.** Recommended: AGPL-3.0-or-later for the scripts that hold code and for the demo's stylesheet, most of which is word for word the app's; CC BY-SA 4.0 for the map and game data. The pull request stays a draft until this is answered, because `site/AGENTS.md` and `site/LICENSE` now put everything here under CC BY-SA.
2. **The guide link.** Recommended: fill in `https://guide.trucebearer.app`, which answers. Until answered: blank.
3. **Policy words.** Until approved words arrive, nothing changes.
   - The effective date of both policies, and the liability amount.
   - **a.** Privacy, "Your choices": "You can delete your account yourself, with “Delete your account” on your account page in the app. You can also email [address] to see, correct or delete your data, and we will reply within 30 days."
   - **b.** Privacy, "Your choices": "If a game you host is still going, it is handed to another player who has an account, or retired, which ends play and keeps its history. Finished games you hosted are kept, with no host."
   - **c.** Privacy, "How long we keep it": "Your account is kept until you delete it or ask us to. Game histories are kept."
   - **d.** Terms, "Suspending and ending": "You can stop at any time. Delete your account from your account page, or email us to do it for you."
   - **e.** Terms, "Changes": "stop using it and delete your account if you have one."

## Needed from the repository's root

`docs/architecture.md` says the home page shares "no code" with the app, and the demo's stylesheet is mostly the app's. Root `AGENTS.md` asks for an Issue before a spec contradicts that document, so a `repo` Issue is raised before the plan is carried out. It also covers `NOTICE` (which says one file in `site/` has another license), `AGENTS.md`, `docs/repository-layout.md` and `.github/workflows/site.yml` (which should also run when `assets/map/` changes). Its pull request merges with this one or before it.

## Out of Scope (Future Considerations)

- The demo against web 0.7.0 (drafted as an Issue in the pull request).
- Sending the content security policy.

## Changelog

| Version | Date | Change |
|---|---|---|
| 1.0.0 | 2027-01-01 | Approved by the coordinator for the maintainer, with the three open questions open |
| 1.0.1 | 2027-01-01 | Front matter: `heading`, `styles` and `scripts` named. No criterion changed |
| 1.0.2 | 2027-01-01 | One more agreed difference, which AC-1.3 already asks for: the keyboard skips the demo's drawn buttons |
| 1.0.3 | 2027-01-01 | AC-4.4: the 404 page as in the approved mock-up, with a button and no pale band |
| 1.0.4 | 2027-01-01 | One more agreed difference, found by the implementation review: a white focus ring on the footer's links |
