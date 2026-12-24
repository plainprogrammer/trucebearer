# The Trucebearer site: instructions for agents

You are working on the home page at `trucebearer.app`: one page that says what Trucebearer is and sends a visitor to the app or the guide, and a page for missing addresses. It is built with Jekyll, a tool that turns templates and data files into plain HTML. Read the root `AGENTS.md` too; its shared rules apply here. Pick up Issues labeled `site`.

`docs/page.md` describes the page as it is and why. Read it before changing the page, and change it in the same pull request.

## What lives here

| Path | What it is |
|---|---|
| `index.html` | The home page's content. |
| `404.html` | The page a host shows for a missing address. |
| `_layouts/default.html` | The one layout: the head, the logo, the footer. Every page uses it. |
| `_includes/` | The logo, the table artwork, and the optional link button. |
| `_data/links.yml` | Every outbound address. The only file to edit when a link changes. |
| `assets/site.css` | The one stylesheet, with the light and dark colors. |
| `assets/brand/`, `icon.svg`, `favicon.ico`, `apple-touch-icon.png` | Exact copies of masters in the repository's `assets/`. |
| `assets/fonts/` | The Fraunces headline font and its license, `OFL.txt`. |
| `spec/` | The RSpec specs, which build the site and read the output. |
| `docs/page.md` | The system document for the page. |
| `_config.yml` | Jekyll's settings, including the list of files never published. |

## Never change another side

- Change files in `site/` only. Never change `web/`, `guide/`, `adjudicator/`, `mobile/` or `assets/`. If the site needs something from another side, open an Issue with that side's label and carry on.
- The artwork and icons are copies of masters in `assets/`. Never edit a copy. When a master changes, copy it again (`README.md`, "Refreshing a copy").

## Building and testing

- Run everything from `site/`: `bundle install` first, and again when `Gemfile.lock` changes, then `bundle exec rspec`. The specs build the site into a temporary folder for each data set and read the files.
- `bundle exec jekyll build` writes the site to `_site/`, and `bundle exec jekyll serve` previews it. `_site/` and `.jekyll-cache/` are ignored; never commit them.
- Test first. Keep the specs to the standard library and RSpec. They read HTML with regular expressions, so no HTML parser is needed.
- Jekyll with no theme and no plugins. The `Gemfile` holds `jekyll` and `rspec` and nothing else, and one `override` that leaves live reload's gems out of Jekyll (`README.md`, "Live reload"). Adding a dependency needs a reason in the pull request.

## Words

- "Trucebearer" is one word. No file, class, id, CSS name or data key contains or echoes "Diplomacy" or "Dip".
- "Diplomacy" may appear only in the page's description paragraph, to say what Trucebearer is for, and in the trademark disclaimer in the footer. It is never in a title, a heading, a button, an `alt`, an `aria-label` or a `meta` field. `spec/words_spec.rb` checks this.
- Never call Trucebearer "official", "licensed" or "authorized".
- Write every sentence from scratch. Never paste rulebook text, and use no artwork, board image or font from any edition of the game.

## Rules for the pages

- **A blank link renders nothing.** When an optional entry in `_data/links.yml` is blank, only spaces, or half-written, the page shows no button, no heading and no rule for it. Never show a disabled button, a placeholder or "coming soon".
- **Nothing runs and nothing leaves the site.** No `script` element, no `<style>` element, no `style` attribute, no cookie, and no font, image or stylesheet loaded from another host. A host can then apply a strict content security policy.
- **Colors live in the stylesheet.** Each piece's color comes from a class such as `power-england`, never from an attribute on the drawing.
- **Text sizes in `rem`,** with no root font size, so text follows the reader's own setting. Nothing animates.
- **A new file is published unless it is excluded.** Jekyll publishes every file it is not told to leave out. A file that is not for visitors goes in `exclude` in `_config.yml`. A file that is for visitors goes in the list in `spec/publishing_spec.rb`, which names exactly what the build publishes.

## License

Everything in `site/` is CC BY-SA 4.0 (`LICENSE`), including these documents and the configuration files, except:

- `spec/`, which is AGPL-3.0-or-later (`spec/LICENSE`), like the repository's other code.
- `assets/fonts/Fraunces.woff2`, which keeps the SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).

The Trucebearer mark and wordmark follow `TRADEMARKS.md` at the repository's root.
