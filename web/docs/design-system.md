# Design system

The visual rules every screen of the web app builds to. Screens #21 to #28 and #51 take their parts from the catalog at the end of this page, and add each new part to `/styleguide` in the same pull request.

Where things live:

- **Decisions:** `docs/architecture.md`, "Design system". If this page and that section disagree, say so in an Issue.
- **Values:** `web/app/assets/stylesheets/tokens.css`. A spec holds the palette and power values exactly, and checks that every color token appears on this page with its value.
- **Contrast:** `web/spec/styles/contrast_spec.rb` computes every documented pair from the token file on each run.
- **The stylesheet's rules:** the section "Stylesheet rules" below, held by `web/spec/styles/` (the rules spec, the contrast spec and the words spec).

The look is light only. It comes from the Cold War palette of the logo: pale blue Ice and its tints for the light end, dark Iron for text, a darker steel blue for the main action, and signal amber for focus.

## Palette

Colors are CSS custom properties named `--color-...`. Rules read tokens only; no screen writes a raw color.

| Token | Value | Used for |
|---|---|---|
| `--color-page` | `#eef3f6` | Page background |
| `--color-surface` | `#ffffff` | Action area, list rows, fields, the secondary button fill, the power-initial tag's tile |
| `--color-ice` | `#a7c4d4` | The header's fill. A background only: never text, never a control's edge, never a line |
| `--color-ice-pale` | `#dde8ee` | Selected rows, the host section (built by #21), the "acting as" banner (later screens) |
| `--color-steel` | `#4f7a93` | Decorative only: the rule under the header. It carries no meaning and no control uses it |
| `--color-text` | `#22262b` | Body text, headings ("Iron"); the unowned supply center's edge and center |
| `--color-text-muted` | `#4a5560` | Hints, placeholders, secondary text |
| `--color-border` | `#65727e` | Edge of a field, a secondary button, a list row |
| `--color-link` | `#2c5873` | Links in running text |
| `--color-link-visited` | `#5b3a7a` | Visited links |
| `--color-primary` | `#3d6178` | The main action: the primary button |
| `--color-primary-pressed` | `#2b4657` | The primary button pressed |
| `--color-on-primary` | `#ffffff` | The label on a primary button |
| `--color-danger` | `#9e2a22` | Destructive actions, "dislodged", errors |
| `--color-danger-pressed` | `#7a1f19` | The danger button pressed |
| `--color-on-danger` | `#ffffff` | The label on a danger button |
| `--color-focus` | `#a8480a` | The focus ring |
| `--color-disabled-text` | `#56606a` | A disabled control's label and edge |
| `--color-disabled-fill` | `#d3dce2` | A disabled control's fill |
| `--color-on-power` | `#ffffff` | A power's name on its badge; the center of an owned supply center; the outline of the board map's units and abbreviations. It is the same white the artwork's marks are drawn in |

`primary` is the main action. `steel` is decorative only.

Outcomes and seat states do not get their own hues. They are words (and, from #82, a glyph) on a neutral or tinted ground. Only "dislodged" and errors use `danger`.

### Documented pairs

Every pair below is computed from the tokens on each spec run, and none may fall under its minimum. Text pairs need 4.5, and non-text pairs (edges, rings, rules) need 3.

| Foreground on background | Minimum |
|---|---|
| `text` on `page`, `surface`, `ice`, `ice-pale` | 4.5 |
| `text-muted` on `page`, `surface`, `ice-pale` | 4.5 |
| `link` and `link-visited` on `page`, `surface`, `ice-pale` | 4.5 |
| `on-primary` on `primary`, `primary-pressed` | 4.5 |
| `danger` on `page`, `surface` | 4.5 |
| `on-danger` on `danger`, `danger-pressed` | 4.5 |
| `on-power` on each power color | 4.5 |
| each power color as text on `surface` (the initial tag) | 4.5 |
| `primary`, `primary-pressed`, `border`, `danger`, `danger-pressed` against `page`, `surface`, `ice-pale` | 3 |
| `focus` against `page`, `surface`, `ice`, `ice-pale` | 3 |
| `steel` against `page`, `surface` | 3 |
| `disabled-text` on `disabled-fill` | 3 |
| each power color against `page`, `surface`, `ice-pale` | 3 |

A new color is one token plus one documented pair, or the contrast spec fails. If a pair fails, raise it with the numbers. Do not change a value.

## Power colors

Seven muted, original colors, one per power. Each is named `--color-power-<identifier>`.

| Power | Token | Value | Hue |
|---|---|---|---|
| Austria | `--color-power-austria` | `#586f2a` | olive |
| England | `--color-power-england` | `#822635` | oxblood |
| France | `--color-power-france` | `#744983` | plum |
| Germany | `--color-power-germany` | `#196666` | teal |
| Italy | `--color-power-italy` | `#866713` | ochre |
| Russia | `--color-power-russia` | `#994324` | rust |
| Turkey | `--color-power-turkey` | `#324e8f` | cobalt |

- **The values are fixed.** They are the maintainer's choice (decision 42), not the output of a method, and nobody tunes one by eye. England and Russia are 25.7 degrees apart in hue, just over the 25-degree rule that a spec checks, so even a small change can break it.
- **Provenance.** Each hue was chosen to differ from the color the power's piece commonly has in print. Nothing was taken from any edition: no edition's colors, artwork or fonts were sampled, traced or looked up, and no edition was consulted.
- **Always with a name or an initial.** A power color is never shown alone. A badge carries the full name, a unit carries the initial in its tag, and a supply center's owner is in its label.
- **Color blindness.** Austria, Italy and Russia look alike to a person with red-green color blindness. That is why units carry an initial and badges a name.
- **Where a power color may be used:** the fill of a power badge, the fill of a unit's silhouette, the owned disk and edge of a supply center, the text and border of the power-initial tag, and, as a pale tint, the province of a center it owns on the board map. Nowhere else: not as a plain text color, a line, a dot, or a button color.

## Type

- **Body text** is the system sans, `--font-sans`. Sizes are `rem` steps (`--text-sm` to `--text-2xl`), and body text is never under 16 pixels.
- **Mono** is `--font-mono: "Plex Mono", ui-monospace, "SF Mono", Menlo, Consolas, monospace`. The face is IBM Plex Mono Medium, Latin subset, one WOFF2 file served by this app with `font-display: swap`. It is used only for phase headers, join codes, province abbreviations, outcome tags and the power-initial tag. Elsewhere, put the `.mono` class on the element. Do not read `--font-mono` in a new rule.
- **Phase headers** are capitals with letter spacing set in CSS. The source text stays in sentence case.
- **Medium only.** The face has one weight, so bold and regular look the same in `.mono`. Never rely on bold to mean something there. The `@font-face` declares the face for a weight range, so the browser does not fake a bold.
- **No request to a third party.** The font file, the stylesheets and the scripts all come from this app.

## Units and supply centers

- One **army** drawing (a chevron shield) and one **fleet** drawing (a warship) serve every power, filled with the power's color. The artwork's full drawings are used from 24 pixels up, and the `-small` drawings below that.
- **Power-initial tag.** A white tile in the bottom-right corner of every unit, holding the power's initial (A, E, F, G, I, R, T) in the power's color, with a border in the power's color. It is part of the icon, so it works where no name is printed.
- **Supply center.** Owned is a disk in the owner's color with a white center. Unowned is a white disk with an Iron (`text`) edge and an Iron center.
- **Sizes.** List rows use 32 pixels, and the board map asks for units at 20, which takes the small drawings, and scales them into the map (`The board map`). The helper draws any size, but the 14-pixel text rule is exempted for the tag initial only at the sizes this app uses, 20 to 48 pixels. A size under 20 is outside that exemption.
- **Small icons need a name.** At 20 pixels the tag's initial is only about 5 pixels tall, so in this release's lists and screens a visible name sits beside a unit icon under 24 pixels, and the icon is then `decorative: true`. The board map names its units in words under the picture, not beside each icon.
- **The artwork.** The master drawings are in `assets/icons/` (CC BY-SA 4.0). The app uses byte-for-byte copies in `web/app/assets/images/icons/`, and a spec fails if a copy differs from its master. Change the master, then copy it again. Never edit a copy.

## Helpers

`unit_icon` and `supply_center_icon` are **the only way** to draw these icons, as `power_badge` is the only way to draw a badge.

```ruby
unit_icon(power, type, size: 32, decorative: false)
supply_center_icon(owner, size: 32, decorative: false)
```

- They inline the SVG (no `url(`, no `<img>`), and color it by power token through classes.
- Unless `decorative: true`, they render `role="img"` with a label: "Army, Austria", "Fleet, England", "Supply center, Italy", or "Supply center, unowned" for a `nil` owner. With `decorative: true` they render `aria-hidden="true"` instead, because a visible label sits next to them.
- The power and the type each accept a symbol or a string. An unknown power or type, or a size that is not an Integer above zero, raises `ArgumentError`. A `nil` owner is the unowned look.
- Parts of a drawing are classes (`unit-icon__silhouette`, `supply-center-icon__disk`, and so on). A page with many icons never repeats an id.

`glyph` draws the interface glyphs (see "Glyphs (#82)" below); it never draws a unit or a supply center.

Issue #21 adds three more helpers: `join_code_text(code)` (the code as mono text in two groups), `qr_card(url, label:, caption: nil)` (an inline SVG code on white, the caption, the link as text) and `power_tiles(taken: [])` (seven tiles, each with its badge). Draw these parts only through them.

## The board map

The app's one picture of the board (`behavior/board.md`, "The board map"). It is an SVG served as an image, so no page stylesheet reaches it: every color is written into it from the color tokens.

- **Copies.** The Realistic base map and its anchors in `app/assets/images/map/` are byte-for-byte copies of the masters in `assets/map/` (CC BY-SA 4.0), and a spec fails when a copy differs or app code reads the master folder. Change the master, then copy it again. Never edit a copy: the drawing is composed on top of it.
- **Sizes.** In the map's own units (the base map is 1000 wide), a unit is a square of side 18.025, a supply-center marker one of side 7.725, a province abbreviation is 7.6875 high and a coast's 5.775. Units and markers come from `unit_icon` (asked for 20, for the artwork's small, bolder drawings) and `supply_center_icon` (12), scaled to those sizes: 1.75 times the room the anchors were made for, and 1.25 times for the rest, because units any larger would push many marks off their provinces. The picture is scaled to the column, so at a phone's width a unit is about 6 CSS pixels and its initial cannot be read until the player zooms; the words under the map name every unit.
- **Where marks stand.** One rule, in `BoardMap::Layout`, goes by a place and whether that place is held, never by its neighbors, so a mark is always found in the same spot and every position can be checked ahead of time. A unit stands on its place's unit anchor. A held place's abbreviation is just below the unit (12.96 down from its middle, 12.0 for a coast) and its supply-center marker at the upper left (12.49 left, 5.63 up). An empty place's abbreviation stays on the label anchor, and an empty province's marker stands on the unit anchor, where a unit would; the anchors' marker points are not used. A unit on a coast leaves the province's own abbreviation and marker at their empty spots. Abbreviations are moved and resized as the drawing is composed: each of the base map's is matched to its place by the anchors' label point, and drawing raises unless all 81 match one to one.
- **Moved marks.** Where the default would fail a check, one entry of `app/models/board_map/exceptions.yml` moves that one mark. An entry has a place, a mark (unit, abbreviation, marker or dislodged), a case (held or empty; none for a dislodged unit), an offset from the default spot (so it follows its anchor when the master moves it), the check the default fails and a reason. An abbreviation or marker moves before a unit does. No mark is made smaller and no check is weakened to fit: a place that no entry can meet goes to the maintainer.
- **Checks.** A spec sets every state of every province against every state of every other, from the base map's outlines: no two marks that can be on the board together touch; every marker's disc, every unit's and dislodged unit's middle and every empty place's abbreviation is inside its own province, and at least four fifths of every dislodged unit's square is, because with less it reads as the neighbor's; the abbreviation under a unit is at most nine tenths as far from it as from any other province's unit; everything stays inside the picture; and no entry is unneeded. A unit takes its square, a marker the square of side 6.76 that holds its disc, an abbreviation a box (0.66 × characters + 0.2) × font size wide, outline included. An image cannot load the web font, so abbreviations are set in the phone's monospace; 0.66 of the font size a character is wider than SF Mono (0.618), Menlo (0.602) and Android's monospace (0.600), and a system spec measures the test browser's.
- **Tints.** The province of an owned center takes 20 parts of the owner's color to 80 of `ice-pale`, as a style on the area's own path (the base map's embedded rule would beat a presentation attribute). A spec computes that `text` is at least 4.5:1 on every tint, that `text` is that on the white outline and on every fill of the base map too, and that each power color is at least 3:1 on its own tint and 4.5:1 against the white outline.
- **Outline.** Every unit silhouette has a thin white outline painted behind its fill, and every abbreviation one a fifth of its font size wide painted behind its letters, both in `on-power`, which keeps them clear of tints, borders and sea.
- **Tag.** A unit's initial is set in the system monospace, because an image cannot load the web font.
- **Dislodged.** A dislodged unit is a unit of the same size, 21 left of and 12.25 below the unit now in its province, inside a dashed ring in `danger` (radius 0.62 of its side, line 0.077, dash 0.19, gap 0.13), above everything else; the ring is drawn under its own unit, whose corners reach past it. The ring is not held to the checks: it is a thin dashed line, and where it crosses a neighbor it hides nothing. When no unit stands in the province, the province is drawn as if one stood on the dislodged unit's place.
- **Limits.** No `url(`, opacity, filter or blend mode.

## Stylesheet rules

- **Delivery.** The styles are plain modern CSS files in `app/assets/stylesheets/`, linked by the layout's `stylesheet_link_tag :app`: Propshaft alone, no preprocessor, no bundler, no Node, no new gem; the cascade order is independent of file names and load order; only CSS features MDN lists as Baseline "widely available" (so the same stylesheet works in a Hotwire Native web view). The folder weighs at most 34 KB (34,816 bytes) in total, uncompressed, every file counted and the style guide's own rules included, and the style guide's file stays under 6 KB (6,144 bytes) of that (the font file is not a stylesheet). If a change cannot fit, raise it with the numbers; do not raise the cap quietly. No `@import`, no `url(` other than the one in the single `@font-face`, no web font other than that one, no JavaScript and no inline `style` attributes, and no `!important` other than in one documented place. The layout sets `lang="en"`, the viewport meta tag and `viewport-fit=cover`, so the stylesheet can use the safe-area insets, and the viewport tag never sets `user-scalable=no` or a maximum scale.
- **Tokens.** Every value that may repeat is a CSS custom property on `:root` in one file that holds only tokens: color (`--color-…`, six-digit hex with no transparency, so every contrast ratio is exact), type (`--font-sans`, `--font-mono`, `--text-sm` to `--text-2xl`, `--leading-*`, `--weight-*`), spacing (`--space-1` to `--space-8`, `--gutter`), and sizing (`--tap-min`, at least 44 CSS pixels at any root font size, `--content-max`, `--radius`, `--border-width`, `--focus-width` of at least 2 pixels, `--focus-offset`, `--scroll-pad`, `--scroll-pad-bar`). Rules read tokens only: no raw color, raw font stack, raw font size or raw spacing outside the token file (exempt: media query conditions, `0`, percentages and layout fractions, the family name and weight range inside the one `@font-face`, and the presentation attributes inside the inlined drawings). A custom property that holds a color lives only in the token file and is a `--color-*` token. `--font-sans` is system fonts only, with `system-ui` first and a generic `sans-serif` last; `--font-mono` is the self-hosted face first, then system monospaces, with a generic `monospace` last. The type scale is in `rem`, with `--text-base` at `1rem` and no step smaller than `0.875rem`.
- **Where each color is used.** `page` is the page background; `surface` the action area, list rows, fields, secondary button fill and badges' surroundings; `ice` a background only, never text and never a control's edge (the header's fill); `ice-pale` selected rows, the host section and callouts; `steel` decorative only (the rule under the header); `text` body text, headings and the label on a secondary button; `text-muted` hints and secondary text; `border` the edge of a field, a secondary button and a list row; `link` and `link-visited` links in running text; `primary`, `primary-pressed` and `on-primary` a primary button's fill, pressed fill and label; `danger`, `danger-pressed` and `on-danger` error text, an invalid field's edge, and a danger button; `focus` the focus ring; `disabled-fill` and `disabled-text` a disabled control; `power-<id>` and `on-power` a power badge, a unit icon's silhouette and an owned supply center. Pressed and hover fills differ from resting fills (the contrast spec checks), and every pressed state also draws an inset ring of `--border-width` inside the edge, so pressing is visible by shape as well as fill; link hover thickens the underline.
- **The frame.** Every page has the same frame: a header in a browser (the app name as a link to the root page, no larger than `--text-lg`, which scrolls away with the page and carries the link to sign in or to the account), a main area, and an optional action area that renders only when a page supplies `content_for :actions`. The action area is in the page flow after main and stays stuck to the bottom of the viewport while the page scrolls, as long as the viewport is at least 30rem tall and the app is not installed (display mode `minimal-ui` or `standalone`); otherwise it flows after the content. It does not stick in an installed web app because an iPhone Home Screen app can leave a stuck area where it was while the page scrolls, so that it travels with the content and lies over the last unit rows, which no amount of scrolling then reaches. What sets that off is not known. Separately, the same app lays the page out in a viewport shorter than the screen ([WebKit bug 313800](https://bugs.webkit.org/show_bug.cgi?id=313800)). The rule covers an installed app on any platform, since a stylesheet cannot name one. The page is at least one viewport high, so a short page puts the action area at the bottom. A scroll padding of `--scroll-pad` at the bottom keeps a scrolled-to control from being entirely hidden (WCAG 2.4.11 asks only that it is not entirely hidden). Content is clear of the unsafe edges, held to `--content-max` and centered, while the header and action area backgrounds run edge to edge. On a screen with the submit bar, taller than other action areas, the scroll padding is `--scroll-pad-bar` wherever the area is stuck, so a focused unit row is scrolled clear of the whole bar. Up to two buttons share a row equally in the action area, in the order the page gives them (the submit bar is the exception: "Submit orders" takes the wider share of its row, three parts to the link's two, so Submit stays the main action, and text too large for both stacks them); a single button, and any button that no longer fits beside another, takes the full width; every button is at least `--tap-min` high. The stylesheet never lays anything out from a fixed header or action-area height or from `vh` alone (`--scroll-pad-bar` is an estimate of the submit bar in `rem`, so it grows with the text, and it only decides how far a focused control is scrolled), never hides the header or action area with a rule (the layout leaves the header out for a native shell, below), and never makes `main` the scroll container: the page itself scrolls, so Turbo's scroll restoration and a native web view keep working.
- **The frame inside a native shell.** Inside a native shell the frame has no header: the native bar already shows the title and a Back button, so a page's own header would double it. A request is a shell's when its user agent carries Hotwire Native's marker (`hotwire_native_app?`, which also accepts the older Turbo Native marker), and only then does the layout leave out the `<header>` element; a browser's page carries no trace of the native variant. Everything else the frame holds stays: the page's `<title>` (which the native bar reads), `main` with its flash and banners, the footer and the action area. The header's link to sign in or to the account is the native bar's button; on the home and stranger pages the only other link to sign-in is in the lost-seat line's running text (`docs/behavior/games-and-joining.md`, "The home page"). The two variants differ only in markup built per request, and, on an instance that names no app for the shell's platform, in one sentence that takes the place of each passkey control (`docs/behavior/native-shells.md`, "Passkeys in a shell"): no fragment cache or stream holds either, and no page's cache headers differ between them. One conditional in the layout wraps only the header, and a spec checks that.
- **Components and states.** Button (primary, secondary and danger; hover only where hover exists, pressed, focus-visible, disabled by the `disabled` attribute or `aria-disabled="true"` on a link, which also has no `href` or has `tabindex="-1"`), link in running text (underlined, color `link`), list (a stack of rows each with a visible boundary; tappable rows fill the whole row as the target), field (label above the control, optional hint and error; text, email, number and search inputs, select, text area), choice (checkbox and radio with the label inside the tappable row), power badge (the text is the name), headings and text, unit icon, supply-center icon, and mono text. A tap target is at least `--tap-min` high and wide with at least `--space-2` between separate controls. Buttons and fields have a real border, so they stay visible when the system forces its own colors. Keyboard focus shows a ring of at least 2 pixels in `--color-focus` with an offset, and an outline is never removed without a replacement. An invalid field has a changed border and error text under it that starts with the word "Error:" and is tied to the field (`aria-describedby`), so it does not rely on color. A disabled control has a visibly different fill and text color from tokens and ignores pointer events. A placeholder is never the only label. A control's meaning is never in color alone. The board map is the app's one image of its own (`The board map`). No other component uses an icon font, an image or a background image: the other drawings are the inline ones the helpers produce. Transitions are under 150 ms and off for a person who asks for less motion; hover styles apply only where the device can hover; double-tap zoom is suppressed on controls only (`touch-action: manipulation`) and pinch zoom of the page is left alone. Form markup conventions (the "Error:" prefix, `aria-describedby`, the "Required" marker, `aria-disabled`) are patterns shown on the style guide; the app has no form builder.
- **Light only, and no tricks with contrast.** The look is light only (`color-scheme: light`, no dark mode: both pair tables and the power colors would double). Text sizes are in `rem` and never in `px` (the `font` shorthand included), and no root font size is set, so text follows the person's size setting. No `opacity`, `filter`, `backdrop-filter`, `mix-blend-mode` or `color-mix()` is used (the one exception is `opacity: 1` that cancels Firefox's dimmed placeholder), because each makes a documented contrast ratio untrue: states change the token, never the opacity. Color keywords other than `transparent`, `currentColor` and `inherit` are not used. The stylesheet works without JavaScript, `dvh` and `env()` fall back to `vh` and zero, and no page writes a `<style>` element, so a strict content security policy can come later (the board map's image is a document of its own and carries one). A secondary button's and a list row's pressed fill is `page`; the header's app-name link is underlined only on hover and focus, with its focus ring on `ice`; a disabled control's border uses `disabled-text`; rows of one list touch on purpose. The power badge raises `ArgumentError` for an unknown power.
- **Accessibility.** WCAG 2.2 AA where a stylesheet can reach it: contrast (1.4.3, 1.4.11), use of color (1.4.1), resize text (1.4.4), reflow at 320 pixels (1.4.10), focus visible (2.4.7), focus not obscured (2.4.11), and target size (2.5.8, which asks for 24 pixels; this app asks for 44). Links in running text are underlined. Text is selectable and zoomable. The layout owns the landmarks (`header`, `main`, and the footer's `contentinfo`), so each page has them once; a native shell's page has no `header` (the native bar is its banner).
- **The style guide.** `GET /styleguide` shows the tokens and every component in its static variants (default, each variant, disabled and invalid; hover, pressed and focus-visible are checked in a real browser), inside the same layout as every other page. It exists only in development and test (`config.x.styleguide`), responds 404 in production, and is linked from no page a player sees. It shows every color token other than the power tokens as a swatch with its name, and every documented pair as a sample of its foreground on its background with the two token names and the minimum ratio. It shows no measured ratio and holds no code that reads or measures the stylesheets (the contrast spec owns the numbers), and it is not a game screen. Each new component is added to it in the pull request that builds it. Its text is written from scratch for the page.
- **Originality.** The seven power colors and every token value are fixed values chosen by the maintainer, held exactly, with no edition's artwork, board images or fonts consulted. Text on the page is original.

### Checks on a real phone

Desktop Chrome cannot show how Mobile Safari treats zoom, touch, the toolbar and the notch, so four checks stay manual, on a real iPhone, and are repeated over the whole style guide when screens change: (1) a text field, select or text area has a text size of at least 16 CSS pixels when focused, so Mobile Safari does not zoom the page; (2) a button, a link styled as a button or a tappable list row shows a visible pressed state (a different fill and an inset ring) when tapped, even on a quick tap, a long press on it selects no text (and on a game card or tappable list row opens no link preview or menu), a double tap on it does not zoom the page, and pinch zoom of the page still works; (3) with main content taller than the screen and a viewport at least 30rem tall, the action area stays at the bottom edge of the viewport and its buttons stay fully visible while the page scrolls, and in the app added to the Home Screen it follows the content instead, with every row above it reachable; (4) on a phone with a bottom home indicator or a notch, in portrait and landscape, the header (in a browser), content and action area keep clear of the unsafe edges. `web/README.md`, "Checking the style guide on a phone", gives the steps. Layout, tap sizes, sideways scroll and focus are tested in system specs at a phone width (`web/AGENTS.md`, "Testing").

## Touch

Mobile Safari applies `:active` on touch only when the page has a `touchstart` listener, so `application.js` registers one on the document that does nothing and is passive. Without it a quick tap shows no pressed look, and being passive it never delays scrolling.

Tappable components don't select their text on a long press: `.button`, `button.power-tile`, `.choice`, the `.segmented` option labels, the rows and cards (`a.list__row`, `button.list__row`, `a.game-card`) and the board check's summary carry `user-select: none`, with its `-webkit-` spelling for Safari. Text fields and running text never do, so a person can still select what they typed or read. Game cards and tappable list rows also show no link preview and no link menu on a long press (`-webkit-touch-callout: none` turns off iOS's whole long-press menu for the link); an ordinary link in running text keeps both. Each property is declared once, on a grouped selector list at the end of `components.css`.

## Component catalog

Class names follow the pattern of the base stylesheet: block, `__element`, `--variant`. Each screen Issue builds its components to this catalog and adds them to `/styleguide`.

**Already built, restyled by the re-theme:** `.app`, `.app-header` (browser only; with `.app-header__name`, and the account link `.app-header__link` below), `.app-main`, `.app-actions` (with `.app-actions__inner`), and `.app-column`, the centered column that the header, the main area and the action area each hold; `/styleguide` shows them in its "App frame" section; `.button` (`--secondary`, `--danger`); `.list`, `.list__row`; `.field`, `.control`; `.choices`, `.choice`; `.power-badge`.

**Built with the re-theme:** `unit_icon`, `supply_center_icon`, `.mono`.

**Base parts no screen uses yet (#83):** `.choices`, `.choice` and `.choice--disabled` (a list of checkboxes or radios), and `.field__error` (the error line under a control). They are the base form kit and each has a `/styleguide` sample. No 1.0 screen draws them: the screens use `.field`, `.control` and `.segmented`, and say what went wrong in a banner. They stay for the screens that come after 1.0.

**Built from catalogued parts (#83):** the partials `histories/_removed_lines`, the templates in `histories/entries/`, `hosts/_game_name`, `hosts/_seat_row`, `phases/_skipped_note`, `positions/_clears_note`, `positions/_notice`, `positions/_refusal`, `reopenings/_notice`, `results/_live`, `shared/_game_over`, `shared/_lost_seat` and `step_ins/_entry` add no component and no class of their own. Each is built from `.list`, `.list__row`, `.banner`, `.button`, `.text-muted` and `.field__hint`, so none has its own `/styleguide` section. The lost-seat line is a muted paragraph with its links in running text.

**Account link (#42):** `.app-header__link` is the one link at the end of the header, 44 pixels tall: "Sign in", or "Account" once someone is signed in. `.notice-page` is a short message page with one form: the "Check your email" page and the page that confirms a sign-in link use it. The sign-in, account, add-a-passkey, rename and removal pages are built from `.stack`, `.field`, `.control` and `.button`. A hidden element stays hidden: `[hidden]` sits outside every layer, so a component's `display` cannot undo it.

**Empty state (#43):** `.empty-state` is one muted sentence in the game card's box, with no glyph. The home page draws it, in place of the list of games, when a signed-in browser has no games, no seat cookie and no game to claim. Its text names no game, and "Create a game" and "Join a game" stay below it. It is a paragraph (`<p class="empty-state">`), not a link, so it has no hover or focus state.

### Playtest screens

| Component | Class | Built by | Notes |
|---|---|---|---|
| Phase header | `.phase-header` (partial `phases/_header`) | #22 (built) | Season, year, phase type in mono capitals; the viewer's power badge on the right |
| Banner | `.banner` (`--info`, `--warning`, `--danger`; partial `shared/_banner`) | #22 (built) | One sentence ("Orders are locked", "Acting as Italy", "The host entered your orders at 8:42"); rendered through one partial, which draws a glyph (#82) before the sentence, chosen by the kind (info, warning, error). The banner a page's flash draws keeps at least `--space-4` below it, so it never touches the content. #26 builds its step-in bar and the owner's notice from it (`step_ins/_bar`, `step_ins/_notices`), nothing new |
| Confirmation page | `.confirm` (layout partial `shared/_confirm`) | #22 (built) | A full page, not a modal: heading, consequences in plain words, confirm button, cancel link. #26 reuses it for the step-in confirmation, danger variant |
| Join code | `.join-code` (`join_code_text`) | #21 (built) | Six mono characters, large, in two groups of three, as one selectable line of text |
| QR card | `.qr-card` (`__code`, `__caption`, `__link`; `qr_card`) | #21 (built) | QR code on white with a caption under it (the join code, or a power's badge for a seat) and the link as text |
| Power tile | `.power-tile` (`--taken`; `.power-tiles`, `power_tiles`) | #21 (built) | Seven tiles in a grid; an open tile is a button, a taken tile says "Taken" and is not a control |
| Host section | `.host-section` | #21 (built) | `ice-pale` ground with a "Host" heading, apart from the player's own screen |
| Unit row | `.unit-row` (extends `.list__row`; partials `seat_orders/_unit_row`, `seat_orders/_build_row`) | #23 (built), used by retreats, builds and disbands (#46) | Unit icon, the unit's type and province name with its abbreviation (and a coast fleet's coast), current order or "holds" ("disbands" for a dislodged unit with no order), chevron drawn by CSS. A retreat or a disband is a unit's row; a build is a home center's row ("no build" until one is chosen) with the ordered type's icon once it is |
| Picker step | `.picker`, `.picker__draft` (partials `order_pickers/_draft`, `order_pickers/_build_draft`; choices `order_pickers/_choice`) | #23 (built), used by retreats, builds and disbands (#46) | Each step is a page; the draft order so far at the top; choices are a `.list` of links, and the last pick is a form. A retreat, a disband and a build use the same steps as a move, with their own choices ("Retreat", "Disband", "No order (disbands)", "No disband (keeps it)", the builds the engine lists, "No build here"). A fleet on a split coast reads with its coast in the unit line, the supported-unit choices and the trail |
| Submit bar | `.submit-bar`, `.save-status` (partials `seat_orders/_submit_bar`, `shared/_save_status`) | #23 (built) | In `.app-actions`; the button carries the count ("2 of 3 ordered"); the save status reads "Saves when you pick" on a picker step and, in the submit bar, one line that says whether the orders are saved and submitted, with "Saving…" in its place while Turbo submits a form. Before submitting, the button and the link back to the seat share one row (`.submit-bar__actions`); after, the link follows the line |
| Seat status | `.seat-status` (helper `seat_status`, partials `shared/_seat_status` for the rows and `phases/_status` for the heading and stream) | #24 (built) | Seven rows: badge plus one of four states, chosen by one rule in this order: "Nothing to do" for a seat that has nothing to order (a movement-phase power with no units, or a retreat or adjustment phase) (#46; read from the position alone, never from an order), else "Submitted", else "Absent" when nobody holds the power (#48), else "Not submitted"; a glyph (#82) before the word of the three states that have one (submitted, absent, not submitted), and no glyph before "Nothing to do", which is a word alone; a polite live list that a stream message morphs, so only a changed row is announced; the same list on the seat page and next to the host's reveal button |
| Absent seat state | `.seat-status__absent` (on `.seat-status__state`; partial `shared/_seat_status`) | #48 (built) | The state "Absent" of a power nobody holds: the `absent` glyph directly before the word, and the class on the state span. One rule: the text colour is `color-text-muted`; the word and the glyph carry the meaning, never the colour. A held seat that has not submitted stays "Not submitted". The reveal screen and the results say the same in words alone |
| Absence note | `.absence-note` (with `text-muted`; partial `results/_absence_note`, its only writer) | #48 (built) | The lines at the head of a result group that say what civil disorder did to a power, or that the host entered its orders: words only, in the muted text color. Markup only for now: the class has no rule of its own, and it is how a page or a test finds the note. It leads the group's rows, and a power owed builds with no rows gets an empty group for it. `/styleguide` shows it in its Results section, at the head of the host's reading group |
| Result row | `.result-row`, `.outcome-tag` (partials `results/_row`, `results/_outcome_tag`) | #25 (built) | The unit (a fleet on a split coast with its coast) and its order in words, then a mono tag ("Succeeded", "Bounced", "Support cut", "Dislodged"), each of those four with a glyph (#82) before its word and the other kinds words alone; dislodged uses `danger`; the one tag partial is the only writer of `.outcome-tag`; an implied hold carries a muted note |
| Changed marker | `.changed-marker` (partial `results/_changed_marker`, its only writer; sentence by `changed_marker_sentence`) | #47 (built) | A small label in the body face on `ice-pale`, no glyph and no colour of its own (`text` on `ice-pale` is a documented pair): above the results of a phase revealed again ("The host reopened this phase at 8:47 PM UTC and revealed it again at 8:52 PM UTC. 2 results changed."), and the word "Changed" in the tags of each row whose outcome differs from the results the reopening replaced |
| Timeline | `.timeline` (partial `histories/_timeline`, its only writer) | #50 (built) | The revealed phases, newest first, as the list's box: each item is one 44-pixel link row ("Spring 1901 · Movement", "revealed", the time) to that phase's results, with the phase's event log under it; the log is not boxed a second time |
| Event log | `.event-log` (`__row`; partial `histories/_event_log`, its only writer; one template per kind in `histories/entries/`) | #50 (built) | What was done to a phase, oldest first: a power's badge or none, the words and the time, never an order, a count or a token. A row is a `.list__row` that wraps, so a long line never scrolls sideways; a link in it ("Results it replaced") is 44 pixels tall; the host's list of what a removed phase held nests inside a row. Uses `text`, `text-muted` and `border` on `surface`, all documented pairs |
| Supply-center table | `.sc-table` (partial `shared/_standings`, its only writer) | #50 (built) | The final standings of a game that has ended: a captioned table of power, supply centers and units, most centers first, figures aligned and the last column at the end; a power with nothing left reads "Out". Rules in `border` on `page`, text in `text`, both documented pairs |
| Result group | `.result-group` (`--reading`; partials `results/_group`, and `results/_section` for the heading, banners, groups and the list of earlier results) | #25 (built) | Grouped by power; the host's reading variant has larger type, and groups holding a dislodged unit come first |
| Adjustment counter | `.adjust-count` (`__kind`, `__chosen`; helper `adjust_count`, partial `seat_orders/_adjust_count`, its only writer) | #46 (built) | A block of body text, not a control: "Build 2" or "Disband 1", then "n chosen"; no mono face and no color of its own; a count of zero draws nothing; not a live region, because the page reloads on each pick |
| Segmented toggle | `.segmented` (partial `shared/_segmented`) | #27 (built) | Army or fleet, spring or fall; a radio group drawn as joined buttons, the selected option in `primary` with `on-primary`; the radios stay real, clipped to a pixel, and the label is the 44-pixel target |
| Game card | `.game-card` (partial `home/_game_card`, helper `game_started`; `.game-cards`, the list that holds the cards) | #28 (built), #121, #181 | Name or start date, phase header, your power: one link to a game on the home page, titled with the game's name or, with none, the date it started (a named card also says when it started), with "You host this game" for a host. The home page draws two such lists, "Your games" and "Claim your games" (#181). The card in the second one is the claim variant: no power, and a line that says "Claim it to keep hosting it." |
| Prose | `.prose` | #51 (built) | Running text with a line of about 65 characters and one spacing step between blocks; the About page's sentences and notices |
| Key-value list | `.key-value` | #51 (built) | A `dl` of ruled rows with the term in muted small text above the value; values break long words; the build rows, the operator's contact, the license map and the admin's lists of invitations, hosts and games. Links in it are 44 pixels tall. No mono face |
| Footer | `.app-footer` (partial `shared/_footer`) | #51 (built) | After `main`, before `.app-actions`, on every page: one 44-pixel link, "About this instance", to `/about`. No setting hides it |
| Board check | `.board-check` (partial `board_flags/_check`; the flag form is `board_flags/_form`; helper `BoardCheckHelper`) | #49 (built) | The seat page's section "Check the board", a `details` whose summary holds the heading (at least `--tap-min` tall, keeping the browser's marker), drawn open when there is a flag or a board change to see: a sentence with the counts, the power's units as `.unit-row.unit-row--static` rows (the unit icon, the place in full with its abbreviation, the coast, "dislodged" in a retreat phase), its supply centers with `supply_center_icon`, then the flag form (an optional one-line note and "This doesn't match the table") or the flag's state as an `info` banner: open, ended by a board edit, or dismissed. Built from `.list`, `.unit-row`, `.field`, `.control`, `.button` and `.banner`; beyond `.unit-row--static` its own rules are the summary's height and the heading set inline in it |
| Unit row, not a link | `.unit-row--static` | #49 (built) | A `.unit-row` that opens nothing: the same icon, body and spacing, with no chevron. Used by the board check's list |
| Drift flag | `.drift-flag` (partial `board_flags/_drift_flag`, its only writer) | #49 (built) | The block for one open flag, drawn on the host page and on the reveal screen (partial `board_flags/_flag_warning`, #171): a `warning` banner that names the power and the time, the player's note when there is one, a muted line that says what ends the flag, and two controls, both drawn as buttons ("Edit the board" is a link, "Dismiss" a button). Built from `.stack`, `.banner` and `.button`; no rule of its own |

### 1.0 screens

| Component | Class | Built by |
|---|---|---|
| "Check your email" page | `.notice-page` (forms use `.field` and `.button`) | #42 (built) |
| Empty state | `.empty-state` | #43 (built) |
| Callout | `.callout` (partial `seats/_callout`, its only writer; chosen by `callout_state`) | #44 (built) |
| Turn block | `.turn-block` (partial `shared/_turn_block`, its only writer) | #379 (built): what is asked of the viewer now, on the `ice-pale` ground of the host section, with a heading, one or two sentences and at most one button; shown on `/styleguide` |
| Board map | `.board-map`; `.board-map-link` (partial `shared/_map_link`) | #381 (built) |
| The board in words | `.board-words` (partial `board_maps/_words`) | #381 (built) |

**Board map (#381).** `.board-map` is the image, as wide as its column. `.board-map-link` is the secondary button that opens it, on the order screen and on the seat page of an over game, with space below it because the order screen's list gives itself none above. `.board-words` is a closed `details` whose summary is a full tap target; inside, each power's badge, its units as `.unit-row.unit-row--static` rows and its supply centers in a sentence. The image and the words are on `/styleguide`.

**Callout (#44).** A block on the `ice-pale` ground with the page's spacing, a heading, one or two sentences and at most one control, in `.stack`. It is the claim offer on a seat page, in five states: the offer for a signed-in guest (it names the account's own email; the button "Claim this seat") and for a signed-out one (a secondary button, "Sign in to claim this seat"), the seat held by this account, the seat an account holds (never a name), and an account that already holds another seat in the game (a link to the account page). It sits after the board check and before the host section, never in `.app-actions`. Text on `ice-pale` is a documented pair. It writes no banner. Shown on `/styleguide` in all five states.

### Glyphs (#82)

Fourteen small interface drawings, copied unchanged from Tabler Icons (MIT, © 2020-2026 Paweł Kuna), release `v3.53.0`, the `icons/outline/` folder, into `web/app/assets/images/glyphs/`. The folder holds the license text (`LICENSE`) and a record of each file's source path and SHA-256 (`SOURCE.txt`); a spec fails if a file differs from its record. No gem, package or font is added. The game's own icons (army, fleet, supply center, power badge) are original and are never taken from a set: `unit_icon` and `supply_center_icon` still draw those.

| Name | Tabler file | Used for |
|---|---|---|
| `succeeded` | `check.svg` | Outcome tag "Succeeded" |
| `bounced` | `arrow-bounce.svg` | Outcome tag "Bounced" |
| `cut` | `scissors.svg` | Outcome tag "Support cut" |
| `dislodged` | `door-exit.svg` | Outcome tag "Dislodged" |
| `submitted` | `circle-check.svg` | Seat state "Submitted" |
| `not_submitted` | `circle-dashed.svg` | Seat state "Not submitted" |
| `absent` | `user-off.svg` | Seat state "Absent" (#48; drawn by `shared/_seat_status` and the style guide, and by no other file) |
| `info` | `info-circle.svg` | Info banner |
| `warning` | `alert-triangle.svg` | Warning banner |
| `error` | `alert-octagon.svg` | Danger banner |
| `back` | `arrow-left.svg` | Chrome (not used by a screen yet) |
| `chevron` | `chevron-right.svg` | Chrome (the unit row's chevron is still drawn by CSS) |
| `host` | `crown.svg` | Chrome (not used by a screen yet) |
| `history` | `history.svg` | Chrome (not used by a screen yet) |

The seat state "Nothing to do" (#46) is a word with no glyph: this set stays at fourteen (a new drawing needs a root pull request), and the state is told apart by its word alone.

```ruby
glyph(name, decorative: true, label: nil)
```

- `glyph` inlines the drawing (no `url(`, no `<img>`, no `id`, no text) as an `svg` with the classes `glyph` and `glyph--<name>` (underscores become hyphens). The files are read once, when the helper loads.
- The name is a symbol or a string. An unknown name raises `ArgumentError`; nothing falls back to a blank or default glyph.
- Decorative (the default) renders `aria-hidden="true"`: the glyph sits beside its word. `decorative: false` needs a non-blank `label:` and renders `role="img"` with it; a `label:` on a decorative glyph raises `ArgumentError`.
- **Where each is drawn:** the outcome tag (`results/_outcome_tag`, for the four kinds above; the other eight kinds stay words alone), the seat state (`shared/_seat_status`, inside `.seat-status__state`, with `absent` drawn only there and in the style guide) and the banner (`shared/_banner`, by kind; any other kind raises). The glyph comes first, directly before the word with no whitespace between, so a tag, a state or a banner has exactly the text it had without it. The gap is the glyph's own margin.
- **Size and colour.** A glyph is `1em` square and takes the colour of its text through `currentColor`, so it is as visible as that text and needs no contrast pair of its own. One rule in `components.css` (about 180 bytes) does this.
- **Meaning never rests on colour (decision 45).** A glyph never stands without its word. Within a family the silhouettes differ: a tick, a spring, scissors and a door; a ticked circle, a dashed circle and a struck person; a circle, a triangle and an octagon.
- **Standing alone.** No glyph does in this release. When one does (an icon-only "back" or "history" control), the control carries the name, with a visible label or its own `aria-label`, and the glyph inside stays decorative. `decorative: false` with a `label:` is for a drawing that is itself the only content and sits in no labelled control.
- **Secrecy.** A glyph is chosen by the same value its word is chosen by (the kind, or the submitted flag), so it shows nothing the word did not. The live seat-status message may carry exactly the glyph for its word in each state span, and nothing else besides the word.
- **Changing a drawing.** Copy another file from the same release (or deliberately move to a later one), update `SOURCE.txt`, the table above, `web/NOTICE` and, in a root pull request, the root `NOTICE`. Never edit a copy.

### Map-only icons (not drawn yet)

Home-center marker, stand-off markers, and move, support and convoy arrows.

## Brand icons and the manifest

The favicon, the app icons and the apple-touch icon in `web/public/` are byte-for-byte copies of the files in `assets/brand/rails/public/` (CC BY-SA 4.0, `assets/LICENSE`). They are never edited here: change the master in `assets/brand/masters/`, render it again, copy the file over, and `spec/assets/brand_icons_spec.rb` fails until the copy matches. The manifest (`app/views/pwa/manifest.json.erb`) restates `assets/brand/rails/manifest-icons.json`, and `spec/requests/manifest_spec.rb` compares them.

The manifest's `theme_color` and `background_color`, and the layout's `theme-color` meta, are Iron `#22262B`, the brand package's value (`--tb-iron`). It is the same Iron as `--color-text`, used here as the tint of the browser's toolbar, not as part of a page. `display` is `minimal-ui`, not `standalone`: a seat is held by a cookie, and an iOS home-screen app keeps its cookies apart from Safari, so the site does not ask to be one, and the layout has no `apple-mobile-web-app-capable` meta for the same reason. iOS 26 and later opens a home-screen icon as a web app anyway, in the `minimal-ui` display mode, unless "Open as Web App" is switched off when it is added, so a seat taken or a session started in Safari is not in that app. The pages say how to carry a seat across in the same words in every browser, not chosen by display mode (`docs/behavior/games-and-joining.md`, "The home page"). It was revisited when sign-in (#42) landed and is unchanged: guests keep playing without an account. There is no service worker.

**The files.** Exactly seven image files sit directly in `web/public/`, all unchanged copies from `assets/brand/rails/public/`: `favicon.ico` (16, 32 and 48 pixels), `icon.svg` (the favicon drawing), `icon.png` (512), `icon-192.png`, `icon-maskable-192.png`, `icon-maskable-512.png` and `apple-touch-icon.png` (180). They are served as static files from the site root with no fingerprint, and a spec fails on any other `.png`, `.svg` or `.ico` there. The app never reads `assets/brand/` at run time (it is outside the Docker build context). A PNG or ICO cannot carry a notice and the files must stay byte-identical, so the license notice is kept in `web/NOTICE` ("Artwork" names the seven files as unchanged copies under CC BY-SA 4.0), and the About page's license map already covers the artwork. A spec reads each PNG's width and height from its header and checks them against the sizes the manifest declares.

**The manifest.** `/manifest.json` is served by Rails' own PWA controller (named `pwa_manifest`, JSON format preset); `/manifest` with no extension is not routed (the framework's 404, never a 500). The service-worker route stays off on purpose, so `/service-worker` and `/service-worker.js` are 404 too. The controller does not inherit from the app's controller, so it reads and sets no cookie, and the route is classified in the secrecy table as showing nothing (the same for every viewer). Fields: `name` and `short_name` "Trucebearer" (11 characters fits under an icon); `id` `/` (a stable identity, so a later change of `start_url` does not make a second install); `description` "Enter your secret orders on your phone and have each turn adjudicated, around a physical board."; `start_url` `/` (the home page lists the player's saved games and offers resume; no tracking parameter); `scope` `/` (every page, `/games/...` and `/join/...` included, stays inside the installed window); `display` `minimal-ui`; `lang` `en`; `theme_color` and `background_color` Iron (the launch screen shows a maskable icon whose dark half is Iron, so the two read as one); and the four icons of `manifest-icons.json` (`/icon-192.png` and `/icon.png` for purpose `any`, `/icon-maskable-192.png` and `/icon-maskable-512.png` for `maskable`, whose artwork sits in the safe zone). No `orientation`, `categories`, `screenshots`, `shortcuts` or `related_applications`.

**The head.** The one layout that draws a page carries five tags: the `.ico` link first as the fallback, the SVG link second so browsers that read SVG favicons choose it, the 180-pixel apple-touch icon, the manifest link (written with the route helper), and `theme-color` with no `media` variants because the app is light only. The layout has no `apple-mobile-web-app-capable` meta: on iOS it makes a home-screen copy run standalone, with its own cookies, whatever the manifest says. `application-name` and `mobile-web-app-capable` stay (on Android the manifest's `display` decides, and an Android copy shares Chrome's cookies either way). The static error pages in `public/` (400, 404, 406, 422, 500) have their own `<head>` and carry the two favicon links only: they are not installable pages and carry their own colors.

**Caching.** Production serves `public/` with a one-year cache and these files are not fingerprinted, and browsers keep their own favicon and home-screen caches that no header controls, so a redrawn icon would reach browsers slowly. The mark is expected to change rarely; if it does, the new file ships under a new name with the head and manifest updated.
