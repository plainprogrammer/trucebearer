# Changelog

All notable changes to the Trucebearer web app are recorded here. Versions follow semantic versioning.
Releases are git tags named `web-vX.Y.Z`. Pushing a tag makes the "Web image" job publish `ghcr.io/plainprogrammer/trucebearer:X.Y.Z`, and the app is deployed from that image. `web/README.md`, "Releasing", has the steps. The version is the tag; there is no version file.

Until the first release the list below is everything the app does, written as the history of the work, one entry per piece. The adjudicator gem has its own `CHANGELOG.md`, and the version of it the app pins is named in each release.

## Unreleased

### Added

- Retreats, builds and disbands (#46, #135, #144). Players order retreats, builds and disbands on their phones, with the same pickers and unit rows as moves. The phase after each reveal comes from the rules engine: a retreat phase opens only when a unit was dislodged, an adjustment phase only when a power has builds or disbands to make, and supply centers change hands at the end of a fall without a hand edit. A seat with nothing to order is told so and shows "Nothing to do" in the status list, a third state read from the position alone. A solo victory ends the game with a "Game over" page that names the winner; final standings and ending a game are #50. `.adjust-count` shows how many builds or disbands are due and how many are chosen.
- Correcting a phase after the reveal (#47). The host can reopen the most recently revealed phase from the host page, behind a confirmation that says what will be discarded: the next phase is removed with its saved orders, and the reopening is recorded with the results it replaced. Every phone is told, the players and the host (by step-in) correct the orders, and the host reveals again; results revealed again say so and mark each result that changed with `.changed-marker`. It works for movement, retreat and adjustment phases and for the phase that ended the game. Only the latest revealed phase can be reopened, and a seat cannot reopen its own orders. A fix to the board alone stays with "Edit the board".
- Accounts and sign-in (#42). A person can make an account, with an email address and an optional name, and sign in with a passkey or with an emailed link and a typed code. No password is stored. The first emailed link or code makes the account; the account page adds or removes passkeys, sets the name, signs out and signs out of other devices; a lost passkey is recovered by email. Sessions last 30 days from last use. An instance with no mail server writes the link and code to its log, and `bin/rails sign_in:link EMAIL=...` prints a link. Mail and the passkey origin are set by `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM`, `TRUCEBEARER_SMTP_PORT`, `TRUCEBEARER_SMTP_USERNAME`, `TRUCEBEARER_SMTP_PASSWORD` and `TRUCEBEARER_PASSKEY_ORIGIN` (`web/README.md`, "Signing in"). Guest play and the host link are unchanged. Adds the `webauthn` gem.
- Pull request media (#162). `bin/pr-media` runs system specs tagged `media: true` with `MEDIA=1` to capture phone-width screenshots and ffmpeg-built GIF/MP4 clips, and publishes them to `pr-media/<number>/` on an orphan branch for the pull request description; normal runs and CI skip it.
- Absent players (#48). A power nobody holds shows "Absent" in the status list and "Absent: nobody holds it" on the reveal screen, and the host can step into it like any other seat, then hand it to a player later with Reissue. A power that sends nothing is in civil disorder: the rules' defaults apply to it, and the app says so.
- The game history and ending a game (#50). One history page for every seat and the host (`/games/:id/history`) lists every revealed phase, newest first, each linking to its results, with the event log under it: step-ins, seat reissues, board changes and reopenings, each with its time and never an order. A reopening's row links to the results it replaced, and the host also reads the open phase's events and what a removed phase held. The page brings the timeline (`.timeline`), the event log (`.event-log`) and the final standings table (`.sc-table`) to the style guide. The host can end a game by a draw the table agreed, from the host page behind a confirmation that gives the same count of saved orders as a reopening's; every phone is told, the game is over with no winner, and a game over, by a win or a draw, shows its final standings. Reopening the last phase withdraws a draw and the history keeps its row.

### Changed

- The results and the reveal read by phase type (#46). A dislodged unit is no longer "settled by hand": the host's banner says it retreats or disbands in the next phase, and retreat, build and disband rows have words of their own, with "Removed (no order given)" for a unit the engine disbanded. The reveal's confirmation says what happens to the unordered units of a movement, retreat or adjustment phase.
- The reveal page says "Until the next reveal, you can reopen this phase to correct it." instead of "This cannot be undone." (#47). A phone on the order screen of a phase that a reopening removed is sent to its seat page instead of a "We can't find that page" screen.
- The reveal screen and the results say what civil disorder did (#48). The reveal names each waiting power as "Not submitted" or "Absent: nobody holds it", and the results open a power's group with a short note on what the defaults did to it, or "Entered by the host." when the host ordered a power nobody held.
- The host page's History moved to the game history page (#50). The host page has a "Game history" link in its place, and the reveals, step-ins, reissues, board changes and reopenings it listed are rows of that page, for the host and, once their phase is revealed, for every seat.

### Fixed

## 0.1.0 (2026-11-30)

### Added

- The release process (#54). `bin/release` moves the Unreleased entries below under a dated version, commits `Release web-vX.Y.Z` and creates the annotated tag, and never pushes (`--dry-run` shows the plan first). `config/deploy.yml` now pulls the published image by version instead of building on the deploy machine: `bin/kamal deploy --skip-push --version=X.Y.Z`, with the registry login read from the deploy machine's environment.
- The base: a Rails 8.1 app with Turbo and Stimulus, no build step, SQLite with Solid Queue, Solid Cache and Solid Cable, and a mobile-first stylesheet with a cold-war look, a base page layout and a styleguide page in development (#20, #81). The `Dockerfile` builds the image Kamal and the self-hosters run.
- The adjudicator boundary (#19). Every call to the rules engine goes through `RulesEngine`, positions, orders and results are stored as the gem's hash form so any phase can be replayed, and a spec fails when other code names the gem. The app pins `trucebearer-adjudicator` at the tag `adjudicator-v0.3.0` (#29, #45).
- Creating and joining a game (#21). A host creates a game with the playtest passphrase, gets a host link, and shares a QR code and a join code; players claim a seat on their phones as guests. Host and seat links carry a secret token. The host can reissue a seat's link and close the game. A game can carry a name (#121).
- The phase lifecycle (#22). A game has an open phase that stays open until the host reveals it. Nobody, the host included, sees another seat's orders before the reveal; the reveal adjudicates the phase through the gem, stores the result and opens the next phase, and a double tap or a second tab never adjudicates twice.
- Order entry (#23). Each player enters secret orders on their own phone with pickers that offer only legal choices, so a whole power can be ordered in about a minute. The draft of one order is kept in the page address, so a dropped connection loses at most the order being made.
- Live status (#24, #105). The seat page and the host's controls show which powers have submitted and update on every phone over Action Cable; a phone that wakes or reconnects is caught up.
- Revealing results (#25). The host reveals the orders and results of a phase to every phone at once, as text, and every open page switches to the results without a tap.
- Step-in (#26, #104, #112). The host can enter orders for another seat, the seat's owner is told when and by whom, and the host page keeps one History of reveals, step-ins and reissued links.
- The position editor (#27). The host fixes the board by hand: adds, moves and removes units, sets who owns a supply center, and sets the season and year, with every change checked against the map.
- Coming back to a game (#28). The home page lists the games a phone belongs to and opens each one's current phase, so a game resumes in a later session.
- The "About this instance" page (#51), linked from every page: the source link AGPL section 13 asks for, the version and commit of the build when it says it is a published release, the operator's contact, and the operator's description of any modifications (`TRUCEBEARER_MODIFICATIONS`, `TRUCEBEARER_MODIFIED_ON`, `TRUCEBEARER_OPERATOR_CONTACT`, `TRUCEBEARER_SOURCE_URL`).
- The brand icons and the web app manifest (#52), and the interface's glyphs as inline icons (#82).
- Self-hosting on a home lab (#30). A Kamal deploy to one VM behind a Cloudflare tunnel, with the tunnel's client as a Kamal accessory, the host name and live-update origins taken from the deploy machine's environment, and the databases on a Docker volume. `web/README.md` has the steps.

### Changed

- The Docker image carries the label `service="web"`, which Kamal checks on every image it pulls instead of builds (#54).
