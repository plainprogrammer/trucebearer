# The Trucebearer guide: instructions for agents

You are working on "How to Play with Trucebearer": one scrolling page, a chapter for each thing a player or a host does, each with a short phone clip filmed from the real app. Read the root `AGENTS.md` too; its shared rules apply here. Pick up Issues labeled `guide`.

## What lives here

| Path | What it is |
|---|---|
| `index.html` | The guide's page. It plays the clips from `video/` by relative path. |
| `storyboard.md` | The chapter plan and the decisions behind it. Change it with the page. |
| `video/` | The finished clips (`NN-name.mp4`) and their posters (`.jpg`), in Git LFS. |
| `capture/` | The scripts that film the app (AGPL-3.0-or-later, its own `LICENSE`). |
| `raw/` | Captured stills and timelines. Ignored; `capture/bin/film` rebuilds it. |

Everything here except `capture/` is CC BY-SA 4.0 (`LICENSE`).

## The app is filmed, never changed

- Never change `web/`. The scene specs in `capture/scenes/` run from `web/` with its `bundle exec rspec`, load its `rails_helper` and use its test helpers, as a reader. If an app change breaks a scene, fix the scene here. If the guide needs something from the app, open an Issue labeled `web` and carry on.
- Film only demo data: the game "Friday Night", hosted by England, accounts at `example.org`, and the demo address `play.example.org` that the camera writes over the test server's address before each still.
- A scene drives the app the way a person does: through links and buttons, with the app's own words. Set up state the person wouldn't film (other seats' orders, a fixture position) through the models.

## Filming

- `capture/bin/film` films every scene, builds the montage and composes every clip into `video/`. `capture/bin/film -e "<scene name>"` films only matching scenes and recomposes the rest from the stills already captured. `README.md` has the setup.
- When the app's screens change, film the whole set again, so every clip shows the same version of the app.
- Keep a clip short: about 6 to 25 seconds, a still for each step, a tap ring where each tap lands, and a caption under the phone. A clip should stay under about 2 MB.
- Captions and the page's steps name the app's own buttons and headings, as the app spells them.

## Words

- Write every sentence from scratch. Never paste rulebook text, and cite rule sections by number when a rule needs naming.
- "Diplomacy" may appear only in plain body text, to say what the app is for. It is never in a heading, a caption or the title. Never use words like "official", "licensed" or "authorized".
- No logos, artwork, board images or fonts from any edition of the game. The Trucebearer mark and the Fraunces face come from `assets/brand/`, under its license.
- Write for people at the table: short sentences, the buttons they will tap, what happens next.

## The page

- One self-contained HTML file: no build step, no framework. Fonts come from Google Fonts with system fallbacks; everything else is inline.
- It works at phone width, in light and dark, and with reduced motion (no autoplay then). Clips play muted when they scroll into view and pause when they leave.
- Publishing isn't settled. The maintainer reviews the page as a private artifact built from `index.html` and `video/`.
