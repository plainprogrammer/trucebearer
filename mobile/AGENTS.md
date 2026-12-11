# Trucebearer native shells: instructions for agents

You are working on the native app shells, built with Hotwire Native. Each shell shows the web app's pages and adds native navigation around them; every screen is still a page the Rails app in `web/` serves. Read the root `AGENTS.md` too; its shared rules apply here. Pick up Issues labeled `mobile`.

`docs/architecture.md`, "The boundary between the app and the native shells", says what a shell relies on from the web app, and `docs/repository-layout.md`, "The native shells", says how work moves between `mobile/` and `web/`.

## What lives here

| Path | What it is |
|---|---|
| `ios/` | The iOS shell: the Xcode project, its sources and its tests |
| `android/` | The Android shell, once it is built. For now a `README.md` only |
| `docs/` | This side's documents (below), and `docs/specs/` while a feature is built |
| `path-configuration.json` | The navigation rules both shells bundle (`docs/navigation.md`) |

Everything here is MPL-2.0 (`LICENSE`), except the app icon images, which stay CC BY-SA 4.0, and the UI tests' copy of Turbo, which stays MIT (root `NOTICE`).

## Stack

- iOS: Swift, the UIKit app lifecycle, and Hotwire Native iOS through Swift Package Manager.
- The project is a checked-in Xcode project, `ios/Trucebearer.xcodeproj`, with no generator. Each target's folder is a synchronized group, so adding or removing a file in `ios/Trucebearer/`, `ios/TrucebearerTests/` or `ios/TrucebearerUITests/` never edits the project file.
- Settings shared by every target live in `ios/Shared.xcconfig`, which both configurations are based on.

## Standing rules

- Minimum iOS 17.2, because the web app turns away browsers older than Safari 17.2 and a web view reports the system's version. iPhone only (`TARGETED_DEVICE_FAMILY = 1`). Swift 6 language mode (`SWIFT_VERSION = 6`).
- The bundle identifier is `app.trucebearer.ios` and the display name is `Trucebearer`. The test bundles are `app.trucebearer.ios.tests` and `app.trucebearer.ios.uitests`.
- The default server is `https://play.trucebearer.app`.
- The native bar uses the web app's brand colors (`BarBackground` Ice, `BarText` Iron) and the app is light only, because the web app is (`README.md`, "Icon and colors").
- The only dependency is Hotwire Native (`https://github.com/hotwired/hotwire-native-ios`), pinned at an exact version, with `Package.resolved` committed. Adding another needs a reason in the pull request.
- No signing identity or team ID is committed. `DEVELOPMENT_TEAM` comes from the untracked `ios/Local.xcconfig`; `ios/Local.xcconfig.example` shows the one line.
- The app holds no test-only code. Tests change what the app does only through launch arguments.
- No bridge components.
- The user agent is Hotwire Native's default, which marks a request as coming from a shell (`docs/architecture.md`, "The boundary between the app and the native shells").
- No associated domains, so a scanned join QR code or an emailed sign-in link opens the phone's browser, not the app. The decision is that the shell declares `play.trucebearer.app` and no other domain (`docs/architecture.md`, "The boundary between the app and the native shells", "Association with an instance"); Issue #243 adds it.
- Every `.swift` file starts with these three lines, the MPL-2.0 file notice:

  ```swift
  // This Source Code Form is subject to the terms of the Mozilla Public
  // License, v. 2.0. If a copy of the MPL was not distributed with this
  // file, You can obtain one at https://mozilla.org/MPL/2.0/.
  ```

## Testing

- Test first. Unit tests use Swift Testing, in `ios/TrucebearerTests/`, hosted by the app. UI tests use XCUITest, in `ios/TrucebearerUITests/`. They run against the pages in `ios/TrucebearerUITests/Fixtures/`, served over `http://127.0.0.1` by a small server in the UI test bundle built on Apple's Network framework, so CI needs no Rails server and no test package. The pages load one unchanged copy of Turbo, which ships only in the test bundle. The one exception is `RealWebUITests`, the suite that meets the real web app; it is the only suite that meets the web app, and it never signs in, creates a game or joins one (below).
- `ios/bin/ci` runs every check, in order, and stops at the first failure: the license notice on every Swift file, `swift format lint --strict`, the UI-test suite list, the check that a UI-test runner's start-up failure is told apart from a failing test (against the saved logs in `ios/bin/fixtures/`), and `xcodebuild test` on an iPhone simulator. Run it before every pull request. CI runs the same script on every pull request that touches `mobile/`; its build-once and one-suite modes let a job run one UI-test suite (`README.md`, "Checking"). A UI-test suite is declared on a line of its own as `final class <Name>: XCTestCase {`; the check fails on any other form. `ios/bin/ci real-web` runs `RealWebUITests` against a web app that is already running, at `TRUCEBEARER_WEB_ORIGIN` (default `http://127.0.0.1:3000`), and fails unless every test passed and none was skipped; a scheduled workflow runs it, and pull request CI does not. Set `IOS_DESTINATION` to test on another simulator, for example `IOS_DESTINATION="platform=iOS Simulator,name=iPhone 17 Pro" ios/bin/ci`.
- `RealWebUITests` is left out of `bin/ci ui-suites`, so no pull request job runs it, and it skips itself when `TRUCEBEARER_WEB_ORIGIN` is not set, so a plain `bin/ci` and Xcode need no Rails server. A new real-web test goes in that class, and a test that needs the web app never goes in another suite. The suite reaches the web app only through the origin it launches the app with (`-ServerOrigin`); the app holds no code for it (`README.md`, "Checking").
- The scheme's Test action launches the app with `-ServerOrigin http://127.0.0.1:59999`, so the app that hosts the unit tests never loads the hosted instance.
- Tests share no preferences. Unit tests that need defaults use `InMemoryDefaults` (`ios/TrucebearerTests/`), which never reads the process's argument domain, where the scheme's `-ServerOrigin` sits, and never writes to disk for the methods `ServerStore` uses (override another there before a store uses it). A test never changes the argument domain and never creates a named suite, because both are visible to every other suite in the process or stay on the simulator.
- UI tests find system controls by position or identifier, never by their English label, so they pass on a simulator set to another language (`xcodebuild test -testLanguage fr -testRegion FR`). The app's own strings are English only, so their labels may be matched.
- A UI test that saves a server leaves it in the app's preferences, and a test cannot take it back out: the app holds no code for tests, and deleting the preferences file under the system's preferences daemon does not change what the app reads next. So the scheme's Test action ends with a script that removes the app from the test destination (`RUN_DESTINATION_DEVICE_UDID` under `xcodebuild`, `TARGET_DEVICE_IDENTIFIER` under Xcode); the next run installs it again. It never fails a run and runs whatever the result. It removes the app and everything the app keeps on that simulator, such as a server or a sign-in from the manual check.
- Settings a test must pin, such as the health check's session, are made readable by the code that holds them (`ServerChecker.session`) and checked in a unit test. They are not copied into the test.
- Formatting follows `swift format`'s defaults. `swift format --in-place --recursive ios` fixes most findings.

## The web app

- Never change `web/`. A shell works against the web app as it is served, at any release.
- If a shell would work better with something from the web app, open an Issue with the "Web request" template and carry on without it.

## Documents and specs

- `docs/navigation.md` says which pages push and which open as sheets, and why. `docs/server.md` says how a server is chosen, remembered and checked, the Server screen and its copy, and the screen shown when the server cannot be reached. Both bind every shell; change the document in the same pull request as the behavior it states.
- `docs/android.md` is the plan for the Android shell (Issue #214).
- `README.md` holds the build steps and the manual check, which is walked before a pull request that changes how a shell behaves.
- A feature's spec and plan live in `docs/specs/` while the feature is built, named for the Issue (root `AGENTS.md`, "Specs"). The pull request that ships the feature folds the spec's lasting rules into this side's documents in `docs/` and deletes the spec and its plan.
- Record each change under "Unreleased" in `CHANGELOG.md` in the pull request that makes it.
- A Dependabot pull request that updates Hotwire Native opens with no entry. Whoever merges it adds one, because every such update changes what the shell runs. The exact pin still holds: Dependabot moves the exact version in the project and `Package.resolved` together. `docs/repository-layout.md` (at the root), "Dependency updates", has the rest.
