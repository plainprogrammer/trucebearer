# The home page for trucebearer.app

The design for Issue #228. Written 2 December 2026.

Lines marked **(builder's call)** were settled by the writer, not by the maintainer. A builder may change one with a reason in the pull request.

## Intent

Trucebearer has an app at `play.trucebearer.app` and a guide that will be published at `guide.trucebearer.app`. Nothing answers at `trucebearer.app` itself. This page is the project's front door: it invites a group to gather around a table and play, and sends them to the app or to the guide.

It is a new side of the repository, `site/`, built with Jekyll. The maintainer chose Jekyll over a single hand-written page because this is the part of the project most likely to grow soon (more pages, supporter information), and they know Jekyll well.

## Who arrives

Mostly people who already know the board game and heard of Trucebearer from a friend at the table, a store listing, the GitHub README or a search. They do not know what Trucebearer does. Some are the host, deciding whether to try it on game night.

So the page says what Trucebearer is in one plain sentence, and spends everything else on the invitation.

## Goals

- A visitor understands in one sentence what Trucebearer does, and reaches the app or the guide in one tap.
- The page reads as an invitation to sit down together, not as a product page.
- The logo and the board-piece drawings are the page's main artwork.
- The page follows the phone's light or dark setting.
- Space is held for app store links and supporter links, and filling one in later is a one-line change.
- Any static host can serve the built folder.

## Non-goals

- Explaining the game or the app: no rules, no feature list, no screenshots, no clips. The guide does that.
- Choosing or configuring the host, DNS or deployment. The maintainer is settling hosting separately.
- Publishing the guide.
- Official App Store and Google Play badge artwork (see "The store links").
- Any payment handling. Supporter links point at other services.
- A sitemap, a feed, analytics, a contact form or a newsletter.

## Anti-goals

The page fails, even if it works, when any of these is true:

- A visitor sees something unfinished: "coming soon", an empty box, or a link that goes nowhere.
- It claims or implies that it is official, licensed or endorsed by the game's publisher.
- It loads anything from another host, sets a cookie, or needs JavaScript.
- The pieces appear in colors other than the app's power colors.

## Constraints

- **One side only.** `site/` never changes `web/`, `guide/`, `adjudicator/`, `mobile/` or `assets/`. It copies what it needs from `assets/`. Root files change in the pull request for #227, not here.
- **Ruby** is the version in the root `.ruby-version`. No `.ruby-version` inside `site/`.
- **Test first**, with RSpec.
- **Fewest moving parts.** Jekyll with no theme and no plugins beyond what the `jekyll` gem itself brings. Each further dependency needs a reason in the pull request.
- **The name.** "Trucebearer" is one word. Nothing (a file, a class, a CSS name, a data key) contains or echoes "Diplomacy" or "Dip".
- **The game's name in words.** "Diplomacy" appears only in plain body text, to say what Trucebearer is for, and in the trademark disclaimer. It is never in the page title, a heading, a button, an `alt` or `aria-label`, the meta description or the link-preview fields. The words "official", "licensed" and "authorized" are never used about Trucebearer. This is the rule `guide/AGENTS.md` already follows.
- **No copied rules text**, and no artwork, board image or font from any edition of the game.
- **License.** Everything in `site/` is CC BY-SA 4.0 (`site/LICENSE`), except `site/spec/` and `site/bin/`, which are AGPL-3.0-or-later, each with its own `LICENSE`. The Fraunces font file keeps the SIL Open Font License 1.1, with its license text beside it. **(builder's call:** `Gemfile`, `Gemfile.lock` and `_config.yml` fall under the folder's CC BY-SA license, because they are configuration and a rule by folder is easier to follow than a rule by file.**)**

## Approaches

Three ways of building it were laid out, and the maintainer chose the third.

| Approach | Trade-off | Outcome |
|---|---|---|
| One hand-written `index.html`, as `guide/index.html` is | No build step and any host works, but every later page is written whole | Not chosen |
| A template and a small standard-library Ruby script that pulls the artwork from `assets/` | The artwork cannot drift, but it is a home-made build step with no room for more pages | Not chosen |
| **A static site generator: Jekyll** | A dependency and a build step for what starts as one page | **Chosen.** This is the area most likely to grow soonest, and the maintainer knows Jekyll |

Serving the page from the Rails app was dropped early: every self-hosted instance would then carry the project's own front door, and the maintainer asked for a separate part.

For the look, three directions were shown as mockups at phone width: pieces gathered around a table, a dark banner with the pieces in a row, and a poster with two oversized pieces. The maintainer chose the round table. Shown light and dark versions of it, they chose both, following the phone's setting.

## The page

### Order, top to bottom

1. **The logo.** The tiled mark (`mark-tile.svg`) with the wordmark under it, centered, as the mockups show. The mark is the same file in both themes. The wordmark is the outlined drawing, `wordmark.svg` in light and `wordmark-on-dark.svg` in dark, so the logo needs no font. The stacked lockup masters are not used, because the light one carries no tile and the approved page shows the tile in both themes. **(builder's call)** Keep the clear space `assets/brand/README.md` asks for.
2. **The table.** The artwork described below.
3. **The headline.** "Gather round the table." in Fraunces. This wording is a placeholder the maintainer may replace; it is the page's only `h1`.
4. **The description.** One sentence: "A companion for the board game Diplomacy, played face to face. Everyone enters secret orders on their own phone, and Trucebearer works out the turn." (Two short sentences, one paragraph.)
5. **The two buttons.** "Play" is the primary button and links to the app. "Read the guide" is the secondary button and links to the guide.
6. **The store links**, when any is filled in. A small heading, "Get the app".
7. **The supporter links**, when any is filled in. A small heading, "Support the project", and the sentence "Trucebearer is free and open source."
8. **The footer.** A link to the source on GitHub, the page's license (CC BY-SA 4.0), and the disclaimer, in the README's own words: Trucebearer is an independent, unofficial companion; Diplomacy® is a registered trademark of Hasbro, Inc.; Trucebearer is not affiliated with, sponsored or endorsed by Hasbro, Avalon Hill or Renegade Game Studios. The README's sentence asking people to support the game by buying a copy belongs here too.

Sections 6 and 7 are separated from what is above them by a thin rule. When neither is filled in, the footer follows the buttons directly.

### The table

One inline SVG, centered, about as wide as a phone screen and no wider than about 360 pixels on a large screen.

- **The center.** The supply-center roundel, large, in Iron: a white disk, an Iron ring and an Iron dot.
- **The ring.** Seven pieces evenly spaced on a circle around it, the first at the top, alternating army and fleet: four armies and three fleets. Each is about 40% of the roundel's width.
- **The colors.** One piece per power, each in that power's color from the app (`web/docs/design-system.md`, the power color table):

  | Position, clockwise from the top | Piece | Power | Color |
  |---|---|---|---|
  | 1 | Army | England | `#822635` |
  | 2 | Fleet | France | `#744983` |
  | 3 | Army | Germany | `#196666` |
  | 4 | Fleet | Italy | `#866713` |
  | 5 | Army | Austria | `#586f2a` |
  | 6 | Fleet | Russia | `#994324` |
  | 7 | Army | Turkey | `#324e8f` |

  The marks on each piece (chevrons, portholes) stay white. The pieces carry no power-initial tag: this is artwork, not a board position, so which power has an army or a fleet here means nothing.
- **The seat line.** A thin dotted circle passes through the seven pieces.
- **Drawings.** The large drawings are used: `army.svg`, `fleet.svg` and `supply-center.svg`, never the `-small` ones.
- **For screen readers** the whole drawing is one image with a short label, such as "Seven pieces, one for each power, gathered around a supply center".

The approved mockups are the reference for proportion and spacing. They are in `mockup.html` beside this spec (open it in a browser): A1 is the light page and A2 the dark one. A3 was turned down. The mockup borrows Google Fonts and a monospace face that the real page does not use. Its numbers, on a 280-unit-wide drawing, are:

| | Light | Dark |
|---|---|---|
| Canvas | 280 by 270 | 280 by 280 |
| Roundel | 110 wide, centered | 100 wide, centered |
| Pieces | 44 wide, on a circle of radius 100 | 42 wide, on a circle of radius 96 |
| Seat line | radius 100, `#c9d6de`, 1.5 wide, dashes 2 and 6 | radius 96, Steel `#4F7A93`, 1.5 wide, dashes 2 and 6 |
| Table disc | none | Ice `#A7C4D4`, radius 132 |

**(builder's call:** draw one SVG at the dark version's geometry for both themes, and switch only the disc and the seat line's color. One drawing is less to keep right than two.**)**

### Light and dark

The page follows `prefers-color-scheme`. There is no switch on the page.

| | Light | Dark |
|---|---|---|
| Ground | `#eef3f6` | Banner `#16191D` |
| Text | Iron `#22262B` | white |
| Quieter text | `#4a5560` | `#a8b5bf` |
| Rules | `#c9d6de` | `#2d343c` |
| Primary button | `#3d6178` fill, white text | Ice `#A7C4D4` fill, Iron text |
| Secondary button | `#3d6178` border and text | Ice border and text |
| Logo | `mark-tile.svg` over `wordmark.svg` | `mark-tile.svg` over `wordmark-on-dark.svg` |
| The table | Pieces straight on the ground | Pieces on a lit Ice disc |

The dark version puts the pieces on an Ice disc because the app is light only: its seven power colors are dark tones chosen for a pale ground, and they nearly disappear on Banner. The disc keeps the exact colors and makes the table the brightest thing on the page. Lighter tints of the power colors were shown and turned down, because they would be seven new colors that exist nowhere else in the project.

The light values are the ones `guide/index.html` uses, so the two public pages match.

The pieces on the table are artwork, not text or controls, and keep the app's colors whatever their contrast. On the Ice disc the palest pairings are Italy at about 2.9 to 1 and Austria at about 3.1 to 1; that is accepted, because the drawing carries no information a visitor needs. **(builder's call)**

Every pairing of text and ground meets WCAG AA contrast (4.5 to 1 for text, 3 to 1 for large text and for the edges of controls). Check each pairing in both themes and adjust a value if one falls short, keeping to the brand colors in `assets/brand/tokens/colors.css` where one fits.

### Layout

- **Phone first.** A single centered column, comfortable at 320 pixels wide, with at least 16 pixels at each side.
- **Wide screens.** The same single column, centered, no wider than about 34rem. The page does not rearrange into two columns. **(builder's call)**
- **Buttons** are full width in the column on a phone, at least 44 pixels tall, with a clear focus ring.
- **Text** sizes are in `rem`, and no root font size is set, so text follows the person's own size setting.
- **No motion.** Nothing animates.

### Type

- **Fraunces SemiBold** for the headline, served from the site itself as a WOFF2 file, with `font-display: swap` and Georgia then a generic serif behind it. The guide loads Fraunces from Google Fonts; this page must not, because every visit would then be reported to another host.
- Take the font from the Fraunces project's own releases (github.com/undercasetype/Fraunces), keep its `OFL.txt` beside it, and subset it to the Latin range and the one weight if a tool for that is at hand. This is the first font file in the repository; `assets/brand/README.md` says the brand package holds none, and that stays true because the file lives in `site/`.
- **Everything else** uses the system sans-serif stack that the guide and the app use. The small section headings ("Get the app", "Support the project") use the same stack, uppercase and letter-spaced, in place of the monospace face the mockups borrowed. **(builder's call:** one web font, not two.**)**

### The head of the page

- `<title>`: "Trucebearer".
- Meta description, in the words of the app's own manifest: "Enter your secret orders on your phone and have each turn adjudicated, around a physical board."
- Link-preview fields (`og:title`, `og:description`, `og:image`, `og:url`, `twitter:card`), with `og:image` pointing at the copied `og-image-1200x630.png` by its full address.
- The favicon set copied from `assets/brand/rails/public/`: `icon.svg`, `favicon.ico`, `apple-touch-icon.png`.
- `theme-color` for each theme, matching the ground.
- A canonical link to `https://trucebearer.app/`.

## The links

Every outbound address lives in one data file, `site/_data/links.yml`. As shipped:

```yaml
play: https://play.trucebearer.app
guide:
source: https://github.com/plainprogrammer/trucebearer
stores:
  app_store:
  google_play:
supporters: []
```

A supporter entry has a `name` (the button's words, for example "Sponsor on GitHub") and a `url`.

The rule for every entry except `play` and `source`, which are always present: **a blank entry renders nothing at all.** Not a disabled button, not a placeholder, not an empty heading.

- **`guide` blank:** the "Read the guide" button is absent and "Play" stands alone. The guide address is left blank until the guide is published, so the page can go live first.
- **Both stores blank:** the whole "Get the app" section, its heading and its rule are absent. One filled in: that one link shows.
- **`supporters` empty:** the whole "Support the project" section is absent.

### The store links

When a store link is filled in it renders as a button in the site's own style, with the words "Download on the App Store" or "Get it on Google Play". The stores' official badge artwork is not part of this work: each comes with its own usage terms and would need its own entry in `NOTICE`, which is a decision for when the apps are in the stores (#211).

## How it is built

- **Jekyll**, the current stable release, pinned in `site/Gemfile` with a committed `Gemfile.lock`. No theme. No plugins beyond the gems `jekyll` itself depends on.
- **Check the Ruby first.** The root `.ruby-version` is 4.0.10. Before anything else, confirm that the current Jekyll installs and builds on it. If it does not, stop and say so in the Issue; do not add a `.ruby-version` to `site/`.
- **Build:** `bundle exec jekyll build` in `site/` writes the whole site to `site/_site/`, which is ignored by git. That folder is everything a host needs. The site is served from the root of its domain: `url` is `https://trucebearer.app` and `baseurl` is empty.
- **Structure:** one layout that owns the head, the footer and the theme; the home page as `index.html`; the artwork as includes; one plain CSS file (no Sass); the data file above. A second page added later should need only its own content file.
- **The artwork is copied, not linked.** Files used as files (the mark, the two wordmarks, the favicon set, the link-preview image) are byte-for-byte copies of their masters in `assets/brand/`, shown with `img` (the wordmark through `picture`, switched by `prefers-color-scheme`). The three piece drawings are inline SVG, because their color is set on the page, with the same path data as their masters in `assets/icons/`. Copies stay CC BY-SA 4.0.
- **A 404 page** that shares the layout: the same logo, one line saying the page isn't here, and a link home. Most static hosts serve `404.html` for a missing address. **(builder's call)**
- **No JavaScript, no cookies, no third-party requests,** and no `<style>` element or `style` attribute in the built pages except inside the inline SVG where a piece's color is set, so a strict content security policy can be applied by the host. If a piece's color can be set with a class instead, prefer that.

## Tests

RSpec, in `site/spec/`, run with `bundle exec rspec` from `site/`. The specs build the site and read the files in the output. Keep them to the standard library and RSpec unless an HTML parser is truly needed; say why in the pull request if one is added.

They check at least:

- **The links.** "Play" goes to the `play` address and the source link to `source`.
- **Blank means absent.** With the shipped data file there is no guide button, no "Get the app" section and no "Support the project" section, and the page contains none of their headings.
- **Filled means present.** Built with a fixture data folder in which everything is filled in, the guide button, both store links and each supporter link appear with the right addresses. (Jekyll's `data_dir` setting, given in a second config file, is one way to build against fixtures.)
- **The disclaimer** and the license line are in the footer.
- **The game's name** appears only in the description paragraph and the disclaimer: not in the title, a heading, a button, an `alt`, an `aria-label` or any `meta` field.
- **Nothing leaves the site.** No `script` element, and no stylesheet, font, image or other resource loaded from another host. Outbound links are only the ones from the data file.
- **The table.** Seven pieces, four armies and three fleets, in the seven power colors, each color once.
- **The copies match the masters.** Each copied file equals its master in `assets/brand/`, and each inline piece drawing's path data equals its master's in `assets/icons/`. When a master changes, this fails until the copy is refreshed.
- **The 404 page** builds and links home.

Contrast and the look at phone width and on a wide screen, in light and dark, are checked by eye against the mockups before the pull request is opened, with screenshots of all four in the pull request.

## What ships with it

- `site/AGENTS.md` (and a one-line `CLAUDE.md` that imports it): what the side is, that it never changes another side, how to build and test, the words rule above, and the "blank means absent" rule.
- `site/README.md`: how to install, build, preview locally and run the specs; how to fill in a link; and what a host needs (run the build, publish `_site/`).
- `site/LICENSE` (CC BY-SA 4.0), and an AGPL-3.0-or-later `LICENSE` in `site/spec/` and in `site/bin/` if that folder exists.
- `site/docs/`: the system document this spec is folded into when the pull request ships. This spec and its plan are deleted in that same pull request.
- `site/.gitignore` for `_site/`, `.jekyll-cache/` and the like.
- No `CHANGELOG.md`: the site has no versions or releases. **(builder's call)**

CI for the site (`.github/workflows/site.yml`) and every root file belong to #227, not to this pull request.

## Left to the builder

- The exact file and include names inside `site/`.
- How the one SVG switches between its light and dark forms.
- Spacing, sizes and weights, within what the mockups show.
- The exact wording of the 404 line, the screen-reader label on the table and the footer's link text.
- Whether a `bin/` script (for example one that refreshes the copies from `assets/`) is worth having.
