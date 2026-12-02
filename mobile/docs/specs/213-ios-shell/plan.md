# iOS Shell Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A thin Hotwire Native iOS app in `mobile/ios/` that opens `https://play.trucebearer.app`, moves between the web app's pages with native transitions, and lets a person point it at another host.

**Architecture:** One UIKit app target built on Hotwire Native's `Navigator`. Navigation rules come from `mobile/path-configuration.json`, bundled in the app. A `ShellCoordinator` owns the window and rebuilds the `Navigator` when the server changes. Server handling is three small pure types (`ServerAddress`, `ServerStore`, `ServerChecker`) behind one native screen.

**Tech Stack:** Swift, UIKit, Hotwire Native iOS 1.3.1 (Swift Package Manager), Swift Testing (unit), XCUITest (UI), Network framework (test fixture server), `swift format`.

**Spec:** `mobile/docs/specs/213-ios-shell/spec.md`

## Global Constraints

- Work only inside `mobile/`. Never change `web/`, `adjudicator/` or root files. Issue #212 (root registration, including `.github/workflows/mobile-ios.yml` and the `NOTICE` credits) is a separate pull request. Task 1 starts only after #212 is closed; rebase this branch on `main` first.
- Rename this branch to `mobile/213-ios-shell` before the first push.
- Minimum iOS 17.2 (the web app refuses older Safari). iPhone only (`TARGETED_DEVICE_FAMILY = 1`).
- Swift 6 language mode (`SWIFT_VERSION = 6`).
- Bundle identifier `app.trucebearer.ios`; display name `Trucebearer`. Test bundles: `app.trucebearer.ios.tests`, `app.trucebearer.ios.uitests`.
- Default server: `https://play.trucebearer.app`.
- No dependency other than Hotwire Native, pinned at 1.3.1 by `Package.resolved` (committed).
- No signing identity or team ID is committed. `DEVELOPMENT_TEAM` comes from the untracked `mobile/ios/Local.xcconfig`.
- The app holds no test-only code. No bridge components. No universal links, no associated-domains entitlement.
- Every `.swift` file starts with exactly:
  ```
  // This Source Code Form is subject to the terms of the Mozilla Public
  // License, v. 2.0. If a copy of the MPL was not distributed with this
  // file, You can obtain one at https://mozilla.org/MPL/2.0/.
  ```
- No name contains or echoes "Diplomacy" or "Dip". "Trucebearer" is one word.
- Test first: each task writes its failing test before the code.
- Commit messages are plain sentences in the repository's style and end with the `Co-Authored-By` line.

## Review Focus

1. **A typed address that is almost right** (spaces around it, a trailing slash, capitals, `https://` included): a person expects it to be accepted and stored as the same origin. Pinned in Task 2.
2. **A stored server preference that is missing, empty or garbage** (an old build, a bad launch argument): the app opens the default instead of a blank screen. Pinned in Task 3.
3. **A sheet path with a query string or a trailing slash** (`/games/new?from=home`): still a sheet. Pinned in Task 4.
4. **A host that answers, but not with 200** (a redirect to a login wall, a 404, a TLS failure, no answer for ten seconds): nothing is saved, the previous server stays, and the person is told. Pinned in Tasks 3 and 6.
5. **Backing out of "Change server" from the error screen**: the error screen with "Try again" is still there, not a blank page. Pinned in Task 6.

## File Structure

```
mobile/
├── AGENTS.md, CLAUDE.md, README.md, CHANGELOG.md, LICENSE   Task 1 (README and docs finished in Task 7)
├── path-configuration.json                              Task 4
├── android/README.md                                    Task 1
├── docs/navigation.md, server.md, android.md            Task 7
└── ios/
    ├── bin/ci                                           Task 1
    ├── Local.xcconfig.example, Shared.xcconfig          Task 1
    ├── Trucebearer.xcodeproj/                           Task 1
    ├── Trucebearer/                                     app target (folder-synced)
    │   ├── AppDelegate.swift, SceneDelegate.swift       Task 1, grown in Task 5
    │   ├── Assets.xcassets/                             Task 1; icon and colors in Task 7
    ├── Info.plist                                       Task 1 (beside the project, outside the synced folder)
    │   ├── Server/ServerAddress.swift                   Task 2
    │   ├── Server/ServerStore.swift, ServerChecker.swift Task 3
    │   ├── Server/ServerForm.swift, ServerViewController.swift  Task 6
    │   ├── Shell/ShellCoordinator.swift, StartPageViewController.swift  Task 5
    │   └── Shell/ConnectionErrorView.swift              Task 6
    ├── TrucebearerTests/                                unit tests (Swift Testing)
    └── TrucebearerUITests/                              UI tests, FixtureServer.swift, Fixtures/
```

---

### Task 1: The project builds, launches and has a CI script

**Files:**
- Create: `mobile/LICENSE` (the MPL-2.0 text, fetched unmodified from `https://www.mozilla.org/media/MPL/2.0/index.txt`), `mobile/AGENTS.md`, `mobile/CLAUDE.md` (the one line `@AGENTS.md`), `mobile/README.md`, `mobile/CHANGELOG.md`, `mobile/android/README.md`
- Create: `mobile/ios/Trucebearer.xcodeproj/project.pbxproj`, a shared scheme `Trucebearer`, `Shared.xcconfig`, `Local.xcconfig.example`, `mobile/ios/.gitignore`
- Create: `mobile/ios/Info.plist`, `mobile/ios/Trucebearer/AppDelegate.swift`, `SceneDelegate.swift`, `Assets.xcassets` (with an empty `AppIcon` set, filled in Task 7)
- Create: `mobile/ios/TrucebearerTests/SmokeTests.swift`, `mobile/ios/TrucebearerUITests/LaunchUITests.swift`, `mobile/ios/bin/ci`

**Interfaces:**
- Produces: scheme `Trucebearer` with targets `Trucebearer`, `TrucebearerTests` (hosted by the app), `TrucebearerUITests`; `mobile/ios/bin/ci`.

- [ ] **Step 1: Write `bin/ci` first.** It changes to `mobile/ios/` itself (its own folder's parent), stops on the first failure, and does three things in order: (a) fails, naming the file, if any `*.swift` under `mobile/ios/` does not start with the three-line MPL notice; (b) `swift format lint --strict --recursive .`; (c) `xcodebuild test -project Trucebearer.xcodeproj -scheme Trucebearer -destination "${IOS_DESTINATION:-platform=iOS Simulator,name=iPhone 17}" CODE_SIGNING_ALLOWED=NO`.
- [ ] **Step 2: Run it.** Expected: FAIL at (c), no project.
- [ ] **Step 3: Write the project file by hand** in the `objectVersion = 77` format, with one `PBXFileSystemSynchronizedRootGroup` per target folder, so adding a Swift file never edits the project. Both configurations are based on `Shared.xcconfig`, which sets the constraints above and ends with `#include? "Local.xcconfig"`. `Local.xcconfig.example` holds the one line `DEVELOPMENT_TEAM = YOURTEAMID`; `.gitignore` ignores `Local.xcconfig`, `xcuserdata/` and `DerivedData/`. Add the Hotwire Native package at exact version 1.3.1. The shared scheme's Test action passes the arguments `-ServerOrigin http://127.0.0.1:59999`, so the app that hosts the unit tests never loads the hosted instance.
- [ ] **Step 4: Write the smallest app:** `SceneDelegate` makes a `Navigator(configuration: .init(name: "main", startLocation: URL(string: "https://play.trucebearer.app")!))`, sets its `rootViewController` as the window's root, and calls `start()`. `Info.plist` (set through `INFOPLIST_FILE`, with `GENERATE_INFOPLIST_FILE = NO`) holds the standard bundle keys, a `UIApplicationSceneManifest` naming `SceneDelegate` with no storyboard, an empty `UILaunchScreen`, `NSAppTransportSecurity > NSAllowsLocalNetworking = true` and nothing looser, and `NSLocalNetworkUsageDescription` = "Trucebearer connects to a server on your own network when you choose one."
- [ ] **Step 5: Write `SmokeTests`:** one Swift Testing test, `appBundleIdentifier`, expecting `Bundle.main.bundleIdentifier == "app.trucebearer.ios"`. Write `LaunchUITests` with one test, `theAppLaunches`, that launches with the same `-ServerOrigin` argument and expects the app to be running in the foreground; it keeps the UI test target non-empty until Task 5.
- [ ] **Step 6: Run `bin/ci`.** Expected: PASS, two tests. Run `xcodebuild -list` and confirm the three targets. If the hand-written project cannot be made to build after a reasonable effort, stop and report; do not add a project generator.
- [ ] **Step 7: Write the side's documents.** `mobile/AGENTS.md` follows the shape of `web/AGENTS.md`: what this side is, the stack, the Global Constraints above as standing rules, how to run `bin/ci`, and that anything needed from the web app is an Issue with the "Web request" template. `mobile/README.md` says how to build and run in the simulator and how to set `Local.xcconfig` for a phone. `mobile/android/README.md` is two lines pointing at `mobile/docs/android.md` and Issue #214. `CHANGELOG.md` starts with an "Unreleased" heading and an "Added" line for the iOS shell.
- [ ] **Step 8: Commit, push, and open a draft pull request.** Confirm the `mobile-ios` workflow from #212 runs `bin/ci` and passes. If the workflow itself needs a change (runner image, Xcode version, simulator name), that is a `repo` pull request, not an edit here.

### Task 2: Server addresses

**Files:**
- Create: `mobile/ios/Trucebearer/Server/ServerAddress.swift`
- Test: `mobile/ios/TrucebearerTests/ServerAddressTests.swift`

**Interfaces:**
- Produces:
  ```swift
  enum ServerAddressError: Error, Equatable { case empty, notAnAddress, hasMoreThanHost, insecure }
  struct ServerAddress: Equatable {
      static let `default`: ServerAddress            // https://play.trucebearer.app
      init(userInput: String) throws(ServerAddressError)
      init?(stored: String)                          // nil unless `stored` is exactly an origin this type would produce
      let origin: String                             // "https://host" or "https://host:port", lowercase host, no trailing slash
      var startURL: URL                              // origin + "/"
      var healthURL: URL                             // origin + "/up"
      var displayText: String                        // origin without "https://"; an http origin keeps its scheme
      var isLocalNetwork: Bool
  }
  ```

- [ ] **Step 1: Write the failing tests** as one parameterized Swift Testing table for accepted input and one for refused input:

  | Input | `origin` |
  |---|---|
  | `play.example.org` | `https://play.example.org` |
  | `  https://Play.Example.org/  ` | `https://play.example.org` |
  | `play.example.org:8443` | `https://play.example.org:8443` |
  | `https://play.example.org:443` | `https://play.example.org` |
  | `http://localhost:3000` | `http://localhost:3000` |
  | `http://192.168.1.20:3000` | `http://192.168.1.20:3000` |
  | `http://10.0.0.5` | `http://10.0.0.5` |
  | `http://172.16.4.1:3000` | `http://172.16.4.1:3000` |
  | `http://mac.local:3000` | `http://mac.local:3000` |
  | `http://127.0.0.1:8123` | `http://127.0.0.1:8123` |
  | `http://[::1]:3000` | `http://[::1]:3000` |

  | Input | Error |
  |---|---|
  | empty, or only spaces | `.empty` |
  | `not a host`, `https://`, `play.example.org:99999`, `ftp://play.example.org` | `.notAnAddress` |
  | `play.example.org/games`, `https://play.example.org/?a=1`, `https://play.example.org/#x`, `https://user@play.example.org` | `.hasMoreThanHost` |
  | `http://play.example.org`, `http://172.32.0.1`, `http://8.8.8.8` | `.insecure` |

  Also: `ServerAddress.default.origin == "https://play.trucebearer.app"`; `displayText` is `play.trucebearer.app` for the default and `http://localhost:3000` for that input; `init?(stored:)` returns the same value for every `origin` in the first table and `nil` for `""`, `"garbage"` and `"https://play.example.org/"`.
- [ ] **Step 2: Run** `bin/ci`. Expected: FAIL, `ServerAddress` not found.
- [ ] **Step 3: Implement** with `URLComponents`. Local network means: `localhost`, a host ending `.local`, IPv4 in `127.0.0.0/8`, `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `169.254.0.0/16`, and `::1`. A bare input gets `https`. The default port for the scheme is dropped.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.**

### Task 3: Remembering and checking a server

**Files:**
- Create: `mobile/ios/Trucebearer/Server/ServerStore.swift`, `ServerChecker.swift`
- Test: `mobile/ios/TrucebearerTests/ServerStoreTests.swift`, `ServerCheckerTests.swift`

**Interfaces:**
- Consumes: `ServerAddress` (Task 2).
- Produces:
  ```swift
  final class ServerStore {
      static let key = "ServerOrigin"
      init(defaults: UserDefaults = .standard)
      private(set) var current: ServerAddress  // read from defaults once, at init: the stored one, or .default
      func save(_ address: ServerAddress)      // updates `current` and writes to defaults
  }
  protocol ServerChecking: Sendable { func answers(_ address: ServerAddress) async -> Bool }
  struct ServerChecker: ServerChecking { init(session: URLSession = .shared) }
  ```

- [ ] **Step 1: Write the failing store tests**, each on its own `UserDefaults(suiteName:)`: nothing stored gives `.default`; `save` then a new `ServerStore` on the same suite gives the saved address; after `save`, the same store's `current` is the saved address even when a value registered in the argument domain (`setVolatileDomain(_:forName: UserDefaults.argumentDomain)`) still shadows the key, which is what a launch argument does; a stored `""`, `"garbage"` or `42` gives `.default`; a string put under `ServerStore.key` by hand (as a launch argument would) is honored.
- [ ] **Step 2: Write the failing checker tests** with a `URLProtocol` stub in an ephemeral session: 200 from `healthURL` is `true`; 404, 500, a 302 to another address, a thrown `URLError(.serverCertificateUntrusted)` and a thrown `URLError(.timedOut)` are each `false` (the stub reports the redirect with `wasRedirectedTo` and would answer 200 at the target, so the case fails if redirects are followed); the suite is `.serialized`; the request made is a `GET` of exactly `address.healthURL` with a 10 second timeout.
- [ ] **Step 3: Run.** Expected: FAIL, types not found.
- [ ] **Step 4: Implement both.** The checker does not follow redirects: only a direct 200 counts.
- [ ] **Step 5: Run.** Expected: PASS.
- [ ] **Step 6: Commit.**

### Task 4: Navigation rules

**Files:**
- Create: `mobile/path-configuration.json` (referenced by the app target as a bundled resource at its place in `mobile/`, not copied into `ios/`)
- Test: `mobile/ios/TrucebearerTests/NavigationRulesTests.swift`

**Interfaces:**
- Produces: the bundled resource `path-configuration.json`; rule properties `context` (`default` or `modal`) and `presentation`.

- [ ] **Step 1: Write the failing test.** The suite is `@MainActor`: the library hands a file's rules over synchronously only on the main thread. Load the bundled file with Hotwire Native's `PathConfiguration(sources: [.file(url)])` and assert `properties(for:)` over this table (`g` stands for `/games/abc123`):

  | Path | Expect |
  |---|---|
  | `/` | `presentation == "replace_root"`, context default |
  | `/games/new`, `/games/new?from=home`, `/games/new/` | context `modal` |
  | `g/host/close`, `g/host/phases/3/reveal`, `g/host/phases/3/reopen`, `g/host/phases/3/draw` | `modal` |
  | `g/host/seats/france/phases/3/step-in`, `g/host/seats/france/reissue` | `modal` |
  | `g/phases/3/orders/par`, `g/phases/3/orders/par?draft=abc`, `g/host/seats/france/phases/3/orders/par` | `modal` |
  | `g/host/phases/3/position/units/new` | `modal` |
  | `/account/passkeys/new`, `/account/passkeys/7/remove`, `/account/seats/abc123/release` | `modal` |
  | `g`, `g/host`, `g/history`, `g/phases/3/orders`, `g/phases/3/results`, `g/host/phases/3/position`, `g/host/phases/3/position/units/par`, `g/host/phases/3/position/owners`, `g/host/phases/3/position/date`, `g/host/seats/france/qr`, `g/host-link`, `g/seat-link`, `g/host/phases/3/results`, `g/phases/3/replaced/1` | context default, no presentation override |
  | `/sign-in`, `/sign-in/check`, `/sign-in/link`, `/sign-in?return_to=/games/new`, `/account`, `/about`, `/join`, `/join/XYZ`, `/anything/unknown` | context default |

- [ ] **Step 2: Run.** Expected: FAIL, resource missing.
- [ ] **Step 3: Write the file.** `settings` is empty. Rules, in order: a catch-all `.*` with `context: default` and `pull_to_refresh_enabled: true`; `^/$` with `presentation: replace_root`; then one rule with `context: modal` and `pull_to_refresh_enabled: false` whose patterns are the sheet rows above. Every sheet pattern starts with `^` (game pages as `^/games/[^/]+/…`) and ends with `/?(\\?.*)?$`, because the library matches the query string too. Add the file to the app target's resources in `project.pbxproj`, by a reference to `../path-configuration.json`.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit.**

### Task 5: The shell launches, pushes, goes back and opens sheets

**Files:**
- Create: `mobile/ios/TrucebearerUITests/FixtureServer.swift`, `ShellNavigationUITests.swift`, `Fixtures/` (`index.html`, `page.html`, `games-new.html`, `turbo.js`)
- Create: `mobile/ios/Trucebearer/Shell/ShellCoordinator.swift`, `StartPageViewController.swift`
- Modify: `AppDelegate.swift`, `SceneDelegate.swift`

**Interfaces:**
- Consumes: `ServerStore`, `ServerAddress`, the bundled `path-configuration.json`.
- Produces:
  ```swift
  // UI test bundle
  final class FixtureServer {
      init(startTitle: String = "Fixture start") throws   // 127.0.0.1, a free port
      var origin: String { get }                            // "http://127.0.0.1:<port>"
      var healthStatus: Int                                 // default 200; settable
      func stop()
  }
  // app
  @MainActor final class ShellCoordinator: NavigatorDelegate {
      // declared as `@preconcurrency NavigatorDelegate`
      init(window: UIWindow, store: ServerStore, checker: ServerChecking)
      func start()                                // builds a Navigator for store.current and shows it
      func switchServer(to address: ServerAddress) // saves, builds a fresh Navigator, replaces the window's root
      func showServerScreen()                     // empty until Task 6
  }
  final class StartPageViewController: HotwireWebViewController {  // adds the "Server" bar button
      init(url: URL, onServer: @escaping () -> Void)
  }
  ```
  Accessibility identifiers later tasks use: the bar button is `server-button`.

- [ ] **Step 1: Write the fixture server** with `NWListener`: it answers `GET /` with `index.html` (its `<title>` is `startTitle`), `/page` with `page.html` (title "Second page"), `/games/new` with `games-new.html` (title "New game"), `/turbo.js`, `/up` with `healthStatus` and an empty body, and anything else with 404. `index.html` links to `/page` and `/games/new`; every page loads it with `<script type="module" src="/turbo.js">`, because the file is an ES module. Pages are served as `text/html` and the script as `text/javascript`. `turbo.js` is the unmodified Turbo build shipped in the `turbo-rails` 2.0.23 gem the web app already locks (copy the file from the installed gem; do not edit it), with Turbo's MIT license text beside it as `Fixtures/TURBO-LICENSE`.
- [ ] **Step 2: Write the failing UI tests.** Each starts a `FixtureServer` and launches with `launchArguments = ["-ServerOrigin", server.origin]`:
  - `launchShowsTheStartPage`: the navigation bar titled "Fixture start" exists, and so does the button `server-button`.
  - `aLinkPushesAndBackReturns`: tap the link "Second page"; the bar "Second page" exists with a Back button and no `server-button`; tap Back; the bar "Fixture start" exists.
  - `aFormOpensAsASheet`: tap "New game"; the bar "New game" exists while "Fixture start" is still in the hierarchy underneath; dismissing the sheet leaves "Fixture start".
- [ ] **Step 3: Run.** Expected: FAIL: the app loads the hosted default, not the fixture.
- [ ] **Step 4: Implement.** `AppDelegate` calls `Hotwire.loadPathConfiguration(from: [.file(bundled URL)])` before any scene connects. `SceneDelegate` only builds the `ShellCoordinator` with `ServerStore()` and `ServerChecker()` and calls `start()`. In `handle(proposal:from:)` the coordinator returns `.acceptCustom(StartPageViewController(url:))` when the proposal's URL is `store.current.startURL`, and `.accept` otherwise. The bar button's title and accessibility label are "Server"; it calls `onServer`, which the coordinator sets to `showServerScreen()`.
- [ ] **Step 5: Run.** Expected: PASS, all three.
- [ ] **Step 6: Commit.**

### Task 6: The Server screen and the unreachable-server screen

**Files:**
- Create: `mobile/ios/Trucebearer/Server/ServerForm.swift`, `ServerViewController.swift`, `mobile/ios/Trucebearer/Shell/ConnectionErrorView.swift`
- Modify: `ShellCoordinator.swift`
- Test: `mobile/ios/TrucebearerTests/ServerFormTests.swift`, `mobile/ios/TrucebearerUITests/ServerUITests.swift`

**Interfaces:**
- Consumes: Tasks 2, 3 and 5.
- Produces:
  ```swift
  enum ServerFormError: Error, Equatable { case address(ServerAddressError), noAnswer }
  @MainActor final class ServerForm {
      init(store: ServerStore, checker: ServerChecking)
      var currentText: String { get }                                    // store.current.displayText
      var defaultText: String { get }                                    // ServerAddress.default.displayText
      func submit(_ text: String) async -> Result<ServerAddress, ServerFormError>   // does not save
      func message(for error: ServerFormError) -> String
  }
  final class ServerViewController: UIViewController {
      init(form: ServerForm, onSaved: @escaping (ServerAddress) -> Void)
  }
  ```
  Identifiers: `server-field`, `server-use-default`, `server-save`, `server-message`, `error-try-again`, `error-change-server`.
  Exact copy: screen title "Server"; buttons "Use the default", "Save", "Cancel", "Try again", "Change server"; error screen text "Can't reach <displayText>."; messages:
  - `.address(.empty)` and `.address(.notAnAddress)`: "Enter a host name, such as play.example.org."
  - `.address(.hasMoreThanHost)`: "Enter only the host name, with nothing after it."
  - `.address(.insecure)`: "Use https, unless the server is on your own network."
  - `.noAnswer`: "No server answered at that address."

- [ ] **Step 1: Write the failing `ServerFormTests`** with a fake `ServerChecking`: a good address the checker accepts gives `.success` and leaves the store unchanged; one the checker refuses gives `.failure(.noAnswer)` and leaves the store unchanged; each `ServerAddressError` comes back wrapped without the checker being called; each error has the message above.
- [ ] **Step 2: Write the failing UI tests:**
  - `anUnreachableServerOffersAChange`: start a `FixtureServer`, keep its origin, `stop()` it, and launch with `-ServerOrigin <that origin>`; "Can't reach <that origin>." and both buttons exist.
  - `cancellingTheChangeKeepsTheErrorScreen`: from there tap `error-change-server`, then "Cancel"; `error-try-again` still exists.
  - `changingTheServerLoadsItsStartPage`: two fixture servers, the second with `startTitle: "Other start"`; launch on the first; tap `server-button`; the field holds the first server's `displayText`; replace it with the second's origin; tap `server-save`; the bar "Other start" exists, `server-button` exists on it, and the sheet is gone.
  - `aServerThatDoesNotAnswerIsNotSaved`: the second server has `healthStatus = 404`; after `server-save`, `server-message` reads "No server answered at that address." and, after "Cancel", the bar "Fixture start" is still shown.
  - `useTheDefaultFillsTheField`: tap `server-use-default`; the field reads `play.trucebearer.app`. (It does not save, so the test never touches the network.)
- [ ] **Step 3: Run.** Expected: FAIL.
- [ ] **Step 4: Implement.** `ServerViewController` is presented by the coordinator inside its own `UINavigationController` as a sheet, with "Cancel" on the leading side. Save disables itself and shows a spinner while `submit` runs; on success it calls `onSaved`, and the coordinator dismisses the sheet and calls `switchServer(to:)`. The coordinator's `visitableDidFailRequest` shows `ConnectionErrorView` in place of the page for the library's `.web` errors only (the server could not be reached); "Try again" removes the view and calls the retry handler, "Change server" calls `showServerScreen()`. Other failures keep the library's own error view. The field uses the URL keyboard, no autocorrection and no capitalization.
- [ ] **Step 5: Run.** Expected: PASS.
- [ ] **Step 6: Commit.**

### Task 7: Icon, colors, documents and the manual check

**Files:**
- Modify: `mobile/ios/Trucebearer/Assets.xcassets` (the `AppIcon` set and two named colors), `AppDelegate.swift`
- Create: `mobile/docs/navigation.md`, `mobile/docs/server.md`, `mobile/docs/android.md`
- Modify: `mobile/README.md`, `mobile/AGENTS.md`, `mobile/CHANGELOG.md`
- Delete: `mobile/docs/specs/213-ios-shell/` (last step)

- [ ] **Step 1: Icon and colors.** Render the app icon with `rsvg-convert` from `assets/brand/masters/mark-square.svg` (the square master, for places that round the corners themselves), `ios-dark.svg` and `ios-tinted.svg` into the three appearances of one 1024-point `AppIcon`. The web header's background is `--color-ice` in `web/app/assets/stylesheets/layout.css`; find the matching brand tokens for that background and its text in `assets/brand/tokens/` and set them as named colors `BarBackground` and `BarText`, applied through `UINavigationBarAppearance` in `AppDelegate`. Run `bin/ci`. Expected: PASS.
- [ ] **Step 2: Write `mobile/docs/navigation.md` and `server.md`** as present-tense rules with their reasons, platform-neutral, from the spec's "Navigation" and "The Server screen" sections and the exact copy and tables in Tasks 2, 4 and 6. Add one pointer comment in `NavigationRulesTests` and `ServerAddressTests` to the document and heading each one pins.
- [ ] **Step 3: Write `mobile/docs/android.md`** from the spec's "Android" section: Kotlin, Hotwire Native Android, Gradle, package `app.trucebearer.android`, the same JSON file, the same Server screen rules and copy, the Homebrew environment steps, and what the Android pull request must show.
- [ ] **Step 4: Write the manual check in `mobile/README.md`:** start `web/` locally, point the simulator at `http://localhost:3000`, and walk: create a game, join as a guest, enter orders with the picker, reveal, results, history, sign in with the typed code, try a passkey, change server and back. Then the same on an iPhone against the hosted instance.
- [ ] **Step 5: Walk the simulator half of the check**, driving the Simulator window with the `orca computer` tool; if that tool can't reach it, hand this half to James as well and say so. Save a screenshot of the start page, a pushed page, a sheet and the Server screen with `xcrun simctl io booted screenshot`. Record in `navigation.md` what a sheet does when its page redirects to sign-in, and fix any rule in `path-configuration.json` (with its test row) that the real pages show to be wrong.
- [ ] **Step 6: Hand the iPhone half to James.** It needs his `Local.xcconfig` and phone. Post what the passkey and the typed code did as a comment on Issue #217.
- [ ] **Step 7: Retire the spec.** Confirm everything lasting in `spec.md` is in `mobile/docs/`, delete `mobile/docs/specs/213-ios-shell/`, run `bin/ci`, commit, and and mark the pull request for #213 ready, with the `mobile/` side checked. Publish the four screenshots to a folder for this pull request on the orphan `pr-media` branch, by hand in a temporary worktree (`web/bin/pr-media` only handles web captures), and link them in the description. No media is committed to this branch.
