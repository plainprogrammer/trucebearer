# Trucebearer web app: instructions for agents

You are working on the Rails app that hosts and players use at the table. Read the root `AGENTS.md` too; its shared rules apply here.

Don't keep a `.ruby-version` or a `.github/` in this folder. The root `.ruby-version` applies, and GitHub reads workflows only from the root `.github/` (root CI is its own Issue). If a generator creates either one, delete it. Don't move it. Files here copy the version by hand: `ARG RUBY_VERSION` in `Dockerfile`, the `ruby` line in `Gemfile`, which Dependabot resolves for, and the commented `RUBY_VERSION` example in `config/deploy.yml`. Move them together and run `bundle lock` in the same commit.

## Stack

- Rails 8.1 with Turbo and Stimulus.
- No build step: Propshaft, import maps, plain modern CSS. No Node, no Tailwind.
- SQLite with Solid Queue, Solid Cache and Solid Cable. Live updates are Turbo Streams over Solid Cable.
- Deployed with Kamal to a single server. Self-hosters run the same Docker image, so all configuration comes from environment variables. The Docker build context is this folder.
- Sign-in uses passkeys, with an emailed sign-in link as the fallback. No passwords are stored.

## Testing

- RSpec, test first. Plain Ruby and request specs cover everything that doesn't need a browser.
- **System specs live in `spec/system/`** and run Capybara with headless Chrome (`type: :system`). Layout and in-browser behavior are tested there: tap-target sizes, sideways scroll, the sticky action area, focus. Don't test these in request specs, which can't see geometry.
- `spec/support/system.rb` sets up the driver. Wrap a page check in `with_viewport(width)` to lay it out at a real phone width: a desktop Chrome window can't be narrower than about 500 pixels, so the helper emulates the viewport instead of resizing the window. Read sizes in the page with `getBoundingClientRect` through `evaluate_script`.
- System specs need Chrome installed. Selenium Manager finds the driver; don't add a driver gem. `bundle exec rspec` runs them with the rest, and so does the `Web specs` CI job.
- **Pull request media.** Any pull request that changes a screen or an interaction shows it: phone-width screenshots, and for an interaction a short GIF (a few seconds, a handful of frames, under about 2 MB) with its MP4. Capture them from a system spec tagged `media: true` with the `media` helper (`spec/support/media.rb`; copy `spec/system/pr_media_example_spec.rb`), then run `bin/pr-media --only <your media spec> <pull request number>` once the draft pull request exists. It publishes to `pr-media/<number>/` on the orphan `pr-media` branch and prints the Markdown for the description. Never commit media to `main` or a feature branch. Capture is off unless `MEDIA=1`, so it never slows CI. `web/README.md`, "Pull request media", has the details.
- The checks that need a real iPhone (pinch zoom, safe-area insets, the iOS toolbar, `:active` on touch) stay manual. See Issue #71.

## Documents and specs

- YARD documents the rules engine, the models and the access concerns (`.yardopts`, `bin/yard`, `docs/README.md`, "API reference"). It is a development-only dependency, and generated output (`doc/`, `.yardoc/`) is never committed. Every public method of `RulesEngine` carries `@param`, `@return` and `@raise` (a spec enforces it), and every public object of those files has a docstring; add tags to other public methods where they help. No controller or view needs it. Never name a gem class in a tag (the boundary spec fails on one).

- The system documents in `docs/` describe the app as it is now: `docs/behavior/` for what the app does (one file for each area), `docs/gem-boundary.md` for how it uses the adjudicator, and `docs/design-system.md` for tokens and components. `docs/README.md` is the index. Read the document for an area before you change it.
- A feature's spec and plan are working documents. While the feature is built they live in a `specs/` folder in `docs/`, named for the Issue (root `AGENTS.md`, "Specs"). **The pull request that ships the feature folds the spec's lasting rules into the matching behavior document and deletes the spec and its plan.** A rule is written once, as a present-tense fact with its reason where the reason isn't obvious. A document holds no changelog rows, review rounds or build history.
- A code comment or a test description gives the reason itself, or points at a document and a heading in one line, for example `(docs/behavior/access.md, "Seat claims")`. Never cite a spec number, or a decision or acceptance-criterion number of one. `spec/docs/doc_pointers_spec.rb` checks that every pointer leads to a real heading, so a heading that a pointer names is not renamed without updating the pointer.
- The specs written before 1.0 were folded into these documents by Issue #182 and are in git history (`docs/repository-layout.md`, "Specs and system documents"). `spec/docs/retired_specs_spec.rb` fails on any reference to a retired spec outside a spec folder.

## Ready for Hotwire Native

Native apps come later through Hotwire Native, so build for it from the start:

- Every screen is a normal Turbo Drive page with a meaningful URL.
- Modals, sheets and tab-like sections are built so a path configuration can route them later.
- A page that is a single form or a confirmation needs a pattern in `config/native/path-configuration.v1.json` and a line in `spec/support/native_pages.rb`: the suite fails a new GET route that is not classified, and a sheet with no rule (`docs/behavior/native-shells.md`, "Keeping the rules in step with the routes"). Classifying a modal-style page as a push is the one mistake no check catches.
- Nothing depends on a browser feature a web view lacks, unless it degrades cleanly.
- Keep Stimulus controllers small. Anything that would become a native bridge component (QR scanning, sharing a join link, haptics) goes behind its own controller.

## The adjudicator gem

- The app depends on `trucebearer-adjudicator` at a **git tag** (`adjudicator-vX.Y.Z`) of this repository, using Bundler's `glob:` option to find the gemspec in `adjudicator/`. Never point the Gemfile at the local `../adjudicator` folder.
- Never edit `adjudicator/`. If the app needs something the gem doesn't do, open an Issue with the "Adjudicator request" template. Give example input and the expected output as plain data, then carry on with other work.
- Upgrading the pinned version is its own pull request. Read the gem's `CHANGELOG.md` and any open "Interface change" Issues first.
- The gem's public interface is described in `adjudicator/docs/interface.md`. Use nothing beyond it.
- Every call to the gem goes through `RulesEngine` (`app/models/rules_engine.rb`), the only file that requires it or names its constants; `spec/models/rules_engine_boundary_spec.rb` fails if any other code does. Stored columns use `RulesObjectType`.
- Store positions, orders, check results and adjudication results as the gem's hash form (`to_h`), saved as JSON, and load them back into gem objects with `from_h`, so any phase can be replayed. The hash form carries a `format` version. The map is queried, never stored. The contract is `adjudicator/docs/interface.md`.

## Releases

- A release is the git tag `web-vX.Y.Z`; the tag is the version, and there is no version file. Pushing it makes `.github/workflows/web-image.yml` publish `ghcr.io/plainprogrammer/trucebearer:X.Y.Z`, and Kamal deploys that image with `--skip-push --version=X.Y.Z`. `web/README.md`, "Releasing", has the steps.
- Record each change under "Unreleased" in `CHANGELOG.md` in the pull request that makes it. Don't write a version heading by hand.
- A Dependabot pull request opens with no entry. Whoever merges it adds one, and only when it changes a gem the production image installs, since the entry is what says a deploy is waiting. The image leaves out the `development` group alone (`Dockerfile`), so test gems and gems pulled in by other gems count; `BUNDLE_WITHOUT=development bundle list` lists them. An update to `development` gems only gets none. Dependabot never moves the gem pin; that upgrade stays its own pull request (above). `docs/repository-layout.md` (at the root), "Dependency updates", has the rest.
- `bin/release` makes the release commit and tag. Run it only with `--dry-run`: the maintainer releases, from a clean checkout of `main`. Never create or push a tag, never run `kamal deploy`.
- `config/deploy.yml` holds placeholder server values (`192.168.0.1`); the maintainer keeps the real address and ssh user as uncommitted edits. Never commit a real address, and leave the `servers` and `ssh` lines as they are. Registry credentials come from `KAMAL_REGISTRY_USERNAME` and `KAMAL_REGISTRY_PASSWORD` through `.kamal/secrets`, never a value in a file.

## Scope for phase one

In scope: secret order entry on phones, adjudication through the gem, text-only results, a reference map of the board that is only looked at (`docs/behavior/board.md`, "The board map"), host controls, an optional shared display, an optional phase clock, saved games that resume across sessions, and guest seats joined by QR code that can be claimed with an account.

Not yet, and don't build towards these: virtual or mixed-mode play, a map that is played on (orders drawn on it or given by tapping it), in-app chat, matchmaking or ratings, tournament tools, computer players.

## Words on screen

- Never paste rulebook text into help screens or anywhere else. Write explanations from scratch and cite rule sections by number.
- "Diplomacy" may appear only in plain body text, to describe what the app is for. It is never the largest or most prominent word on a page. Never use words like "official", "licensed" or "authorized".
- No logos, artwork, board images or fonts from any edition of the game.
- Pick up Issues labeled `web`.
