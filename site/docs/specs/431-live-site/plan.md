# Implementation Plan: The live home page and policies, built by Jekyll

**Goal:** `site/` builds the live home page, both policies and a matching 404 page, with each part written once and no inline code.
**Spec:** `site/docs/specs/431-live-site/spec.md`
**Created:** 2027-01-01

## Global Constraints

- The suite, run from `site/`: `mise x -- bundle exec rspec`. Before this work: 57 examples, 0 failures. It passes at the end of every task.
- The source, `/Users/james/Downloads/Trucebearer-Teaser-Site/`, is read and copied, never changed.
- Change files in `site/` only. Specs use the standard library and RSpec only. No new gem; `Gemfile.lock` stays as it is.
- Policy words move exactly as they are. Only T10 may change one, and only to a sentence the coordinator sent.
- "Trucebearer" is one word. No file, class, id or data key echoes "Diplomacy" or "Dip".
- FR-2's four edits are the only changes to moved scripts. Anything else found wrong is noted for the pull request, not fixed.
- Text outside the demo's picture is in `rem`; no root size is set.
- Nothing is published, and Cloudflare is not touched.
- Comparison tools stay in the scratch folder. The pull request describes the method.
- One commit for each task or step. Test first: see the new spec fail for the right reason, then pass.

## The files when it is done

| Path | Holds |
|---|---|
| `_layouts/default.html` | Head, page styles and scripts from front matter, content, footer |
| `_layouts/titled.html` | The dark title band and `main`, inside `default` |
| `_includes/logo.html`, `footer.html`, `optional-link.html` | One of each |
| `_data/links.yml` | Every outbound address, now with `contact` |
| `index.html`, `privacy.html`, `terms.html`, `404.html` | Content only |
| `assets/css/base.css` | Fonts, colors, page, logo, links, footer |
| `assets/css/home.css`, `titled.css`, `demo.css`, `noscript.css` | The home page; the titled pages; the demo's picture; the home page without JavaScript |
| `assets/data/map.js`, `game.js`, `pieces.js` | Shapes and positions; the recorded game; piece drawings and power colors |
| `assets/js/map.js` | Draws the game on the map |
| `assets/js/demo-phone.js`, `demo-screens.js`, `demo-scenes.js` | The phone and its effects; the app's screens; the eleven scenes |
| `assets/js/home.js` | Scrolling, playing, steps and resizing |
| `assets/js/TABLER-LICENSE.txt`, `assets/fonts/OFL-IBM-Plex-Mono.txt` | License texts |

Data and code are in separate folders so that the license answer applies to a folder, not to parts of a file.

## Review Focus

1. **The demo's pressed look.** A control looks pressed for a third of a second at each tap, which no picture every 1.5 seconds catches. Pinned in T8: "each tap shows its pressed look".
2. **The demo inherits from the page.** Its stage takes 18px from `body`, which becomes `rem`, and its app screens' headings set no font, so a bare `h1` or `h2` rule in the shared stylesheet would change them. Pinned in T5: "the stage sets its own text size in pixels", and in T2: "the shared stylesheet styles no bare heading or text element".
3. **The demo finds an element by its style text.** On a phone the results card stacks through `[style*="display:flex"]`, which finds nothing once the style is a class. Pinned in T8: "every demo picture at 360 passes the picture rule".
4. **Optional links and tab order.** A blank one leaves no element, and filled ones follow "Play Now". Pinned in T7: "blank, spaces and half-written entries build the same page as the shipped data".
5. **A policy word lost in the move.** Pinned in T3: "each policy's text and links equal the source's".

## Wave 0: Contracts

### Task T0: The contracts between the scripts and their data

**Implements:** FR-2, FR-3
**Files:**
- Create: `site/spec/data_spec.rb`, `site/spec/support/scripts.rb`
- Modify: `site/spec/support/built_site.rb` (load the new helper)

**Interfaces:**
- Consumes: nothing.
- Produces: the globals and the front matter below, and `Scripts.data(site, name) -> Hash`, which reads a data file's JSON.

**Test cases:**
- `each data file is comments and one JSON value` — Given the build, when `map.js`, `game.js` and `pieces.js` are read by name, then each is `//` lines and one assignment, and `JSON.parse` accepts the value. A missing file fails.

**Depends on:** nothing
**Wave:** 0

```js
// assets/data/: plain JSON after the equals sign, so that the specs can read it
window.TBMapData = { "positions": { "adr": [510.6, 689.1] }, "neutral": "M…", "areas": [["adr", "s", "M…"]] };  // s sea, l land, i impassable
window.TBGame = { "len": 60.0, "beats": [], "units": [] };                                                     // the source's W.plan, unchanged
window.TBPieces = { "colors": { "austria": "#586f2a" }, "army": { "body": "M…", "marks": "<path …/>" }, "fleet": { "body": "M…", "marks": "<path …/>" } };
// assets/js/: the source's own names stay
window.TBMap = () => W;            // W.game(kit, cam) -> t => void
window.TBFilm = { scenes, make };  // scenes: [[id, seconds]]; make[id](kit, W)
TBFilm.phone = W => {};            // adds plan (the phone's place), phone, tap, card, lift, captions, chapter, ground, ramp
TBFilm.screens = W => {};          // adds ui
TBFilm.kit = W => {};              // calls phone, then screens
// make.board adds W.MAP (the board's markup, from TBMapData) and W.UNITS (its positions) for itself
```

```yaml
# front matter of a page
layout: titled                     # or default
title: Privacy policy
description: What Trucebearer collects, why, who can see it and how to have it deleted.
address: /privacy                  # the canonical path; absent on the 404 page
effective: not set yet             # policies only
heading: That page isn’t here.     # only when the h1 differs from the title
styles: [titled]                   # names in assets/css/
scripts: [data/map, js/map]        # paths in assets/, loaded in order with defer
noscript: noscript                 # a name in assets/css/, linked inside <noscript> after every other stylesheet
```

```ruby
# spec/support/scripts.rb
module Scripts
  def self.data(site, name)
    json = site.read("assets/data/#{name}.js").sub(%r{\A(//.*\n)+}, "")
    JSON.parse(json[/\Awindow\.\w+ = (.*);\s*\z/m, 1])
  end
end
```

T0 ends with this spec failing because the files are missing. T0 and T1 share one commit, so a failing spec is never committed.

## Wave 1: Shared data

### Task T1: The map, the game and the pieces

**Files:**
- Create: `site/assets/data/map.js`, `site/assets/data/game.js`, `site/assets/data/pieces.js`
- Modify: `site/spec/data_spec.rb`, `site/spec/publishing_spec.rb`, `site/README.md` ("Refreshing a copy": the short Ruby command that writes `map.js` from the masters; it is the command used here)

**Interfaces:**
- Consumes: `Scripts.data` and the shapes in T0.
- Produces: the three globals in T0, filled.

**Test cases:**
- `the 76 areas are the master's` — Given `assets/map/classic-realistic.svg`, when its areas without `data-province` are read in order, then id, kind and `d` equal `areas`.
- `the neutral shape is the master's` — Given the same file, when `.map-neutral` is read, then its `d` equals `neutral`.
- `the 81 positions are the master's` — Given the anchors file, when every `unit` is read, then it equals `positions`, with none extra.
- `the pieces are the masters'` — Given `assets/icons/army.svg` and `fleet.svg`, when their paths are read in order, then they equal `body` followed by the paths in `marks`.
- `the game holds orders and no names` — Given the game, when its keys and text values are collected at every depth, then each key is one the spec lists (the source's field names), an area or a beat number, and each text value is a power, an area or coast, a unit type (`A`, `F`), a beat kind (`m`, `r`, `a`, `z`) or an order kind. A scratch script also shows the game equal to the source's.

**Implements:** FR-2, FR-8 | **Satisfies:** AC-5.2, part of AC-5.3
**Depends on:** T0
**Wave:** 1

## Wave 2: The home page's words and looks

### Task T2: The base layout and the home page without its scripts

**Files:**
- Create: `site/_includes/footer.html`, `site/assets/css/base.css`, `home.css`, `noscript.css`, `site/assets/fonts/IBMPlexMono-Medium-Latin1.woff2`, `site/assets/fonts/OFL-IBM-Plex-Mono.txt`, `site/spec/home_spec.rb`, `site/spec/strict_spec.rb`
- Modify: `site/_layouts/default.html`, `site/_includes/logo.html`, `site/index.html`, `site/404.html` (only what the new layout needs), `site/_data/links.yml`, the four `site/spec/fixtures/*/links.yml` (add `contact`), `site/spec/head_and_footer_spec.rb`, `links_spec.rb`, `words_spec.rb`, `stylesheet_spec.rb`, `publishing_spec.rb`, `support/page.rb`
- Delete: `site/_includes/table.html`, `site/assets/site.css`, `site/assets/brand/wordmark.svg`, `site/spec/artwork_spec.rb` (its check of copied brand files moves to `head_and_footer_spec.rb`)

**Interfaces:**
- Consumes: front matter from T0.
- Produces: `{% include logo.html home=true %}` (no link, `alt="Trucebearer"`) and `{% include logo.html %}` (link to `/`, `alt="Trucebearer home"`); `{% include footer.html %}`; color tokens `--ink --sea --ice --pale --steel --tap --tap-dark --quiet --muted`; the ids `map film screen stage say bar play` and every class the source's page has.

**Test cases:**
- `the home page has the live headings in order` — Given the build, when its headings are read, then they are the source's five.
- `the head has its fields` — Given each page, when its head is read, then AC-4.1 and AC-4.2 hold, and there is one theme color.
- `the footer links the source and both policies` — Given the home page, when its footer's links are read, then they are the source, `/privacy.html` and `/terms.html`, and none has `aria-current`.
- `the demo's paragraph stands in without JavaScript` — Given the home page, when its `noscript` parts are read, then the body has the spec's exact paragraph and the head links `noscript.css`, after every other stylesheet, so that its rules win; it hides `#screen`, `#say`, `#bar` and `.cue` (the cue keeps its space) and sets 70vh and 100vh.
- `the cue hides with reduced motion` — Given `home.css`, when its reduced-motion rule is read, then `.cue` has `visibility: hidden`.
- `no page has inline code` — Given every page, when it is read, then it has no `style` attribute, no `<style>`, no script without `src`, and no attribute that starts with `on`.
- `nothing comes from another host` — Given every page and stylesheet, when addresses that load something are read, then each starts with one `/`.
- `text is sized in rem` — Given every stylesheet but `demo.css`, when font sizes are read, then none is in pixels and no root size is set.
- `the shared stylesheet styles no bare heading or text element` — Given `base.css`, when its selectors are read, then none is a bare `h1`, `h2`, `h3`, `p`, `ul`, `li` or `section`.
- `addresses are written once` — Given the layouts, includes and pages, when searched, then none has a written-out `href="http` or `mailto:`; and with the filled fixture, no page links the real play, source or contact address.
- `every text color is readable on its ground` — Given the tokens, when each pairing the pages use is computed, then it is 4.5 to 1 or better.
- `the game is named only where it may be` — Given every page, when titles, headings, buttons, `alt`, `aria-label` and `meta` are read, then none names it; and on the home and 404 pages only the lead and the disclaimer do.
- `both fonts are published with their own license` — Given the build, when the fonts are read, then each has its license text beside it, and Plex Mono and its license text have the SHA-256 written in the spec. It is never compared with the app's file, because `site/` reads nothing from `web/`.

**Implements:** FR-1, FR-3, FR-4, FR-8, FR-9 | **Satisfies:** AC-2.1, AC-4.1, AC-4.2 (home), AC-5.1, AC-5.5 (pages), AC-6.2
**Depends on:** T0
**Wave:** 2

**Note:** The home page's headlines are measured here at a 32px default and 360 wide, without waiting for T8: "Your seat is waiting." may be too wide, and `overflow-x: clip` would hide it. If so, its size gets an upper limit from the window's width that changes nothing at the default size.

**Note:** Between T2 and T6 the map and the demo are empty boxes. Nothing is published from a branch.

## Wave 3: The policies and the 404 page

### Task T3: The policies and the 404 page

**Files:**
- Create: `site/_layouts/titled.html`, `site/assets/css/titled.css`, `site/privacy.html`, `site/terms.html`, `site/spec/policies_spec.rb`
- Modify: `site/404.html`, `site/spec/not_found_spec.rb`, `site/spec/publishing_spec.rb`, `site/spec/stylesheet_spec.rb`

**Interfaces:**
- Consumes: `logo.html`, `footer.html` and the tokens from T2; front matter from T0.
- Produces: layout `titled`.

**Test cases:**
- `each policy's text and links equal the source's` — Given both bodies with markup and comments removed, when compared as AC-3.1 says, then they are equal. By a scratch script, because CI has no source folder.
- `each policy is one file at the root` — Given the build, when its paths are listed, then `privacy.html` and `terms.html` are there and no folder of either name is.
- `each policy names the address that answers` — Given each policy, when its canonical link and `og:url` are read, then they are as in AC-4.3.
- `each policy marks itself in the footer` — Given each policy, when its footer is read, then only its own link has `aria-current="page"`.
- `the contact address comes from the data` — Given the filled fixture, when the policies are built, then every `mailto:` link and its words use the fixture's `contact`.
- `the titled pages' text is readable and in rem` — Given `titled.css`, when T2's two stylesheet checks run on it, then no size is in pixels, and Steel on Pale and the highlight's Tap on white are 4.5 to 1 or better.
- `notes to the author are not served` — Given each policy, when it is read, then it has no HTML comment.
- `the 404 page sends people home` — Given the 404 page, when it is read, then AC-4.4 holds, it has no canonical link or `og:url`, and every address in it starts with `/` or `https://`.

**Implements:** FR-1, FR-4, FR-5 | **Satisfies:** AC-2.2, AC-3.1, AC-3.2, AC-3.4, AC-4.2 to AC-4.5
**Depends on:** T2
**Wave:** 3

## Wave 4: The map

### Task T4: The map's drawing code

**Files:**
- Create: `site/assets/js/map.js`, `site/spec/scripts_spec.rb`
- Modify: `site/assets/css/home.css` (the map's one inline style), `site/spec/publishing_spec.rb`

**Interfaces:**
- Consumes: `TBMapData`, `TBGame`, `TBPieces`.
- Produces: `window.TBMap`.

**Test cases:**
- `no script writes a style attribute` — Given every script, when it is read, then it has no `style=` and no `setAttribute('style'`.
- `no code file holds data` — Given `assets/js/`, when its lines are measured, then none is over 2,000 characters.
- `shapes, drawings and colors are in one script each` — Given every script, when searched for a long path, a piece's `body` and a power's color, then each is found only in its data file.

**Implements:** FR-2, FR-3 | **Satisfies:** AC-5.3, AC-5.5
**Depends on:** T1, T2
**Wave:** 4

## Wave 5: The demo

### Task T5: The demo's phone, screens and scenes

**Files:**
- Create: `site/assets/js/demo-phone.js`, `demo-screens.js`, `demo-scenes.js`, `TABLER-LICENSE.txt`, `site/assets/css/demo.css`
- Modify: `site/spec/scripts_spec.rb`, `site/spec/publishing_spec.rb`

**Interfaces:**
- Consumes: `TBMapData`, `TBPieces`.
- Produces: `window.TBFilm` as in T0; the class `kit-pair` on the results card's two columns, for T6.

**Test cases:**
- `the demo has the live scenes` — Given `demo-phone.js`, when its scene list is read, then it is the source's eleven ids and lengths, and `demo-scenes.js` makes each.
- `the stage sets its own text size in pixels` — Given `demo.css`, when the `#stage` rule is read, then its font size is 18px.
- `the demo's power colors are the pieces'` — Given `demo.css`, when `--color-power-*` are read, then they equal `TBPieces.colors`.
- `the glyphs' license is published` — Given the build, when `TABLER-LICENSE.txt` is read, then it is the MIT text with Tabler's copyright line, and has the SHA-256 written in the spec.
- `the board is the source's markup` — Given the source's `W.MAP`, when the board's string is built from `TBMapData` in Node, then the two are equal. By a scratch script.

**Implements:** FR-2, FR-3, FR-8 | **Satisfies:** AC-5.3, AC-5.5
**Depends on:** T1, T2
**Wave:** 5

**Note:** Rules in the source's `film.css` that no element uses in any scene, in either layout, are left out. A scratch script lists them by asking the live page, and the list goes in the pull request. A rule for a state (`data-press`, `data-mark`) is never left out, because a script that samples the scenes can miss it. Nor is any other rule that is in doubt.

## Wave 6: Everything running

### Task T6: The home page's behavior

**Files:**
- Create: `site/assets/js/home.js`
- Modify: `site/index.html` (its `styles` and `scripts`), `site/spec/home_spec.rb`, `site/spec/publishing_spec.rb`

**Interfaces:**
- Consumes: `TBMap`, `TBFilm`, `kit-pair`, and the ids from T2.
- Produces: the working page.

**Test cases:**
- `the scripts load in order from this site` — Given the home page, when its scripts are read, then they are data, map, demo phone, screens, scenes, home, each with `defer`, and no other page has one.
- `the home page is at least 20,000 bytes lighter` — Given the files the spec's measure names, when packed with Zlib at level 9 (fonts as they are), then they total at most 120,792 bytes.
- `only the allowed edits changed the scripts` — Given the moved scripts and the source's, when compared as AC-5.6 says, then each differing line is listed under one of FR-2's four edits. By a scratch script; the list goes in the pull request.

**Implements:** FR-2, FR-3 | **Satisfies:** AC-1.4 to AC-1.6, AC-5.6, the download limit
**Depends on:** T4, T5
**Wave:** 6

## Wave 7: Links that are not filled in yet

### Task T7: Optional links

**Files:**
- Modify: `site/index.html`, `site/_includes/optional-link.html`, `site/assets/css/home.css`, `site/spec/links_spec.rb`

**Interfaces:**
- Consumes: the closing section from T2.
- Produces: `p.also`, which holds the filled links and is absent when there are none.

**Test cases:**
- `filled links follow Play Now in order` — Given the filled fixture, when the closing section's links are read, then they are Play Now, guide, App Store, Google Play, then each supporter, with their addresses.
- `blank, spaces and half-written entries build the same page as the shipped data` — Given the blankish fixture, when the home page is built, then it equals the shipped one, and has no `also`.
- `only the whole ones show` — Given the partial fixture, when it is built, then "Download on the App Store" and "Give once" show, and nothing shows for the blank guide, the blank store and the two half-written supporters.
- `words and addresses are escaped` — Given the awkward fixture, when it is built, then quotes, ampersands and angle brackets are escaped.
- `a filled button is big enough and readable` — Given `home.css`, when the rule is read, then its minimum height is 2.75rem, its words 1.125rem semibold in white, its edge 2px Ice, its focus ring white.
- `the old headings stay gone` — Given the filled fixture, when it is built, then it has no "Get the app", "Support the project" or "free and open source".

**Implements:** FR-7, FR-9 | **Satisfies:** AC-5.4
**Depends on:** T6
**Wave:** 7

## Wave 8: Proof

### Task T8: Compare it with the live site, as a visitor sees it

**Files:** none in the repository, except fixes to files from earlier tasks. Results go in the scratch folder and the pull request.

**Interfaces:**
- Consumes: the built site, the reference, the source, and the scratch tools.
- Produces: results for the pull request; side-by-side pictures for the coordinator, sent before the implementation review.

**Test cases:**
- `the comparison fails on planted faults` — Given a block moved one pixel, a large color changed by 3, and a small color changed by 3 in the footer and in one outcome tag, when compared, then the first three fail; the fourth is recorded either way.
- `the home page passes at 15 stops and three widths` — Given AC-1.1's setup, when compared, then every pair passes and the scroll heights are equal.
- `every demo picture at 360 passes the picture rule` — Given the demo from start to end, when compared at 360, and at 768 and 1440, then every pair passes.
- `each tap shows its pressed look` — Given each of the demo's taps, when photographed 0.1 seconds after it at 360 and 1440, then every pair passes, and the control has `data-press` on both sites.
- `without JavaScript the sections are short` — Given JavaScript off at three widths, when the sections over the map are measured, then they are 70% and 100% of the window's height or as tall as their words, and nothing AC-2.1 rules out is visible.
- `reduced motion passes` — Given AC-1.2's setup, when compared, then every pair passes, the cue is not visible and the demo is not playing.
- `the policies are identical` — Given whole-page pictures at three widths, with and without JavaScript, when compared, then sizes and pixels are equal.
- `the strict policy reports nothing through all eleven scenes` — Given the policy in AC-6.1, when every page is opened and the demo played through in both layouts, then there is no violation and no script error, each scene was seen, and the demo's pictures pass.
- `the keyboard works` — Given Tab, Enter and Space, when used from the top, with links blank and with them filled in, then the order, focus ring and effects are as in AC-1.3 and AC-5.4.
- `the demo behaves` — Given AC-1.4, AC-1.5 and AC-1.6, when each is done on the built site and the live one, then both do the same.
- `large text fits` — Given a default size of 32px at 360 wide, when each page is measured and looked at, then AC-1.7 holds.
- `scrolling stays smooth` — Given 360 wide and the processor slowed 6 times, when the page is scrolled once, then no frame is over 33 ms.
- `no other host and no cookie` — Given each page's load, when its requests are listed, then all go to the site, and no cookie is set.
- `a person's look` — Given every page in the spec's "By eye" list at 360 and 1440, and the home page and a policy in Safari on an iPhone simulator started for this and shut down after, when looked at, then nothing is broken, cut off or out of place.

**Implements:** FR-6 | **Satisfies:** AC-1.1 to AC-1.7, AC-2.1, AC-2.2, AC-3.3, AC-5.4, AC-6.1, AC-6.2, the scroll limit
**Depends on:** T3, T7
**Wave:** 8

## Wave 9: The documents

### Task T9: Say what is true now

**Files:**
- Modify: `site/docs/page.md`, `site/AGENTS.md`, `site/README.md`

**Interfaces:**
- Consumes: the finished site and T8's findings.
- Produces: the lasting rules, so that the spec folder can be deleted.

**Test cases:**
- `each rule in FR-10 is stated once` — Given the three documents, when read against FR-10's table, then each row's new rule is there and no old one is left.
- `each source and license in FR-8 is named` — Given the README, when read against FR-8's table, then each piece has its source, its license, and how to refresh it or that it is fixed.
- `hosting says what this site needs` — Given "Hosting", when read, then it has the tested policy, the 404 setting, and the addresses without `.html`.
- `no document cites the spec` — Given `site/` outside the spec folder, when searched for `431-live-site`, `FR-` and `AC-`, then nothing is found.

**Implements:** FR-8, FR-10 | **Satisfies:** the spec's Goals on sources and hosting
**Depends on:** T8
**Wave:** 9

Then: one Opus review of the finished branch, fixes, the spec folder's deletion, and a draft pull request that closes #431.

## Wave 10: The maintainer's answers

### Task T10: Policy words, the guide link and the license headers

Waits for the answers. Each is a commit of its own, so a late one touches nothing else. Until then the pull request stays a draft with everything else finished.

**Files:**
- Modify: `site/privacy.html`, `site/terms.html` (approved sentences, date and amount only); `site/_data/links.yml` (the guide); the first line of each file in `site/assets/js/` and of `site/assets/css/demo.css`, and "License" in `site/AGENTS.md` and `site/README.md`; `site/spec/links_spec.rb`, `site/spec/publishing_spec.rb`
- Create, if the guide is filled in: `site/spec/fixtures/blank/links.yml`
- Create, if the answer is AGPL: `site/assets/js/LICENSE.txt`

**Interfaces:**
- Consumes: the coordinator's answers.
- Produces: nothing later tasks use.

**Test cases:**
- `only approved words changed` — Given T3's comparison with the source, when run again, then the only differences are the approved sentences, letter for letter.
- `the guide button shows` — Given an approved guide address, when the site is built, then "Read the guide" follows "Play Now" with that address.
- `blank still means absent` — Given a filled guide in the shipped data, when T7's blank check runs, then it compares the blankish fixture with a new all-blank fixture instead of the shipped data.
- `each script names its license` — Given the license answer, when every file in `assets/js/` and `demo.css` is read, then its first line names that license.

**Implements:** FR-5, FR-7, FR-8 | **Satisfies:** AC-5.4
**Depends on:** T9 and the answers
**Wave:** 10

## What the pull request carries

The agreed differences; each removed spec and why it no longer applies; the list of script edits; the unused style rules left out; the reference's diff; the method and the results of T8, well enough to repeat; the draft Issue on the demo and web 0.7.0; the open answers; #434.
