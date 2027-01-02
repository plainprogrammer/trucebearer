# Trucebearer: instructions for agents

Trucebearer is a mobile-first web app that helps a group around a physical board enter secret orders on their phones and have each turn adjudicated. This repository holds five separate projects that share only a name: the gem, the app, a guide to playing with the app, the native app shells, and the project's home page. All but the native shells also share a Ruby version.

| Folder | What it is | Its instructions |
|---|---|---|
| `adjudicator/` | The `trucebearer-adjudicator` gem: the rules engine, in plain Ruby | `adjudicator/AGENTS.md` |
| `web/` | The Rails app that players and hosts use | `web/AGENTS.md` |
| `guide/` | "How to Play with Trucebearer": the player and host guide, its filmed clips, and the scripts that film the app | `guide/AGENTS.md` |
| `mobile/` | The native app shells, built with Hotwire Native: iOS first, Android next. They show the app's pages and add native navigation | `mobile/AGENTS.md` (arrives with the first mobile pull request, #213) |
| `site/` | The home page at `trucebearer.app` and its privacy policy and terms of service, built with Jekyll. It invites a group to the table and links to the app and the guide | `site/AGENTS.md` |

## Work on one side only

- Start every task inside `adjudicator/`, `web/`, `guide/`, `mobile/` or `site/` and read that folder's `AGENTS.md` before doing anything else.
- Never change files in the other side's folder. If you need something from the other side, open an Issue with the matching template in `.github/ISSUE_TEMPLATE/` and carry on with what you can do.
- A pull request touches one side only. Changes to root files (this file, `docs/`, `.github/`, license files) go in their own pull request.
- The app depends on a tagged release of the gem, never on the gem's working copy. The guide films the app through the app's own test harness and never changes `web/`. The native shells show the app's pages as they are served and never change `web/` either. The home page links to the app and the guide by address, copies its artwork from `assets/`, and never changes another side. See `docs/repository-layout.md`.

## Choosing an Issue

- Work only on Issues labeled for your side: `adjudicator`, `web`, `guide`, `mobile` or `site`. Root files are labeled `repo`.
- Take an Issue only when every Issue listed under its "Needs" heading, and in GitHub's "blocked by" list, is closed.
- Never work on `decision` Issues. People settle those in planning.
- Leave `blocked` Issues alone until the release they wait for exists.
- Start with the lowest-numbered ready Issue in the current milestone.

## Specs

- A feature Issue gets a written spec before any plan or code. Chores, releases and `decision` Issues don't. Work from their "Done when" list instead.
- A spec and its plan are working documents, not permanent ones. While a feature is built they live on the side they describe, in `adjudicator/docs/specs/`, `web/docs/specs/`, `mobile/docs/specs/` or `site/docs/specs/`, in the one-side pull request that builds the feature.
- Name each spec folder after its Issue: the Issue number padded to three digits, then a short slug. For example, Issue 21 becomes `web/docs/specs/021-create-game-join-qr/`.
- **The pull request that ships the feature retires its spec.** It folds the spec's lasting rules into that side's system documents (`web/docs/`, `adjudicator/docs/`, `mobile/docs/` or `site/docs/`; a decision more than one side relies on goes to `docs/architecture.md`) and deletes the spec and its plan. No spec folder outlives the pull request that ships its feature. Git history and the merged pull request keep the record (`docs/repository-layout.md`, "Specs and system documents").
- System documents state the current behavior once, as present-tense facts, each with its reason where the reason isn't obvious. They hold no changelog rows, review rounds or build history, and never say what an earlier version did. Code comments and tests point at the document and section, or give the reason itself. Never cite a spec number.
- `docs/architecture.md` stays the single record of decisions. A spec that would contradict it raises an Issue first.

## Shared rules

- **Ruby** is pinned in the root `.ruby-version` for every side that runs Ruby. Don't add a `.ruby-version` inside any folder. The upgrade policy is in `docs/architecture.md`.
- **Test first**, with each side's own test framework: RSpec on the Ruby sides, and Swift Testing and XCUITest in `mobile/ios/`.
- **The name.** "Trucebearer" is always one word. Never give anything (a class, a file, a branch, a gem, a label) a name that contains or echoes "Diplomacy" or "Dip".
- **No copied rules text.** Never paste text from the game's rulebook or from the DATC (Diplomacy Adjudicator Test Cases) document into code, comments, tests, fixtures or docs. Explain things in your own words and cite the section number. One exception: the repository holds a single unmodified reference copy of the DATC v3.4, at `adjudicator/docs/reference/datc-v3.4.html`. It is for reading only. Quotes from it stay forbidden everywhere else, including code, comments, tests, fixtures and docs, and no other copy of the DATC may be added.
- **No copied code.** Other open-source engines may be read as references only. Don't copy or translate their code.
- **License.** Each folder has its own `LICENSE`: `web/` and `adjudicator/` are AGPL-3.0-or-later (the web app with an additional term in `web/NOTICE`), `assets/`, `docs/`, `guide/` and `site/` are CC BY-SA 4.0 (the scripts in `guide/capture/`, the site's scripts in `site/assets/js/`, its `site/assets/css/demo.css` and the specs in `site/spec/` are AGPL-3.0-or-later), and `mobile/` is MPL-2.0, which sits better with app-store rules than the AGPL. See `NOTICE` for the map, including the one file inside `adjudicator/` that keeps its author's license. Use of the name and logo follows `TRADEMARKS.md`.
- **Fewest moving parts.** Prefer the Ruby standard library and Rails defaults, and in `mobile/` the platform's own frameworks and tools. Adding a dependency needs a reason in the pull request.

## Where decisions live

- `docs/architecture.md`: the technical decisions the sides build on, the boundary between the gem and the app, the boundary between the app and the native shells, and the public addresses.
- `docs/repository-layout.md`: how this repository is organized and how work moves between the sides.

If something you find contradicts a decision there, say so in the Issue or pull request. Don't quietly work around it.
