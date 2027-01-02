# The site's pages

How the pages at `trucebearer.app` are built, and why. `site/AGENTS.md` holds the working rules; this document holds the design they protect. The specs in `site/spec/` check most of what is stated here.

## Purpose

The home page is the project's front door. Most visitors already know the board game and have heard of Trucebearer from a friend, a store listing, the GitHub README or a search, but do not yet know what it does. So the page says what Trucebearer is in one sentence, shows a game being played, shows a player taking a turn, and sends people to the app.

The privacy policy and the terms of service are here because the app links to them, and because they cover the site, the app and the guide together.

The site does not explain the rules of the game, and it holds no feature list: the guide explains the app. It has no sitemap, feed, analytics, contact form or newsletter, and it takes no payments.

The home page fails, even when it works, if a visitor sees something unfinished, if it implies that Trucebearer is official or endorsed by the game's publisher, if it loads anything from another host or sets a cookie, if its words or links need JavaScript, or if the pieces appear in colors other than the app's.

## The home page

The map lies behind the whole page and stays still while the sections scroll over it. From top to bottom:

1. **The opening.** The logo, the headline "Gather round the table.", which is the page's only `h1`, one paragraph that says what Trucebearer is, and the cue "Scroll to move the pieces".
2. **"Give your orders in secret."** and 3. **"Find out together."** Two panels with the map showing around them. The empty stretches are there to let the map be seen.
4. **"Join a game and take a turn".** The demo, described below.
5. **"Your seat is waiting."** The "Play Now" button opens the app. Under it come the optional links that are filled in, as quiet outlined buttons. They are smaller than "Play Now" so that one action stays first.
6. **The footer.** Links to the source, the privacy policy and the terms; the license line; and the trademark disclaimer from the repository's README. Every page has the same footer.

## The map

The map plays one recorded game, and the scroll position picks the moment. `assets/js/map.js` draws any moment from the time alone and keeps nothing between two moments, so scrolling back works as well as scrolling on. No game time passes while the demo fills the window, because the map can't be seen then.

The colors are the site's own dark ones, with each power's centers tinted by that power's color. The map is decoration, so it is hidden from screen readers.

### What the game's fields mean

`assets/data/game.js` is a fixed recording of the seven-agent playtest of 2026-12-24, from Spring 1901 to Fall 1904. AI agents played it, not people, and the page never says otherwise. The app's database gave every order and result. The records it was made from are not in the repository, so it can't be made again.

| Field | Meaning |
|---|---|
| `len` | The length of the telling, in seconds |
| `beats` | The phases in order. `n` is the number, from 1, and 0 for the last, `t` the start and `d` the length in seconds, `c` the point the camera leans toward |
| `beats[].k` | The kind: `m` movement, `r` retreats, `a` adjustments, `z` the board being set up again |
| `beats[].own` | Who holds each supply center during the beat |
| `units` | Every unit that was ever on the board. `p` is its power, `y` is `A` for an army or `F` for a fleet, `born` the beat it appears in, counted from 0, `at` where it first stands |
| `units[].ev` | What the unit did, by beat, counted from 0 |
| `ev[].k` | `move`, `bounce` (a move that failed), `sup` (support), `conv` (convoy), `hold`, `ret` (retreat), `die` (disbanded) |
| `ev[].to`, `via` | Where a move went, and the fleets that carried it |
| `ev[].a`, `b`, `cut` | For a support: the area of the unit supported, where that unit was going (absent when it was supported to hold), and whether the support was cut |
| `ev[].out`, `by` | The unit was dislodged, and by which entry in `units`, counted from 0 |

Area names are the same as in the map's own data.

## The demo

The demo shows one player, France, joining a game and taking a turn: eleven scenes under five steps, a little over a minute long. It is drawn live from HTML, not filmed, so it is small to download and sharp at any size.

- **The app's screens are copies made by hand.** `assets/js/demo-screens.js` rebuilds them from the app's views, with the same elements, classes and words, and the rules under `.tb` in `assets/css/demo.css` are the app's own. Nothing keeps them in step with `web/`. When the app's screens change, compare the demo with them and bring it up to date by hand. The guide's clips (`guide/video/`) are filmed from the app, so they show what to compare with. What it shows is an ordinary turn, checked with the rules engine. The results and the board are drawn from one record of that turn, so they can't disagree.
- **A page longer than the phone scrolls as a whole,** its header too, as in the app. What lies below the screen's edge and is never scrolled to is left out, which keeps the page light and leaves less to copy by hand.
- **The picture is 1920 by 1080 units and is scaled as one.** That is why its sizes are in pixels while everything else is in `rem`. At 960 pixels wide or less, the frame is upright and shows the middle 600 units; cards shrink to fit, and the caption moves out of the picture to a line under it, where it is large enough to read.
- **It plays only when it is seen,** stops when it leaves the window, and goes on when it returns, unless the visitor paused it. At its end it starts again. Choosing a step plays from there.
- **The picture is one image to a screen reader,** with a sentence that says what happens. The buttons drawn in it are `inert`: they do nothing, so the keyboard must not stop on them. The real buttons, "Play" or "Pause" and the five steps, are under it. The step that is playing has `aria-current`.

## Without motion, and without JavaScript

- **With reduced motion,** the map keeps its first moment, the demo shows its first picture and waits for "Play", and the cue is hidden because it would be untrue. The cue keeps its space, so nothing else moves.
- **Without JavaScript,** every heading, paragraph and link is still there. A paragraph tells the demo in words, and its frame and buttons are not shown. The cue is hidden, and the sections over the map are shorter, because there is no map to see. `assets/css/noscript.css` does this. It loads last, inside `noscript`, so its rules win.

## The policies and the 404 page

`privacy.html`, `terms.html` and `404.html` share one layout, `titled`, which starts with the logo and the title on the dark ground. In a policy, plain reading text on a pale ground follows. They load no scripts.

- **The words of a policy are the maintainer's.** Nobody changes one without an approved sentence, and `spec/policies_spec.rb` holds a checksum of each policy's words. Notes to the author are written as template or front matter comments, so they are not served.
- **The effective date** is the day the policies are published. It is one value, `effective` in `_data/policies.yml`, and both pages show it. Setting it is the first step of publishing (`site/docs/publishing.md`). The contact address is `contact` in `_data/links.yml`.
- **The files are `privacy.html` and `terms.html` at the root.** Pages link to them by those names, which work on any host. Their canonical address has no `.html`, because the live host redirects `/privacy.html` to `/privacy`, and a canonical address should be the one that answers.
- **The 404 page** says "That page isn’t here." and has one button, "Go to the home page", in the style of "Play Now". It stays dark to the bottom of the window, because a pale ground would be nearly empty. A host serves it for any address, such as `/a/b/c`, so every address in it starts at the root. It has no address of its own, and so no canonical link.

## The head

| Field | Value |
|---|---|
| `<title>` | "Trucebearer" on the home page; the page's title, then "· Trucebearer", on the others |
| `description` and `og:description` | The page's own, or else "Enter your secret orders on your phone and have each turn adjudicated, around a physical board.", the app manifest's words |
| `og:title` | The same as the title |
| `og:image` | The full address of the copied `og-image-1200x630.png` |
| `twitter:card` | `summary_large_image` |
| `og:url` and the canonical link | The page's own address, from `address` in its front matter |
| `theme-color` | `#22262b`, the dark ground at the top of every page |
| Icons | `icon.svg`, `favicon.ico` and `apple-touch-icon.png` |

## Colors and type

The site has one look and doesn't follow the device's light or dark setting. The colors are custom properties in `assets/css/base.css`.

| Token | Value | Used for |
|---|---|---|
| `--ink` | `#22262b` | The dark ground, and text on the pale ground |
| `--sea` | `#2b3a44` | The ground behind the map |
| `--pale` | `#dde8ee` | The pale ground, and the description |
| `--ice` | `#a7c4d4` | The cue, links in the footer, the edge of a quiet button |
| `--steel` | `#3d6178` | Links on the pale ground |
| `--tap`, `--tap-dark` | `#a8480a`, `#8c3b07` | "Play Now", the focus ring, the demo's progress |
| `--quiet`, `--muted` | `#b9c6cf`, `#4a5560` | Small text on the dark and on the pale ground |

- **Contrast.** Every pairing of text and ground is 4.5 to 1 or better, which is WCAG AA. The lowest is a link in a policy, at 5.3 to 1. `spec/stylesheet_spec.rb` lists the pairings, computes each one, and checks that the pages use them. The focus ring is white where the ground is dark.
- **The powers' colors** are the app's (`web/docs/design-system.md`). `assets/data/pieces.js` holds them once, for the map and for the demo's board. The demo's stylesheet has them too, because it is a copy of the app's; a spec compares the two.
- **Headings** are in Fraunces SemiBold, with Georgia behind it. **Everything else** is in the system's sans-serif font. IBM Plex Mono is used only inside the demo, as the app uses it. Both font files are served from the site, because loading them from elsewhere would report every visit to another host.
- **Text sizes are in `rem`,** and no root size is set, so text follows the reader's own setting. The demo's picture is the one exception.

## The links

Every address that leaves the site is in `_data/links.yml`. `play`, `source` and `contact` are always present. The others are optional: `guide`, `stores.app_store`, `stores.google_play`, and `supporters`, a list of entries each with a `name` (the button's words) and a `url`. They appear in that order.

- **Blank means absent.** An optional link shows only when both its address and its words are present after spaces are stripped. Otherwise there is no button and no placeholder. The page can then go live before a store listing or a supporter service exists, and a visitor never meets a link that goes nowhere.
- **The test is the same for every entry.** `_includes/optional-link.html` strips both and shows the button only when neither is empty. Jekyll's templates treat an empty string as true, so a plain `if` would show a button for `""`.
- **The store links are plain buttons,** with the words "Download on the App Store" and "Get it on Google Play". The stores' badge artwork is not used: each badge has its own usage terms and would need its own entry in the repository's `NOTICE`.

## How the files are divided

Each file holds what changes for one reason.

| Files | What changes them |
|---|---|
| `assets/data/map.js` | The map's master changes |
| `assets/data/pieces.js` | A piece's master or a power's color changes |
| `assets/data/game.js` | Nothing: a fixed recording |
| `assets/js/map.js` | How the game is drawn |
| `assets/js/demo-phone.js`, `demo-screens.js`, `demo-scenes.js` | The demo's frame and motion; the app's screens; the story |
| `assets/js/home.js` | How the page plays both |
| `assets/css/base.css` | The colors, the logo, the main button or the footer, on every page |
| `assets/css/home.css`, `titled.css`, `missing.css`, `noscript.css`, `demo.css` | The home page; the policies and the 404 page; the 404 page alone; the home page without JavaScript; the demo's picture |

- **Data is kept apart from code.** A data file is comments and one JSON value given to one name on `window`. Its long lines would hide a change to code beside them. The map and the demo's board share the same shapes, so the browser loads them once.
- **A page names what it needs.** `styles` and `scripts` in the front matter are loaded in the order given. Only the home page has scripts. They are deferred, so the words show first.
- **The home page is light enough for a phone.** `spec/home_spec.rb` holds the limit on what it downloads.

## What a page may contain

- **No inline code.** No `<style>` element, `style` attribute, inline script or event handler stands in a page, and no script writes a `style` attribute into its markup. A script may set `element.style`, which a content security policy allows. A host can then send a policy without `unsafe-inline` (`site/README.md`, "Hosting").
- **Nothing from another host,** and no cookies or stored state. A visit is seen by no one but the host.
- **Published files are listed.** Jekyll publishes every file it is not told to leave out. `_config.yml` excludes the documents, the license, `docs/` and `spec/`, and `spec/publishing_spec.rb` names exactly the files the build publishes, so a new file can't reach the host unnoticed.
- **The site is served from the root of `trucebearer.app`.** `url` is `https://trucebearer.app`, `baseurl` is empty, and pages link to their files from the root.
- **The site holds copies of the brand, the map and the pieces,** because the built folder must stand alone on any host. The specs compare each with its master in `assets/` (`site/README.md`, "Refreshing a copy").
