# The home page

How the page at `trucebearer.app` is built, and why. `site/AGENTS.md` holds the working rules; this document holds the design they protect. The specs in `site/spec/` check most of what is stated here.

## Purpose

The page is the project's front door. Most visitors already know the board game and have heard of Trucebearer from a friend, a store listing, the GitHub README or a search, but do not yet know what it does. So the page says what Trucebearer is in one plain sentence and spends the rest on an invitation to sit down together. It sends people to the app at `play.trucebearer.app` and to the guide.

The page does not explain the game or the app. It has no rules, no feature list, no screenshots and no clips: the guide does that. It has no sitemap, feed, analytics, contact form or newsletter, and it takes no payments. Supporter links point at other services.

The page fails, even when it works, if a visitor sees something unfinished, if it implies that Trucebearer is official or endorsed by the game's publisher, if it loads anything from another host, sets a cookie or needs JavaScript, or if the pieces appear in colors other than the app's.

## The order of the page

From top to bottom:

1. **The logo.** The tiled mark, drawn at 56 pixels, above the wordmark. The mark is the same file in both themes. The wordmark is `wordmark.svg` in light and `wordmark-on-dark.svg` in dark, switched by a `picture` element. Both are outlined drawings, so the logo needs no font. A quarter of the mark's height is kept clear on every side, as `assets/brand/README.md` asks. The logo links home.
2. **The table.** The artwork described under "The table".
3. **The headline,** "Gather round the table." It is the page's only `h1`.
4. **The description.** One paragraph: "A companion for the board game Diplomacy, played face to face. Everyone enters secret orders on their own phone, and Trucebearer works out the turn."
5. **The buttons.** "Play" is the primary button and opens the app. "Read the guide" is the secondary button.
6. **Get the app,** when a store link is filled in: a small heading and a button for each store.
7. **Support the project,** when a supporter link is filled in: a small heading, the sentence "Trucebearer is free and open source." and a button for each supporter.
8. **The footer.** A link to the source, the license line "Text and artwork: CC BY-SA 4.0", and the trademark disclaimer from the repository's README, which ends by asking people to support the game by buying a copy.

Sections 6 and 7 and the footer each sit below a thin rule. When neither optional section is filled in, the footer follows the buttons directly.

The page for a missing address, `404.html`, uses the same layout: the logo, the heading "That page isn't here.", a link back to the home page, and the footer.

## The head

| Field | Value |
|---|---|
| `<title>` | "Trucebearer" on the home page; "Page not found · Trucebearer" on the 404 page |
| `description` and `og:description` | "Enter your secret orders on your phone and have each turn adjudicated, around a physical board." These are the app manifest's own words |
| `og:title` | The same as the title |
| `og:image` | The full address of the copied `og-image-1200x630.png`, built from `url` in `_config.yml` |
| `twitter:card` | `summary_large_image` |
| `og:url` and the canonical link | The page's own address, built from `url` in `_config.yml`, on every page except the 404 page. A 404 page has no address of its own to name |
| `theme-color` | The ground color of each theme |
| Icons | `icon.svg`, `favicon.ico` and `apple-touch-icon.png` |

## The table

One inline SVG drawing: a supply center in the middle and seven pieces evenly spaced on a dotted circle around it, the first at the top, alternating army and fleet. The drawing is 280 by 280 units and shows no wider than 22.5rem.

| Position, clockwise from the top | Piece | Power | Color |
|---|---|---|---|
| 1 | Army | England | `#822635` |
| 2 | Fleet | France | `#744983` |
| 3 | Army | Germany | `#196666` |
| 4 | Fleet | Italy | `#866713` |
| 5 | Army | Austria | `#586f2a` |
| 6 | Fleet | Russia | `#994324` |
| 7 | Army | Turkey | `#324e8f` |

- **The colors** are the app's power colors (`web/docs/design-system.md`). Each piece takes its color from a class such as `power-england` in the stylesheet, so the page needs no `style` attribute. The marks on each piece stay white, and the supply center is Iron `#22262b` with a white disk.
- **No power-initial tags.** The drawing is artwork, not a board position. Which power holds an army or a fleet here means nothing, so the tags the app shows on its board would only add noise.
- **The drawings** are the large ones from `assets/icons/`: `army.svg`, `fleet.svg` and `supply-center.svg`. Each is drawn once as a `symbol` and placed with `use`.
- **Geometry.** The supply center is 100 units wide. Each piece is 42 units wide, centered on a circle of radius 96. A disc of radius 132 sits behind everything. One drawing serves both themes; only the disc's color and the seat line's color change.
- **For screen readers** the whole drawing is one image with the label "Seven board pieces, four armies and three fleets, gathered in a ring around one supply center."

## Light and dark

The page follows the device's light or dark setting through `prefers-color-scheme`. There is no switch on the page. The colors are custom properties in `assets/site.css`.

| Token | Light | Dark | Used for |
|---|---|---|---|
| `--ground` | `#eef3f6` | Banner `#16191d` | The page background |
| `--text` | Iron `#22262b` | `#ffffff` | The headline and body text |
| `--quiet` | `#4a5560` | `#a8b5bf` | The description, the small section headings, the footer |
| `--rule` | `#c9d6de` | `#2d343c` | The rules above the sections and the footer |
| `--action` | `#3d6178` | Ice `#a7c4d4` | The primary button's fill, the secondary button's edge and words, links in the footer, the focus ring |
| `--on-action` | `#ffffff` | Iron `#22262b` | The primary button's words |
| `--disc` | `#eef3f6` | Ice `#a7c4d4` | The disc behind the table |
| `--seat-line` | `#c9d6de` | Steel `#4f7a93` | The dotted circle through the pieces |

- **The light values match the guide's page,** so the two public pages look like one project.
- **Dark puts the pieces on an Ice disc.** The app is light only, and its seven power colors are dark tones chosen for a pale ground. On Banner they nearly disappear. The disc keeps the exact colors and makes the table the brightest thing on the page. In light the disc is the ground color, so it does not show. Lighter tints of the power colors would be seven new colors that exist nowhere else in the project.
- **Contrast.** Every pairing of text and ground meets WCAG AA, 4.5 to 1. The lowest in light are `--action` on `--ground`, at 5.9 to 1, `--on-action` on `--action` (the primary button's words), at 6.6 to 1, and `--quiet` on `--ground`, at 6.8 to 1. `spec/stylesheet_spec.rb` computes the text pairings in both themes on every run. The small section headings use `--quiet` because Steel reaches only 4.1 to 1 on the light ground.
- **The pieces keep the app's colors** even where their contrast is low. On the Ice disc, Italy reaches about 2.9 to 1 and Austria about 3.1 to 1. That is accepted because the pieces are artwork: they carry nothing a visitor needs to read or press.

## Layout and type

- **One centered column** at every width, no wider than 34rem, with at least 1rem at each side. The page never rearranges into columns, because it holds too little to need them.
- **Buttons** fill the column, are at least 2.75rem tall, grow with their text, and show a 2-pixel focus ring.
- **Text sizes are in `rem`,** and the page sets no root font size, so text follows the reader's own setting. Nothing animates.
- **The headline** is Fraunces SemiBold, with Georgia and then a generic serif behind it, and `font-display: swap` so the text shows at once in Georgia while the font loads. The font file is served from the site itself, because loading it from Google Fonts, as the guide does, would report every visit to another host. It is the only web font.
- **Everything else** uses the system sans-serif stack that the guide and the app use. The small section headings use it too, in capitals and letter-spaced.

## The links

Every outbound address is in `_data/links.yml`, so filling one in later is a one-line change. `play` and `source` are always present. Every other entry is optional: `guide`, `stores.app_store`, `stores.google_play`, and `supporters`, a list of entries each with a `name` (the button's words) and a `url`.

- **Blank means absent.** An optional link renders only when both its address and its words are present after spaces are stripped. Otherwise there is no button, no heading, no rule and no placeholder. A blank `guide` leaves "Play" alone. Two blank stores leave out the whole "Get the app" section. A list with no whole supporter leaves out the whole "Support the project" section. The page can then go live before the guide, the store listings or any supporter service exist, and a visitor never meets a link that goes nowhere.
- **The test is the same for every entry.** `_includes/optional-link.html` strips the address and the words and renders the button only when neither is empty. Jekyll's templates treat an empty string as true, so a plain `if` would show a button for `""`.
- **The store links are plain buttons** in the site's own style, with the words "Download on the App Store" and "Get it on Google Play". The stores' official badge artwork is not used: each badge comes with its own usage terms and would need its own entry in the repository's `NOTICE`.

## Copies of the brand

The site never links into the repository's `assets/`, because the built folder must stand alone on any host. It holds copies.

| Copy | Master | How it is used |
|---|---|---|
| `assets/brand/mark-tile.svg` | `assets/brand/masters/mark-tile.svg` | `img` |
| `assets/brand/wordmark.svg`, `wordmark-on-dark.svg` | `assets/brand/masters/` | `img` inside `picture` |
| `assets/brand/og-image-1200x630.png` | `assets/brand/social/og-image-1200x630.png` | The link-preview image |
| `icon.svg`, `favicon.ico`, `apple-touch-icon.png` | `assets/brand/rails/public/` | The icons |
| The three `symbol` drawings in `_includes/table.html` | `assets/icons/army.svg`, `fleet.svg`, `supply-center.svg` | Inline SVG, because the page sets each piece's color |

The file copies are byte-for-byte equal to their masters. The inline drawings have the same path data, fills and fill rules as their masters, in the same order. `spec/artwork_spec.rb` and `spec/head_and_footer_spec.rb` compare each copy with its master on every run, so a changed master fails the specs until the copy is refreshed (`site/README.md`, "Refreshing a copy"). The copies stay under CC BY-SA 4.0.

## What a page may contain

- **No script, no `<style>` element and no `style` attribute,** and nothing loaded from another host: no stylesheet, font or image. Each piece's color is set through a class. A host can then send a strict content security policy, and a visit is seen by no one but the host.
- **No cookies,** and no state of any kind. The site is a folder of static files.
- **Published files are listed.** Jekyll publishes every file it is not told to leave out. `_config.yml` excludes the documents, the license, `docs/` and `spec/`, and `spec/publishing_spec.rb` names exactly the files the build publishes, so a new file cannot reach the host unnoticed.
- **The site is served from the root of `trucebearer.app`.** `url` is `https://trucebearer.app` and `baseurl` is empty, and pages link to their files from the root.
