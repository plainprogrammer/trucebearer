# The Trucebearer site: instructions for agents

You are working on the site at `trucebearer.app`: the home page, which says what Trucebearer is and sends a visitor to the app; the privacy policy and the terms of service; and a page for missing addresses. It is built with Jekyll, a tool that turns templates and data files into plain HTML. Read the root `AGENTS.md` too; its shared rules apply here. Pick up Issues labeled `site`.

`docs/page.md` describes the pages as they are and why. Read it before changing one, and change it in the same pull request.

## What lives here

| Path | What it is |
|---|---|
| `index.html` | The home page's content. |
| `privacy.html`, `terms.html` | The policies. Their words need approval. |
| `404.html` | The page a host shows for a missing address. |
| `_layouts/` | `default.html` is the head and the footer, for every page. `titled.html` adds the dark title band of the policies and the 404 page. |
| `_includes/` | The logo, the footer, and the optional link button. |
| `_data/links.yml` | Every outbound address. The only place a page takes one from. `spec/links_spec.rb` lists the ones shown. |
| `_data/policies.yml` | The policies' effective date, one value for both. Set when publishing (`docs/publishing.md`). |
| `assets/css/` | `base.css` for every page, one sheet each for the home page, the titled pages, the 404 page and the demo, and one for the home page without JavaScript. |
| `assets/data/` | The map's shapes, the recorded game, and the pieces with the powers' colors. Data only. |
| `assets/js/` | The scripts that draw the map and the demo, and the one that plays them. |
| `assets/brand/`, `icon.svg`, `favicon.ico`, `apple-touch-icon.png` | Exact copies of masters in the repository's `assets/`. |
| `assets/fonts/` | The two fonts, each with its license text. |
| `spec/` | The RSpec specs, which build the site and read the output. |
| `docs/page.md` | The system document for the pages. |
| `docs/publishing.md` | The steps for publishing the site. |
| `_config.yml` | Jekyll's settings, including the list of files never published. |

## Never change another side

- Change files in `site/` only. Never change `web/`, `guide/`, `adjudicator/`, `mobile/` or `assets/`. If the site needs something from another side, open an Issue with that side's label and carry on.
- The artwork, the icons, the map's shapes and the piece drawings are copies of masters in `assets/`. Never edit a copy. When a master changes, refresh it (`README.md`, "Refreshing a copy").
- The demo's app screens are copied by hand from `web/`. Nothing keeps them in step (`docs/page.md`, "The demo").

## Building and testing

- Run everything from `site/`: `bundle install` first, and again when `Gemfile.lock` changes, then `bundle exec rspec`. The specs build the site into a temporary folder for each data set and read the files.
- `bundle exec jekyll build` writes the site to `_site/`, and `bundle exec jekyll serve` previews it. `_site/` and `.jekyll-cache/` are ignored; never commit them.
- Look at a changed page in a browser, at a phone's width and a desktop's, with JavaScript on and off and with reduced motion. The specs read files and can't see a picture.
- Test first. Keep the specs to the standard library and RSpec. They read HTML with regular expressions, so no HTML parser is needed.
- Jekyll with no theme and no plugins. The `Gemfile` holds `jekyll` and `rspec` and nothing else, and one `override` that leaves live reload's gems out of Jekyll (`README.md`, "Live reload"). Adding a dependency needs a reason in the pull request.

## Words

- "Trucebearer" is one word. No file, class, id, CSS name or data key contains or echoes "Diplomacy" or "Dip".
- "Diplomacy" may appear only in the home page's description paragraph, to say what Trucebearer is for, in the policies' sentences, and in the trademark disclaimer in the footer. It is never in a title, a heading, a button, an `alt`, an `aria-label` or a `meta` field. `spec/words_spec.rb` checks this.
- Never change a word of a policy without a sentence the maintainer approved. Then put its new checksum in `spec/policies_spec.rb`, in the same commit.
- Never say that people played the game on the map. AI agents did.
- Never call Trucebearer "official", "licensed" or "authorized".
- Write every sentence from scratch. Never paste rulebook text, and use no artwork, board image or font from any edition of the game.

## Rules for the pages

- **A blank link renders nothing.** When an optional entry in `_data/links.yml` is blank, only spaces, or half-written, the page shows nothing for it. Never show a disabled button, a placeholder or "coming soon".
- **No inline code.** No `<style>` element, `style` attribute, inline script or event handler in a page, and no `style` attribute in markup that a script writes. Use a class, or set `element.style` from the script. A host can then send a strict content security policy.
- **Nothing leaves the site.** No cookie, no stored state, and no script, font, image or stylesheet from another host.
- **Words and links never need a script.** The home page must read well without JavaScript, and nothing may move by itself when the reader asks for reduced motion.
- **Colors live in the stylesheets,** except the map's and the pieces', which their scripts draw. The powers' colors are in `assets/data/pieces.js`. Text on its ground is 4.5 to 1 or better; add a new pairing to `spec/stylesheet_spec.rb`.
- **Text sizes in `rem`,** with no root font size, so text follows the reader's own setting. The demo's picture, which is scaled as one, is the exception.
- **Each thing is written once.** An address, a color, a map shape or a piece drawing has one place. Keep data out of files that hold code.
- **A new file is published unless it is excluded.** Jekyll publishes every file it is not told to leave out. A file that is not for visitors goes in `exclude` in `_config.yml`. A file that is for visitors goes in the list in `spec/publishing_spec.rb`, which names exactly what the build publishes.

## License

Everything in `site/` is CC BY-SA 4.0 (`LICENSE`), including these documents and the configuration files, except:

- `spec/`, which is AGPL-3.0-or-later (`spec/LICENSE`), like the repository's other code.
- the scripts in `assets/js/` and the stylesheet `assets/css/demo.css`, which are AGPL-3.0-or-later (`assets/js/LICENSE.txt`), because the demo's screens and styles are made from `web/`. A new script starts with the same two lines as the others, and a new stylesheet or data file with its one.
- the fonts in `assets/fonts/`, which keep the SIL Open Font License 1.1 (`OFL.txt` for Fraunces, `OFL-IBM-Plex-Mono.txt` for IBM Plex Mono).
- the five interface glyphs in `assets/js/demo-screens.js`, which are from Tabler Icons and keep the MIT License (`assets/js/TABLER-LICENSE.txt`).

The Trucebearer mark and wordmark follow `TRADEMARKS.md` at the repository's root.
