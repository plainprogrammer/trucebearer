# Architecture

The technical decisions the sides of the repository build on. If new evidence suggests one of them is wrong, raise it in an Issue rather than working around it.

## Stack

| Area | Decision |
|---|---|
| Language | Ruby 4.1, pinned in the root `.ruby-version` |
| App framework | Rails 8.1 with Turbo and Stimulus, built ready for a Hotwire Native wrapper |
| Native shells | Hotwire Native, in `mobile/`: iOS in Swift first, Android in Kotlin next. See "The boundary between the app and the native shells" |
| Front end | No build step: Propshaft, import maps, plain modern CSS |
| Database | SQLite, with Solid Queue, Solid Cache and Solid Cable |
| Live updates | Turbo Streams over Solid Cable |
| Deployment | Kamal to a single server; self-hosters run the same Docker image |
| Sign-in | Passkeys on the `webauthn` gem, with an emailed sign-in link as fallback; no passwords stored. Arrives in 1.0 (see "Targets" and "Accounts and sign-in") |
| Testing | RSpec on the Ruby sides; Swift Testing and XCUITest for the iOS shell |
| License | AGPL-3.0-or-later for the app (with a section 7(c) disclosure term) and the gem; MPL-2.0 for the native shells in `mobile/`; CC BY-SA 4.0 for assets and docs. See `NOTICE` |

### Ruby upgrades

Stay on the newest stable patch release of the current 4.x minor version. When a new minor version comes out, move to it within three months.

- **The published gem also supports every minor version from 4.0, the gemspec's minimum, that Ruby still supports**, because `trucebearer-adjudicator` may be used outside this project. CI runs the gem's specs on 4.0 too, until Ruby ends support for it.
- **`main` runs weekly against the next Ruby**, Ruby's nightly build, so what the next upgrade breaks is known before the upgrade is due.

## Targets

| Target | What it covers |
|---|---|
| **Playtest** | Movement phases played at a real table and adjudicated by the gem. In the playtest the host made retreats and builds by hand in a position editor. Since [#46](https://github.com/plainprogrammer/trucebearer/issues/46) (gem 0.3.0) the app plays them, and the editor is for corrections |
| **1.0** | Whole games, every phase adjudicated, run privately by a group, with accounts |

Neither target includes the phase clock, the shared display or backups. Also out of scope for now: virtual or mixed-mode play, any rendered map, in-app chat, matchmaking or ratings, tournament tools and computer players.

## Hosting

- **The public addresses.** `trucebearer.app` is the home page, the static site in `site/`. `play.trucebearer.app` is the hosted instance of the app. `guide.trucebearer.app` is the guide, the page in `guide/`. The home page links to the other two and shares nothing else with them: no session, no cookie and no code. The native shells open `play.trucebearer.app` ("The boundary between the app and the native shells"). The bullets below are about the app's instance.
- The instance runs on a VM in a home lab and is deployed with Kamal, from the published image `ghcr.io/plainprogrammer/trucebearer` by version (`bin/kamal deploy --skip-push --version=X.Y.Z`). Nothing is built on the deploy machine. `docs/repository-layout.md` describes the release and the image job.
- The registry login, `KAMAL_REGISTRY_USERNAME` and `KAMAL_REGISTRY_PASSWORD`, is a deploy-machine setting that Kamal reads through `.kamal/secrets`. It is not an app setting, and the app never sees it.
- A Cloudflare tunnel sits in front of it and terminates TLS. So Rails sets `config.assume_ssl = true`, and kamal-proxy runs with `ssl: false`.
- The allowed Action Cable origins (`TRUCEBEARER_CABLE_ORIGINS`) and the passkey origin come from environment variables, not from code.
- The app's own settings come from these environment variables, besides the standard Rails and Kamal ones. `web/README.md` has the details of each:
  - `TRUCEBEARER_PASSPHRASE`: a secret, and optional since [#43](https://github.com/plainprogrammer/trucebearer/issues/43) (decided 30 November 2026). When it is set, creating a game requires it as well as a signed-in account. When it is unset or blank, any signed-in account can create a game. Joining and playing are unaffected.
  - `TRUCEBEARER_CABLE_ORIGINS`: not a secret. When it is unset, Rails allows live-update sockets only from the app's own address.
  - `TRUCEBEARER_TIME_ZONE`: not a secret. When it is unset or unknown, step-in notices use UTC.
  - `TRUCEBEARER_HOST`: not a secret. Required for a Kamal deploy: Kamal reads it when it renders `web/config/deploy.yml`, and a deploy fails when it is unset or blank. When the app runs without it, Rails allows any host. It is also what the emailed sign-in link is built from, never the request. `web/README.md` has the details.
  - `TRUCEBEARER_SMTP_ADDRESS`: not a secret, optional. The host name of the mail server. Mail is on only when this, `TRUCEBEARER_MAIL_FROM` and `TRUCEBEARER_HOST` are all set and not blank.
  - `TRUCEBEARER_MAIL_FROM`: not a secret, optional. The From address of the sign-in email.
  - `TRUCEBEARER_SMTP_PORT`: not a secret, optional. The mail server's port. It is 587 (STARTTLS) when unset, and 465 uses implicit TLS.
  - `TRUCEBEARER_SMTP_USERNAME`: not a secret, optional. Left out for a server that needs none.
  - `TRUCEBEARER_SMTP_PASSWORD`: a secret, optional. Left out for a server that needs none.
  - `TRUCEBEARER_PASSKEY_ORIGIN`: not a secret, optional. The one origin passkeys are made and checked for, such as `https://play.example.org`. A scheme and a host, no path and no trailing slash, or the app stops at start. When it is unset, it is `https://` plus `TRUCEBEARER_HOST`, and with neither set it is the address the page was served from, which leaves the check to the browser alone. Choose it once: changing it makes every existing passkey unusable, but the emailed link still signs people in.
  - `TRUCEBEARER_MODIFICATIONS`: not a secret, optional. One line of plain text saying how this instance differs from the published program. Setting it makes the About page say the instance is modified.
  - `TRUCEBEARER_MODIFIED_ON`: not a secret, optional. The date of the most recent modification, `YYYY-MM-DD`.
  - `TRUCEBEARER_OPERATOR_CONTACT`: not a secret, optional. How to reach the operator, as plain text. The About page shows it whether or not the instance is modified.
  - `TRUCEBEARER_SOURCE_URL`: not a secret, optional for an instance with no modifications, where the About page offers the project's repository instead. An `http` or `https` address where the instance's own source is offered. An operator who modified the program must set it: without it the page says the operator has not said where the source is, and never offers the project's repository as theirs.
- Two build arguments, `TRUCEBEARER_VERSION` and `TRUCEBEARER_COMMIT`, are set when the image is built, not by the operator's deploy settings. `web/Dockerfile` copies them into the image, and `.github/workflows/web-image.yml` passes them when it builds the image for a release tag: the version without the `web-v` prefix (for example `0.3.1`) and the full 40-character SHA of the tagged commit. When both are well-formed, the About page says the build claims to be that published release and links the tag and the commit. Otherwise it claims no published version and shows neither value. The values prove nothing, because whoever builds or runs the image can set any value.
- The instance can be reached from the internet. Joining a game and every host action must stay safe when strangers find the URL.
- Email delivery is optional. Without a mail server, the app writes sign-in links and codes to its log, so the log holds secrets (see "Accounts and sign-in").

## The adjudicator

- Written in Ruby, test-first, as the gem `trucebearer-adjudicator` (module `Trucebearer::Adjudicator`) in `adjudicator/`.
- Classic map only at first, loaded from a data file, so variants remain possible without a rewrite.
- The current rulebook is the baseline, and the DATC decides edge cases. Every choice is recorded in `adjudicator/docs/ruleset.md`.
- DATC scenarios are encoded as original, data-driven specs. The repository keeps one unmodified reference copy of the DATC v3.4 at `adjudicator/docs/reference/datc-v3.4.html`, for reading only, so the section numbers can be checked. Nothing is quoted from it anywhere else, and no other copy is added.
- The algorithm follows Kruijswijk's "The Math of Adjudication" (proposed).
- Orders are checked as they are entered, so the gem offers checking of a single order separately from adjudication (proposed).

### Releases

| Version | Adds |
|---|---|
| 0.1.0 | The classic map, the value objects, checking a single order, and listing a unit's legal orders |
| 0.2.0 | Movement adjudication, convoys included |
| 0.3.0 | Retreats, adjustments, working out the next phase, the solo victory, and convoy paradoxes |

The playtest needs 0.2.0. 1.0 needs 0.3.0.

The name `trucebearer-adjudicator` is final (decided 30 November 2026), and every release from 0.3.1 on is published to RubyGems for other users. The app still pins the gem by git tag. `docs/repository-layout.md` gives the reasons and the steps.

## The boundary between the gem and the app

The gem knows maps as data, powers, provinces, coasts, units, order types, checking a single order against a position, adjudication of a full set of orders for a phase, retreat options, adjustment counts, the change of supply-center ownership after a fall (`TA.capture_centers`), working out the next phase (`TA.next_phase`), the solo victory (the number of supply centers that wins alone comes from the map data), and the resulting position. (`TA` is short for `Trucebearer::Adjudicator`, as in `adjudicator/docs/interface.md`.)

The gem does not know games, seats, accounts, hosts, clocks, persistence, HTTP, or display. It reports a solo victory but does not end a game, and a draw, a year limit and the elimination of a power are not its rules.

Everything that crosses the boundary is an immutable value object built on Ruby's `Data`, except read-only queries such as the map, which have no hash form. What the app stores or replays (positions, orders, check results, adjudication results and next-phase results) has a documented hash form, reached through `to_h` and rebuilt through `from_h`, and that hash form carries a `format` version. The app stores the hash form as JSON, so any phase can be replayed from what was saved. Objects that only appear nested inside a stored object have a hash form too, but no `format` of their own. The contract is written down in `adjudicator/docs/interface.md`.

## The boundary between the app and the native shells

Decided 2 December 2026 ([#212](https://github.com/plainprogrammer/trucebearer/issues/212), [#213](https://github.com/plainprogrammer/trucebearer/issues/213), [#216](https://github.com/plainprogrammer/trucebearer/issues/216)). The association between a shell and an instance was decided 4 December 2026 ([#217](https://github.com/plainprogrammer/trucebearer/issues/217)).

- **Thin shells.** A shell adds native navigation and nothing else. Every screen is a page the app serves, and a shell never hides or replaces what a page shows. A feature is built in the app, not in a shell.
- **Any instance, any release.** A shell opens `https://play.trucebearer.app` unless the person gives it another host, so it meets self-hosted instances at every release. A shell therefore never needs a particular web release to work: anything it would like from the app is optional, and it has a built-in fallback.
- **What a shell relies on from the app.** Three things, which the app keeps stable:
  - Every screen is a Turbo Drive page with a meaningful URL and a title, as `web/AGENTS.md`, "Ready for Hotwire Native", requires.
  - `GET /up` answers 200 with no session when the app is running. A shell requests it before saving a host the person typed.
  - A shell marks its requests with Hotwire Native's user agent, which the app may use to tell a shell from a browser.
- **Navigation rules.** Which pages push and which open as sheets is decided by a path configuration. Each shell bundles one, `mobile/path-configuration.json`, and an instance serves its own at `GET /native/path-configuration/v1.json`, with no session. The served copy is the preferred source, because it changes with a web release instead of an app release and describes the pages of the release that serves it. The bundled copy is the fallback, and a shell never needs the served one: an instance without the address answers 404, and a fetch that fails means the same. A path the rules do not know pushes, so an older or newer web release never breaks a shell.
- **A served address keeps answering.** `v1` in the address is the version of the document's shape, not of the web release or of the rules in it. A shell in a person's hand cannot be upgraded by a deploy and asks only for the version it was built for, so an address that has answered keeps answering in its own shape, and a new shape is served at a new address. Retiring an address is a decision recorded here. `web/docs/behavior/native-shells.md` has the details.
- **Association with an instance.** A phone lets an app use a site's passkeys, and open the site's links, only when the app declares the site's domain and the site names the app in a file it serves. An instance names the app it vouches for in an optional setting, `TRUCEBEARER_IOS_APP_ID` for the iOS shell ([#242](https://github.com/plainprogrammer/trucebearer/issues/242)). When the setting is set, the instance serves the association file under `/.well-known/`, with no session. When it is unset, that address answers 404 and nothing else changes, so a shell never needs the file. The hosted instance names the Trucebearer app, and the shell declares `play.trucebearer.app` and no other domain, so the association holds for the hosted instance alone ([#243](https://github.com/plainprogrammer/trucebearer/issues/243)). No team ID is committed: the shell's entitlement holds only the domain, and the team ID lives in the instance's setting.
- **What the association does.** Two things. Passkeys work inside the shell ("Accounts and sign-in"). And every link to the instance opens the app when it is installed, which is how the emailed sign-in link signs in the app and how a scanned join QR seats a person in it. The file covers every page, not a list of them, so a new kind of link needs no change to it. A shell keeps its session and its seats apart from the phone's browser, so a link signs in or seats whichever of the two opens it; a person who wants the browser still has the typed code there.
- **A link for another server.** A link to the hosted instance opens the app even when the person has chosen another server. The shell then hands the link to the phone's browser and changes nothing, because a tapped link must never switch the saved server.
- **A shell someone else builds.** A self-hoster who builds and signs their own copy of a shell, with their own domain declared in it, can name that app in their instance's setting and get the same two things. `web/README.md` says what the setting does. The project does not support such builds.
- **Both shells.** The Android shell follows the same policy. Its association file, its setting and its own check on a phone are settled when it is built ([#214](https://github.com/plainprogrammer/trucebearer/issues/214)).
- **Confirmed on a phone.** The association needs a paid Apple developer team, which the project does not have yet, so it has been tried on no phone. It is checked on an iPhone against the hosted instance before the app is distributed ([#244](https://github.com/plainprogrammer/trucebearer/issues/244)).
- **Not part of a release.** The shells run on a simulator and a development phone. They are in no version of the app, and they are not distributed through the stores.

## Accounts and sign-in

Decided 30 November 2026 ([#32](https://github.com/plainprogrammer/trucebearer/issues/32)). Accounts arrive in 1.0. Since [#43](https://github.com/plainprogrammer/trucebearer/issues/43) the playtest's host link is retired.

- **The account.** An account is an email address, an optional display name and its passkeys. One page, `/sign-in`, signs in, and it makes the account at the first emailed link or code. The link opens a confirmation page, and only its button spends the link, because mail scanners open links before the person does. A session lasts 30 days from last use. Hosting a game needs an account ([#43](https://github.com/plainprogrammer/trucebearer/issues/43)); joining and playing never do. `web/README.md`, "Signing in", has the details.
- **Passkeys.** The one new dependency is the `webauthn` gem. Rails has no passkeys of its own yet, and the gem does the security-critical part of the protocol. The app writes the rest: credential storage, the two ceremonies (registering and signing in) and a small Stimulus controller. On the browser side there is no JavaScript library: the browsers' own passkey JSON helpers are loaded through import maps. All passkey code stays in one model and one concern, so a later move to Rails' own passkeys (rails/rails#57100) is a contained change.
- **Emailed link.** The fallback when a person has no passkey on the device. The link comes from `generates_token_for`, lasts 15 minutes and works once; the app stores a digest of each link it issues. The email also carries a short code that can be typed instead. Requests for a link are rate-limited per IP address and per email address.
- **No mail server.** A self-hoster can run without email. The app then writes the link and code to its log, and a rake task prints a sign-in link for an address. A second task, `games:assign`, sets a game's host account; it is how the maintainer attaches a game whose host lost its link, or recovers from a lost account. `web/README.md` documents all three. Once someone has a passkey, email is not needed.
- **Native shells.** The 1.0 release is the web app; the shells have started in `mobile/` and are in no release yet. Decided 4 December 2026 ([#217](https://github.com/plainprogrammer/trucebearer/issues/217)): passkeys work inside a shell on the hosted instance. A web view hands passkeys only to a site its app is associated with, so the app offers passkeys to a shell only when the instance names an app ("The boundary between the app and the native shells", "Association with an instance"). On any other instance a shell sees the emailed code and one sentence saying that passkeys work in the browser on this server, in place of buttons that would fail ([#242](https://github.com/plainprogrammer/trucebearer/issues/242)). The typed code keeps sign-in possible in a shell on any instance. If the check on a phone ([#244](https://github.com/plainprogrammer/trucebearer/issues/244)) shows that a passkey still fails in the web view with the association in place, passkeys are worth one exception to "Thin shells": the shell presents the system's passkey prompt itself. A new decision Issue settles how the page and the shell talk before any of that is built.
- **No admin role.** There is no separate admin in 1.0. The host of the first game signs up like anyone else.
- **Creating a game.** The host of a game is the signed-in account that created it. The host link, the host token and the host cookie grant no host right. The instance passphrase stays in 1.0 as an optional setting ([#43](https://github.com/plainprogrammer/trucebearer/issues/43), decided 30 November 2026); the rule is under `TRUCEBEARER_PASSPHRASE` in "Hosting". A signed-in host finds their games under "Your games" on the home page.
- **Claiming a playtest game.** A game created before [#43](https://github.com/plainprogrammer/trucebearer/issues/43) has no host account. Its old host link, or the old host cookie still in the host's browser, lets a signed-in account claim it once. The claim attaches the game to that account and retires the link. A host who is not signed in is sent to sign in and then back to the claim page.
- **Claiming a guest seat** ([#44](https://github.com/plainprogrammer/trucebearer/issues/44)). A guest can claim their seat with an account, so the seat opens on any device where that account signs in. An account holds at most one seat in a game. The seat's cookie keeps working on the phone that joined. A host reissue of the seat ends the claim, and the player can release it from their account page. Joining and playing still need no account.

## Game rules in the app

- **Host access.** In the playtest each game had a secret host link, and creating a game required the instance passphrase. Since [#43](https://github.com/plainprogrammer/trucebearer/issues/43) the host is a signed-in account, the host link only lets an account claim a playtest game once, and the passphrase is optional (see "Accounts and sign-in" and "Hosting").
- **Guest seats.** A guest seat is held by a random token in a signed cookie, and the server stores only a digest of it. The host can reissue a seat's token and close joining. A guest can claim the seat with an account so that it follows them to other devices, and a reissue ends that claim (see "Accounts and sign-in", "Claiming a guest seat"). The join code is six characters, uses no characters that look alike, and is rate-limited.
- **Order secrecy.** No one sees an order before the reveal, and that includes the host. The host can step in for another seat, or for a power nobody holds, after a prominent confirmation. The step-in is recorded, the seat's owner is told, and the game history keeps it.
- **Phase lifecycle.** A phase stays open until the host reveals it, or a draw removes it. Submitting doesn't lock anything: if a seat edits its orders after submitting, it goes back to "not submitted". Revealing locks the phase, adjudicates it and shows the results on every phone at the same time. The host can undo the latest reveal (see "Reopening a revealed phase").
- **Ending a game** ([#50](https://github.com/plainprogrammer/trucebearer/issues/50), `web/docs/behavior/phase-lifecycle.md`, "Ending a game"). A game ends when it has no open phase, and there are two ways to get there. A solo victory ends it at a reveal: the app detects it from the gem and opens no next phase. A draw is the host's call, declared after the latest revealed phase once the table has agreed in person, behind a confirmation that warns what the open phase holds. It is refused when the game is over, when nothing has been revealed yet, and while the open phase is itself a reopened one. Declaring it removes the open phase and its saved orders and announces the end on every phone. The gem neither reports nor ends a draw. Once a game has ended, the seat page, the host page and the history show the final standings, the centers and units of each power. An open game has none.
- **Order entry.** Players pick orders from lists rather than typing them, choosing the unit first, and only legal orders are offered. A unit without an order holds.
- **Reopening a revealed phase** (decided 30 November 2026, [#33](https://github.com/plainprogrammer/trucebearer/issues/33)). The host can reopen the most recently revealed phase, and only that one, because reopening an earlier one would undo every phase after it. Reopening undoes the reveal: the next phase, if there is one, is removed, with any orders already saved in it (after a warning), the seats can edit this phase's orders again, and the host reveals again. It is for the host only, behind a confirmation, and announced on every phone as step-ins are; a seat cannot reopen its own orders. The game history records it and keeps the replaced results, and results revealed again carry the changed marker (#47). A fix to the board alone stays with the position editor on the open phase (#27).
- **Reopening an ended game** (#50). Reopening the latest revealed phase also takes back the way a game ended: it withdraws a draw and undoes a solo victory, and the game goes on from that phase. The phase a draw removed does not come back. The history keeps both: for a solo victory the phase's reveal stays, with the reopening row after it, and a withdrawn draw stays under its phase, marked as withdrawn.
- **Game history** (#50, `web/docs/behavior/results-and-history.md`, "Game history"). Every seat and the host can read it, each phase only after its reveal. Step-ins, reissues, board changes, reopenings, draws and drift flags appear in it as who and when, never as orders, and each revealed phase links to its results. What a phase removed by a reopening or a draw held is shown to the host only, because that phase was never revealed; a seat sees only that it was removed. The host alone also reads the events of the open phase, which hold no order. A reopening row links to the results it replaced once the phase is revealed again.
- **Absent powers** (decided 30 November 2026, [#34](https://github.com/plainprogrammer/trucebearer/issues/34)). Civil disorder follows the rules' defaults: an absent power's units hold, an unordered dislodged unit is disbanded, an unordered build is not made, and missing disbands are chosen by the gem (`adjudicator/docs/ruleset.md`, 4.E.3 and 4.D.8). The app says so plainly on the reveal screen and in the results, in every phase type. Step-in extends to a power nobody holds, recorded and announced as usual, and after the reveal such orders show to the table as entered by the host. A stand-in player needs no new code: the host reissues the seat to the stand-in, and back when the player returns. There is no civil-disorder switch per power.
- **Board drift** (decided 30 November 2026, [#35](https://github.com/plainprogrammer/trucebearer/issues/35)). Each seat page lists that power's units and supply centers as the app holds them for the open phase, so every player can check their own pieces against the table. The board is public, so this shows nothing secret. A "This doesn't match the table" flag is one tap from the seat page, with an optional one-line note, and the host page shows a banner naming the power, with the note. The host's reveal screen shows the same banners above "Reveal orders" ([#171](https://github.com/plainprogrammer/trucebearer/issues/171)), because the reveal is the last point at which the host can stop before the results are worked out from the board the app holds. Its "Dismiss" returns to the reveal screen while the phase is open. The warning only warns: the reveal works with flags open and leaves them open. The note shows only on the host page, the reveal screen and the flagging seat's own page. The game history lists the flag as who, when and how it ended, without the note. The host fixes the board with the position editor (#27), which records every edit. Not in 1.0: a full read-only board page for everyone, a per-phase host checklist and any photo comparison.

## Design system

The visual decisions the app's screens build to. The details (every color value, the contrast pairs, the helper rules and the component catalog) live in `web/docs/design-system.md`, which the foundation Issue for the re-theme writes. If that page and this section disagree, say so in an Issue.

- **Visual direction.** The look is light only and comes from the logo's Cold War palette. The pale blue "Ice" and its tints make up the light end of the palette, the dark "Iron" is for text, a darker steel blue, the app's `primary` color, marks the main action, and signal amber marks focus. Re-theming means changing the app's `tokens.css` and its documented contrast pairs. Dark mode stays out.
- **Power colors.** The seven powers get seven muted, original colors: olive, oxblood, plum, teal, ochre, rust and cobalt. Each is a different hue from the power's familiar board color, on purpose. A power color is always shown together with the power's name or initial, never alone.
- **Units.** The whole game uses one army icon (a chevron shield) and one fleet icon (a warship), each colored by power and carrying a power-initial tag, plus a roundel supply-center icon. The master drawings are in `assets/icons/`, licensed CC BY-SA 4.0 under `assets/LICENSE`, and `assets/icons/README.md` names their parts. In the app, `unit_icon` and `supply_center_icon` are the only way to draw them. Icons that only a map needs come in 1.x.
- **Typography.** Body text uses the system sans. One self-hosted monospace, IBM Plex Mono Medium in a single WOFF2 file, is used for phase headers, join codes, province abbreviations and outcome tags.
- **Delivery.** A foundation Issue comes first and covers the palette, the font, the unit icons and `web/docs/design-system.md`. Each screen Issue then builds its components to that catalog. Glyphs and the rest of the catalog come in 1.0, and the map-only icons in 1.x.
