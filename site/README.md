# The Trucebearer site

The home page at `trucebearer.app`. It says in one sentence what Trucebearer is and sends a visitor to the app or to the guide. It is built with Jekyll into a folder of plain files that any static host can serve. `docs/page.md` explains how the page is put together and why.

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
guide:
source: https://github.com/plainprogrammer/trucebearer
stores:
  app_store:
  google_play:
supporters: []
```

- `play` and `source` are always filled in. They are the "Play" button and the source link in the footer.
- `guide` is the "Read the guide" button.
- `stores.app_store` and `stores.google_play` are the "Download on the App Store" and "Get it on Google Play" buttons, under the heading "Get the app".
- `supporters` is a list. Each entry is one button under the heading "Support the project", with `name` as the button's words and `url` as its address:

  ```yaml
  supporters:
    - name: Sponsor on GitHub
      url: https://github.com/sponsors/example
  ```

A blank entry shows nothing. So does an entry of only spaces, or a supporter with a `name` and no `url` or a `url` and no `name`. When both stores are blank, the whole "Get the app" section is left out, heading and rule included. When no supporter is whole, the "Support the project" section is left out. Use whole `https://` addresses; a spec checks the shipped file for them.

## Refreshing a copy

The logo, the icons and the link-preview image are exact copies of masters in the repository's `assets/`. The three piece drawings in `_includes/table.html` use the same path data as their masters. When a master changes, `bundle exec rspec` fails until the copy is refreshed.

| Copy in `site/` | Master |
|---|---|
| `assets/brand/mark-tile.svg` | `assets/brand/masters/mark-tile.svg` |
| `assets/brand/wordmark.svg` | `assets/brand/masters/wordmark.svg` |
| `assets/brand/wordmark-on-dark.svg` | `assets/brand/masters/wordmark-on-dark.svg` |
| `assets/brand/og-image-1200x630.png` | `assets/brand/social/og-image-1200x630.png` |
| `icon.svg`, `favicon.ico`, `apple-touch-icon.png` | the same names in `assets/brand/rails/public/` |
| `piece-army`, `piece-fleet`, `piece-supply-center` in `_includes/table.html` | `assets/icons/army.svg`, `fleet.svg`, `supply-center.svg` |

For a file, copy the master over the copy, for example from `site/`:

```sh
cp ../assets/brand/masters/mark-tile.svg assets/brand/mark-tile.svg
```

For a piece drawing, copy each `d`, `fill` and `fill-rule` value from the master's paths into the matching `symbol`, in the same order. Keep `fill="currentColor"` where the master has it: that is how the stylesheet colors each piece.

The map's shapes and unit positions in `assets/data/map.js` come from `assets/map/classic-realistic.svg` and `classic-realistic.anchors.json`. When either changes, write the file again from `site/`:

```sh
ruby <<'RUBY'
require "json"
    svg = File.read("../assets/map/classic-realistic.svg")
    anchors = JSON.parse(File.read("../assets/map/classic-realistic.anchors.json"))["areas"]
    value = ->(tag, name) { tag[/\s#{name}="([^"]*)"/, 1] }
    areas = svg.scan(/<path\s[^>]*data-area="[^>]*>/m).reject { |t| t.include?("data-province=") }
    areas.map! { |t| [value[t, "data-area"], t[/map-area--(.)/, 1], value[t, "d"]].to_json }
    File.write("assets/data/map.js", <<~JS)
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

## The font

The headline is set in Fraunces SemiBold, served from this site as `assets/fonts/Fraunces.woff2`. It is the file `fonts/webfonts/Fraunces72pt-SemiBold.woff2` from the Fraunces project (github.com/undercasetype/Fraunces), taken with `OFL.txt` from the `master` branch at commit `7ccdec31c6028118dce3e47fe864e3744460371d`. It is 41,620 bytes and has not been subset or changed. It keeps the SIL Open Font License 1.1, in `assets/fonts/OFL.txt`.

## Hosting

- Run `bundle exec rspec` in `site/` and see it pass before publishing. Nothing stops a blank `play` or `source` from building, so the specs are what guard the links file.
- Run `bundle exec jekyll build` in `site/`. The folder `site/_site/` is then the whole site.
- Publish `site/_site/` at the root of `trucebearer.app`. The pages link to their files from the root of the domain, so the site does not work from a subfolder.
- Serve `404.html` for any address that does not exist. Most static hosts do this when the file is present.
- The site needs no server code, no database and no cookies. It loads nothing from another host and runs no scripts, so the host may send a strict content security policy.

## License

The site's pages, artwork copies, stylesheet, configuration and these documents are under CC BY-SA 4.0 (`LICENSE`). The specs in `spec/` are under AGPL-3.0-or-later (`spec/LICENSE`). The Fraunces font keeps the SIL Open Font License 1.1 (`assets/fonts/OFL.txt`). The Trucebearer mark and wordmark come from `assets/brand/`, and their use follows `TRADEMARKS.md`.
