# The Android shell

The plan for the Android shell, which is not built yet. The work is Issue #214, which needs the iOS shell's Issue closed first. This document describes what the shell will be and how it will be checked; when the shell is built, what lasts from it moves into the present-tense documents beside this one and this plan is rewritten as the Android shell's own instructions.

## What it will be

- **A thin shell, like the iOS one.** Every screen is a page the web app serves, and the shell adds native navigation around it (`docs/architecture.md`, "The boundary between the app and the native shells"). No bridge components, no feature of its own.
- **Kotlin, Hotwire Native Android and Gradle.** Hotwire Native Android is added as a Gradle dependency pinned at an exact version, and it is the only dependency beyond what a new Android project needs. Adding another needs a reason in the pull request, as on iOS.
- **Names.** The package name and application id are `app.trucebearer.android`, and the name shown under the icon is `Trucebearer`.
- **Where it lives.** `mobile/android/`, which holds a `README.md` only until then. The Gradle project, its sources and its tests go there; nothing on the iOS side changes.
- **License.** MPL-2.0, like the rest of `mobile/`. Every Kotlin file starts with the same three-line MPL-2.0 file notice the Swift files carry, written as `//` comments, and CI checks it.
- **Minimum version.** The web app turns away browsers older than its modern-browser floor. On Android the web view is the system's WebView, which updates through the Play Store apart from the Android version, so the minimum Android version will be the library's own minimum, and the manual check will confirm that the emulator's WebView is new enough.
- **The icon.** Rendered from the three adaptive-icon masters in `assets/brand/masters/` (`android-adaptive-background.svg`, `android-adaptive-foreground.svg` and `android-adaptive-monochrome.svg`). The rendered copies stay under CC BY-SA 4.0, and the root `NOTICE` will list them in a `repo` pull request of their own.
- **The bar.** The same colors as the iOS bar, Ice behind Iron text, so the bar uses the web app's brand colors (`mobile/README.md`, "Icon and colors"). The app will be light only, as the web app is.
- **The Account button.** The same button as on iOS: a trailing top-bar action on the start page and every page that pushes, opening `/account`, with no button on a sheet (`navigation.md`, "The Account button").

## What it shares with the iOS shell

- **The navigation rules.** The same `mobile/path-configuration.json`, bundled into the app from its place in `mobile/`, never copied. Everything in `navigation.md` applies unchanged. Links to another host open in a Custom Tab, the Android library's default.
- **The server.** Everything in `server.md` applies unchanged: the default, the address rules and their messages, the `ServerOrigin` preference (kept in the app's shared preferences), the check of `/up`, the Server screen with the same copy, reached from the same two places, and the "Can't reach" screen with the same copy. A connection failure gets the "Can't reach" screen; an HTTP error status keeps the library's own error view.
- **A way out of every sheet, and a fresh page beneath one.** Every sheet shows a close action in its top bar, an X with the content description "Close", that dismisses the whole sheet as Back does and asks nothing first, because the web page owns whatever the person typed. The library's sheet destination is `HotwireWebBottomSheetFragment`, and Issue #214 settles how the action is added to it. A page that opened a sheet is loaded fresh, once, the next time Back reveals it after a push (`navigation.md`, "Sheets").
- **Large text and screen readers.** Both screens scroll and nothing is clipped at the largest font scale, in portrait and landscape (`server.md`, "Large text and screen readers"). TalkBack announces the "Can't reach" screen when it appears, through a window state change or a live region, and the page's content behind it is hidden from TalkBack.
- **Plain `http` only on the local network.** Android blocks clear-text traffic unless the app's network security configuration allows it. The shell will allow it only for the local-network hosts `server.md` lists, never for every host. The configuration names hosts rather than address ranges, so how it covers those ranges is the first thing the Android pull request settles, and it says how in this document.
- **Reaching a development server.** The emulator reaches the computer it runs on at `10.0.2.2`, which is in 10.0.0.0/8, so `http://10.0.2.2:3000` is a local-network address under `server.md`'s rules and points the emulator at `bin/rails server`.

The two shells share no code.

## Tests

Test first, as on iOS, with the platform's own frameworks: JUnit for unit tests and Android's instrumented tests for the UI.

- **Unit tests.** The same address table as the iOS tests (every accepted input with its stored origin, and every refused input with its reason), the same table of paths checked against the bundled `path-configuration.json`, the store's handling of a missing or damaged preference, the check's handling of a 200, another status, a redirect and a failure, and the Server screen's messages.
- **UI tests.** A few, against small fixture pages served from inside the test runner over `http://127.0.0.1`, so CI needs no Rails server: launch shows the start page with its "Server" button; a link pushes and Back returns; a sheet page opens as a sheet and is dismissed, and a sheet closes with its close action; Back after a sheet's form finished on another page shows fresh content; an unreachable server shows "Can't reach" with "Change server"; changing the server loads the new start page; a server that does not answer is not saved.
- **Large font scale.** An instrumented test sets the largest font scale and checks that both screens scroll and every control can be reached, in portrait and landscape.
- **No test-only code in the app.** Tests point the app at the fixture server the way the iOS tests do, through something the app reads at launch anyway, such as an extra on the launch intent read where the preference is read.

## Local environment

These commands are a starting point. They are unverified until the Android shell is built, and the Android pull request corrects them here.

```sh
# A Java runtime for Gradle, and the Android command-line tools
brew install --cask temurin@17
brew install --cask android-commandlinetools

# Where the tools are; put these in your shell's profile
export ANDROID_HOME="$(brew --prefix)/share/android-commandlinetools"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"

# The platform, the build tools, the emulator and one system image
sdkmanager --licenses
sdkmanager "platform-tools" "emulator" "platforms;android-35" "build-tools;35.0.0" \
  "system-images;android-35;google_apis;arm64-v8a"

# An emulated phone, and starting it
avdmanager create avd --name trucebearer --device pixel_8 \
  --package "system-images;android-35;google_apis;arm64-v8a"
emulator -avd trucebearer
```

Android Studio is not needed. A person who prefers it can open `mobile/android/` in it.

## CI

- **One script.** `mobile/android/bin/ci` will run every check in order and stop at the first failure: the license notice on every Kotlin file, the formatting, the unit tests, and the UI tests on an emulator. CI runs the same script, so the steps live on the mobile side, as `mobile/ios/bin/ci` does for iOS.
- **The workflow.** `.github/workflows/mobile-android.yml` will run that script on every pull request that touches `mobile/`, with its actions pinned by commit as the other workflows are. It is a root file, so it arrives in a `repo` pull request of its own before the Android pull request, filtered so that it does nothing until the script exists. It needs no signing and no secret.

## What the Android pull request must show

The pull request for #214 is done when:

1. `mobile/android/bin/ci` passes locally and in CI, with the unit and UI tests above.
2. The app opens `https://play.trucebearer.app` on first launch, and every rule in `navigation.md` and `server.md` holds, checked by the tests where they can and by the manual check where they can't.
3. The manual check in `mobile/README.md` has an Android half, and it has been walked on an emulator against a local `web/` server at `http://10.0.2.2:3000`, with any way Android differs from what `navigation.md` ("Sheets", for a sheet whose page redirects to sign-in) and `server.md` ("Signing in inside a shell", for a passkey and the typed sign-in code) state, recorded there.
4. Screenshots of the start page, a pushed page, a sheet and the Server screen are published to the pull request's folder on the `pr-media` branch and linked in its description (`docs/repository-layout.md`, "Pull request media").
5. The local environment steps above are corrected to what actually worked, this document becomes the Android shell's present-tense rules, `mobile/AGENTS.md` names the Android stack and its standing rules, and `mobile/CHANGELOG.md` records the shell under "Unreleased".
6. No file outside `mobile/` changes in it.
