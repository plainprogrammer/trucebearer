# The Trucebearer site

The site at `trucebearer.app`: the home page, the privacy policy, the terms of service and a page for missing addresses. It is built with Jekyll into a folder of plain files that any static host can serve. `docs/page.md` explains how the pages are put together and why.

## Working on it

You need the Ruby version named in the repository's root `.ruby-version`, and Bundler. Run every command from `site/`. Run `bundle install` before the others, and again after `Gemfile.lock` changes: it fetches the Bundler version the lockfile names. An older Bundler cannot read the `Gemfile`.

| Task | Command |
|---|---|
| Install Jekyll and RSpec | `bundle install` |
| Build the site into `_site/` | `bundle exec jekyll build` |
| Preview it at `http://127.0.0.1:4000` | `bundle exec jekyll serve` |
| Run the specs | `bundle exec rspec` |

The preview rebuilds when a file changes, except `_config.yml`: restart it after editing that. The specs build the site in a temporary folder, so they never touch `_site/`.

## Live reload

The preview does not reload the browser. Refresh the page by hand after a change. `bundle exec jekyll serve --livereload` stops with `cannot load such file -- em-websocket`.

The `override` line in the `Gemfile` leaves `em-websocket` out of Jekyll, which loads it only for `--livereload`. It needs `eventmachine`, whose latest release, 1.2.7, does not compile on Ruby 4.1, the Ruby the project runs (the repository's root `.ruby-version`). The fix is in `eventmachine`'s source and waits for a release ([eventmachine#1032](https://github.com/eventmachine/eventmachine/issues/1032)).

To get live reload back once an `eventmachine` release builds on 4.1, remove the `override` line, run `bundle lock`, and delete `spec/dependencies_spec.rb` and this section. Also take out what else speaks of the override: the sentence about an older Bundler under "Working on it", and the `override` clause in `AGENTS.md`.

## Filling in a link

Every outbound address is in `_data/links.yml`. Filling one in is a one-line change.

```yaml
play: https://play.trucebearer.app
guide: https://guide.trucebearer.app
source: https://github.com/plainprogrammer/trucebearer
contact: james@thomps.onl
stores:
  app_store:
  google_play:
supporters: []
```

- `play`, `source` and `contact` are always filled in. They are the "Play Now" button, the source link in the footer, and the email address in the policies.
- `guide` is the "Read the guide" button.
- `stores.app_store` and `stores.google_play` are the "Download on the App Store" and "Get it on Google Play" buttons.
- `supporters` is a list. Each entry is one button, with `name` as the button's words and `url` as its address:

  ```yaml
  supporters:
    - name: Sponsor on GitHub
      url: https://github.com/sponsors/example
  ```

A blank entry shows nothing. So does an entry of only spaces, or a supporter with a `name` and no `url` or a `url` and no `name`. The buttons stand under "Play Now" in the order above. Use whole `https://` addresses; a spec checks the shipped file for them.

## Refreshing a copy

The logo, the icons and the link-preview image are exact copies of masters in the repository's `assets/`. The map's shapes and the two piece drawings are taken from masters there too. When a master changes, `bundle exec rspec` fails until the copy is refreshed.

| Copy in `site/` | Master |
|---|---|
| `assets/brand/mark-tile.svg` | `assets/brand/masters/mark-tile.svg` |
| `assets/brand/wordmark-on-dark.svg` | `assets/brand/masters/wordmark-on-dark.svg` |
| `assets/brand/og-image-1200x630.png` | `assets/brand/social/og-image-1200x630.png` |
| `icon.svg`, `favicon.ico`, `apple-touch-icon.png` | the same names in `assets/brand/rails/public/` |
| The map's shapes and unit positions, in `assets/data/map.js` | `classic-realistic.svg` and `classic-realistic.anchors.json` in `assets/map/` |
| The army and fleet drawings, in `assets/data/pieces.js` | `assets/icons/army.svg`, `fleet.svg` |

For a file, copy the master over the copy, for example from `site/`:

```sh
cp ../assets/brand/masters/mark-tile.svg assets/brand/mark-tile.svg
```

For a piece drawing, copy the `d` of the master's first path, which has `fill="currentColor"`, into `body`, and its white paths into `marks`, in the same order and without their `fill`.

For the map, write `assets/data/map.js` again from `site/`:

```sh
ruby <<'RUBY'
require "json"
svg = File.read("../assets/map/classic-realistic.svg")
anchors = JSON.parse(File.read("../assets/map/classic-realistic.anchors.json"))["areas"]
value = ->(tag, name) { tag[/\s#{name}="([^"]*)"/, 1] }
areas = svg.scan(/<path\s[^>]*data-area="[^>]*>/m).reject { |t| t.include?("data-province=") }
areas.map! { |t| [value[t, "data-area"], t[/map-area--(.)/, 1], value[t, "d"]].to_json }
File.write("assets/data/map.js", <<~JS)
  // SPDX-License-Identifier: CC-BY-SA-4.0
  // The map's shapes, and where a unit stands in each area. From assets/map/classic-realistic.svg and its anchors.
  // An area is its id, its kind (s sea, l land, i impassable) and its shape.
  window.TBMapData = {
  "positions": #{anchors.transform_values { |a| a["unit"] }.to_json},
  "neutral": #{value[svg[/<path\s[^>]*class="map-neutral"[^>]*>/m], "d"].to_json},
  "areas": [
  #{areas.join(",\n")}
  ]};
JS
RUBY
```

The powers' colors in `assets/data/pieces.js` are the app's (`web/docs/design-system.md`). `assets/css/demo.css` has them too. `spec/data_spec.rb` holds the seven values, and a spec compares the two files.

## The fonts

Both are served from this site, unchanged, and keep the SIL Open Font License 1.1. `spec/head_and_footer_spec.rb` holds the checksum of each file. To take a newer release, replace the file and its license text, then the checksums and this section.

- **Fraunces SemiBold,** for headings: `assets/fonts/Fraunces.woff2`, with `OFL.txt`. It is the file `fonts/webfonts/Fraunces72pt-SemiBold.woff2` from the Fraunces project (github.com/undercasetype/Fraunces), taken from the `master` branch at commit `7ccdec31c6028118dce3e47fe864e3744460371d`.
- **IBM Plex Mono Medium,** inside the demo, where the app uses it: `assets/fonts/IBMPlexMono-Medium-Latin1.woff2`, with `OFL-IBM-Plex-Mono.txt`. It is the Latin file of that name from the npm package `@ibm/plex-mono`, release 2.5.0.

## Where the rest comes from

| Piece | Source | How it changes |
|---|---|---|
| The recorded game, `assets/data/game.js` | The seven-agent playtest of 2026-12-24, Spring 1901 to Fall 1904: every order and result from the app's database. AI agents played it. It holds no names. CC BY-SA 4.0 | It doesn't. The records it was made from are not in the repository |
| Five glyphs in `assets/js/demo-screens.js` | The outline icons of Tabler Icons, release v3.53.0. MIT License, `assets/js/TABLER-LICENSE.txt` | By hand |
| The demo's app screens and the `.tb` rules in `assets/css/demo.css` | The views and stylesheets in `web/` | By hand, when the app's screens change (`docs/page.md`, "The demo") |

## Hosting

- Run `bundle exec rspec` in `site/` and see it pass before publishing. Nothing stops a blank `play`, `source` or `contact` from building, so the specs are what guard the links file.
- Run `bundle exec jekyll build` in `site/`. The folder `site/_site/` is then the whole site.
- Publish `site/_site/` at the root of `trucebearer.app`. The pages link to their files from the root of the domain, so the site does not work from a subfolder.
- Serve `404.html`, with the status 404, for any address that does not exist. Some hosts do this when the file is present. Cloudflare's Workers static assets do it only when `not_found_handling` is set to `"404-page"`. After publishing, open an address that does not exist and look.
- Serve `privacy.html` at `/privacy` and `terms.html` at `/terms`. The canonical links name those addresses. The pages themselves link to the names with `.html`, which work on any host.
- The site needs no server code, no database and no cookies, and it loads nothing from another host.
- The host may send a strict content security policy. Nothing in this folder sends one. Every page, and the whole demo, was played in Chrome under this one with nothing blocked:

  ```
  Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'
  ```

  A host that adds its own script to a page, as some analytics do, would need a looser one.

## License

The site's text, pages, artwork copies, map and game data, configuration and these documents are under CC BY-SA 4.0 (`LICENSE`), and so are its stylesheets but one. The scripts in `assets/js/` and the stylesheet `assets/css/demo.css` are under AGPL-3.0-or-later (`assets/js/LICENSE.txt`), because the demo's screens and styles are made from `web/`, which is under that license. So are the specs in `spec/` (`spec/LICENSE`). Each script, data file and `demo.css` names its license on its first line. The fonts keep the SIL Open Font License 1.1, and the five glyphs in the demo keep the MIT License. The Trucebearer mark and wordmark come from `assets/brand/`, and their use follows `TRADEMARKS.md`.
