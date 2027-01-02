# Trucebearer™

A mobile-first web app for a group playing the board game Diplomacy around a physical board. Each player enters secret orders on their own phone, the app adjudicates the turn and shows the results as text, and the game is saved so the group can pick up where it left off next time.

Status: in active development. The web app is deployed at play.trucebearer.app, and the rules engine is published as the `trucebearer-adjudicator` gem.

## What's here

| Folder | What it is |
|---|---|
| `adjudicator/` | `trucebearer-adjudicator`, the rules engine, as a plain Ruby gem |
| `web/` | The Rails app |
| `guide/` | How to Play with Trucebearer: a guide for players and hosts, with short phone clips |
| `mobile/` | The native app shells for iOS and Android, built with Hotwire Native |
| `site/` | The home page at `trucebearer.app`, a small Jekyll site |
| `docs/` | Architecture and repository layout |

The five folders above `docs/` are separate projects. The app depends on tagged releases of the gem, the guide films the app, the native shells show the app's pages, and the home page links to the app and the guide. See `docs/repository-layout.md`.

## License

Trucebearer is free software, and as much of it as possible is copyleft. Each folder carries its own `LICENSE`:

| Part | License |
|---|---|
| `web/` (the app) | AGPL-3.0-or-later, plus a requirement that modified versions say so in their interface (`web/NOTICE`) |
| `adjudicator/` (the gem) | AGPL-3.0-or-later |
| `mobile/` (the native app shells) | MPL-2.0 |
| `assets/` and `docs/` | CC BY-SA 4.0 |
| `guide/` | CC BY-SA 4.0 for the guide's text, page and clips; AGPL-3.0-or-later for its capture scripts in `guide/capture/` |
| `site/` | CC BY-SA 4.0 for the site's text, pages, artwork and data; AGPL-3.0-or-later for its scripts in `site/assets/js/`, `site/assets/css/demo.css` and its specs in `site/spec/` |

You may run Trucebearer under its name and logo, modified or not, commercially or not, as long as you disclose modifications and don't present yourself as the official project. See `TRADEMARKS.md`.

Contributions are welcome and need no paperwork; see `CONTRIBUTING.md`.

---

Trucebearer is an independent, unofficial companion for playing the board game Diplomacy. Diplomacy® is a registered trademark of Hasbro, Inc. Trucebearer is not affiliated with, sponsored or endorsed by Hasbro, Avalon Hill or Renegade Game Studios. Please support the game by buying a copy.
