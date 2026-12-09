# Trucebearer native shells

The native apps for Trucebearer, built with Hotwire Native. Each one shows the web app's pages and adds native navigation around them. The iOS shell is in `ios/`; the Android shell comes next (`android/README.md`).

How the shells behave is in `docs/`: `navigation.md` says which pages push and which open as sheets, `server.md` says how a person chooses a server and what the app shows when it cannot be reached, and `android.md` is the plan for the Android shell. Both shells follow the first two.

## The iOS shell

You need Xcode 27.2 or later. The project fetches its one package, Hotwire Native, the first time it builds.

### Running in the simulator

1. Open `ios/Trucebearer.xcodeproj` in Xcode.
2. Pick the `Trucebearer` scheme and an iPhone simulator.
3. Run. The app opens `https://play.trucebearer.app`.

The simulator needs no signing and no team ID.

### Running on your iPhone

A phone needs the app signed with your own Apple developer team, which is never committed.

1. Copy `ios/Local.xcconfig.example` to `ios/Local.xcconfig`. Git ignores the copy.
2. Replace `YOURTEAMID` with your team ID. It is shown under Membership in your Apple developer account, and in Xcode's Signing & Capabilities tab once you have signed in to Xcode with that account.
3. Connect the phone, pick it as the run destination, and run. Xcode signs the app automatically.

### Checking

From the repository root:

```sh
mobile/ios/bin/ci
```

It checks that every Swift file starts with the MPL-2.0 notice, checks the formatting with `swift format lint --strict`, checks the UI-test suite list (below), and runs the unit and UI tests on an iPhone 17 simulator. Set `IOS_DESTINATION` to use another simulator. CI runs the same script on every pull request that touches `mobile/`. The Server screen's large-text tests need the Simulator's software keyboard, so turn off I/O > Keyboard > Connect Hardware Keyboard.

The script can also build once and run the UI tests one suite at a time against that build, which is how CI splits them across parallel jobs:

```sh
mobile/ios/bin/ci build                         # the checks, one build for testing, and the unit tests
mobile/ios/bin/ci ui-suites                     # the UI-test suites, one name per line
mobile/ios/bin/ci ui-suite ServedRulesUITests   # one suite, against that build
mobile/ios/bin/ci real-web                      # the real-web suite, against a web app that is running
```

The build goes to `mobile/ios/DerivedData/`, which Git ignores; set `IOS_DERIVED_DATA` to put it elsewhere. A job that runs a suite on another machine needs only that folder's `Build/Products`. Each `ui-suite` run ends, like a full run, by removing the app from the simulator. When the `CI` environment variable is set, as it is on GitHub's runners, a `ui-suite` run also stops about 65 of the simulator's own background services (widgets, Siri, accounts, push, Health and the like, listed in `quiet_services` in the script) before the tests start, and ends by printing the machine's load. A hosted runner has 3 CPUs and 7 GB, and the simulator's roughly 200 processes otherwise keep its load average in the hundreds, which made the first screen, a keyboard and a job's total time slow and uneven. Without `CI`, the script stops nothing and changes nothing on your Mac.

The suite list is read from the UI tests' source: a suite is a class declared on a line of its own as `final class <Name>: XCTestCase {` in `ios/TrucebearerUITests/`, so a new suite gets its own CI job with no other change. The check fails on any other line that names `XCTestCase`, apart from the helpers' `extension XCTestCase {`, and on any other class whose name ends in `Tests`, so a suite written another way cannot be left out of every job. The list is not read from the built bundle because `xcodebuild -enumerate-tests` starts a simulator and takes a minute or two.

#### The real-web suite

`RealWebUITests` is the one UI-test suite that meets the real web app. The others run against fixture pages, so a web release that renames a page, draws its header inside a shell or moves a page out of the served sheet rules passes them all and is wrong on a phone. The suite walks four screens of the real app on an empty database, signed out: the start page (its bar, its two buttons, and no header of the web app's own), "Join a game" pushing and Back returning, the first sheet of a launch showing Sign in with Close and no Back, and the Account button pushing Sign in up to "Check your email". It never signs in, creates a game or joins one. A screen is added when a mismatch between the two sides reaches a phone, not to catch every possible drift.

To run it on a Mac, start the web app and run the script. `bin/setup --skip-server` prepares the database once:

```sh
cd web && bin/setup --skip-server && bin/rails server     # in one terminal
mobile/ios/bin/ci real-web                                # in another, from the repository root
```

The suite reads the web app's origin from `TRUCEBEARER_WEB_ORIGIN`, which the script defaults to `http://127.0.0.1:3000` and passes to the test runner as `TEST_RUNNER_TRUCEBEARER_WEB_ORIGIN`, the prefix `xcodebuild` removes; each test launches the app with `-ServerOrigin <origin>`, as every UI test does, so the app holds no code for it. The script runs the checks, asks the web app for `/up` before it builds so that a missing server fails in a second, builds, runs the suite, and fails unless every test passed and none was skipped, read from the result bundle (`ios/DerivedData/Logs/real-web.xcresult`).

- **Left out of every other run.** `bin/ci ui-suites` does not list `RealWebUITests`, so no pull request job runs it. The suite skips itself when the variable is not set, so a plain `bin/ci` and Xcode need no Rails server. A new real-web test goes into this class; any other suite is listed and gets a job of its own as usual.
- **What it cannot tell.** The served rules and the bundled ones give the same presentations today, so the tests cannot say which the shell used. The scheduled run's step after the tests reads the web server's log for a request for `/native/path-configuration/v1.json`; the test runner never asks for it, so that request is the shell's.
- **The scheduled run.** `.github/workflows/mobile-real-web.yml` runs it every day on a hosted macOS runner, against the web app in the same checkout of `main`, booted in development with an empty database. A red run is the report: it blocks no pull request (it runs for a pull request only when that pull request edits the workflow file), is never a required check, and keeps the web server's log and the result bundle for 7 days. It checks the shell and the web app of one commit against each other; an older web release is the manual check's step 16.

### The manual check

The fixture tests run against small fixture pages and the real-web suite walks only four screens, so before a pull request that changes how the shell behaves, walk the real screens by hand: first in the simulator against a local `web/` server, then on an iPhone against the hosted instance. Write down what you see at each step marked **Record**, and anything that does not match `docs/navigation.md` or `docs/server.md`.

#### In the simulator, against a local server

1. In one terminal, start the web app from the repository root: `cd web`, then `bin/setup --skip-server` the first time, then `bin/rails server`. It listens on `http://localhost:3000`, which the simulator reaches as its own. Keep this terminal in view: with no mail server set up, the app writes each sign-in link and code to it. In another terminal, `curl -s http://localhost:3000/native/path-configuration/v1.json` answers the navigation rules the web app serves, a JSON document with a `rules` list. Use a web release of 0.3.2 or later (`git checkout web-v0.3.2`, or `main`): steps 4, 5 and 7 describe it. An earlier release stores no return path for Account or Create a game, so signing in ends on the start page or the offer to add a passkey (`docs/navigation.md`, "The Account button").
2. Run the app in the simulator (above). It opens `https://play.trucebearer.app` with a "Server" button in the bar. If it opens on "Can't reach http://127.0.0.1:…" instead, a UI test run in Xcode left its fixture server saved: delete the app, or tap "Change server", "Use the default" and Save. Check that the bar is the only chrome above the page: the page draws no header of its own beneath it.
3. Tap "Server". Check that the field shows `play.trucebearer.app`. Replace it with `http://localhost:3000` and tap Save. The sheet closes and the local start page loads, with the "Server" button. The server's terminal shows one `Started GET` line for `/native/path-configuration/v1.json` for the switch, as it does for each launch pointed at this server and each later switch to it: the app fetched the served rules. If that line is missing from the log, the app did not fetch the rules: **record** it.
4. Sign in with the typed code. First check the start page's own way in: a shell gets no web header, so the person icon at the right of the bar is the way to sign in. A web release that still draws the native-only row under "Join a game" also shows a "Sign in" button there; if it does, tap it: the sign-in page pushes, and Back returns. Then tap the person icon at the right of the bar, here and on a pushed page such as "Join a game": the sign-in page pushes, and one Back returns to the page you were on (`docs/navigation.md`, "The Account button"). Then tap the person icon on the start page, enter an email address, find the line with the code in the server's terminal, and type the eight digits. The "Sign in" and "Check your email" pages push. The code signs you in and the account page shows, pushed over the start page with no "Sign in" or "Check your email" page behind it (`docs/navigation.md`, "Sheets", "After a sign-in form"): one Back shows the start page, which loads fresh, with "Create a game" and the "Server" button and no Back (a release that draws the row shows "Account" in place of "Sign in" under "Join a game"). Tap the person icon: the account page pushes, and Back returns. The offer to add a passkey replaces the account page only when the web app has stored no return path, which a UI test covers; "Sign in to host a game", which stores one for Create a game, is step 7's. The row's "Account" button, where there is one, opens the account page too.
5. Try a passkey, first with the server started as in step 1, which leaves `TRUCEBEARER_IOS_APP_ID` unset. Signed in, `/sign-in` leads to the account page, so sign out first (the person icon, then "Sign out") and tap the person icon: the sign-in page shows "Passkeys work in your browser on this server, not in this app." where "Sign in with a passkey" would be. Sign in with the typed code and open the account page: its Passkeys section shows the same sentence and no "Add a passkey" link. Then stop the server, start it again with the id set, `TRUCEBEARER_IOS_APP_ID=ABCDE12345.app.trucebearer.ios bin/rails server` (the web app checks only that the setting is well formed, so any team ID passes), and quit and relaunch the app. The account page now has "Add a passkey"; sign out and tap the person icon to see "Sign in with a passkey" on the sign-in page, and sign in again. Tap "Add a passkey" (a sheet), then "Add a passkey on this device". In the simulator no system prompt appears and the page says "That was cancelled" (`docs/server.md`, "Signing in inside a shell"). "Not now" closes the sheet and returns to the start page. **Record** both halves, and stop the server and start it as in step 1 again for the steps after this one.
6. Create a game: tap "Create a game" on the start page. The form is a sheet; submitting it closes the sheet and pushes the game's host page. Back returns to the start page with the new game listed, with no pull needed, because the page loads fresh when Back reveals it. Tap "Create a game" again and close the sheet with the Close control at the right of its bar: the sheet closes and nothing reloads.
   - Cancel a Back: tap "Create a game" and close it with Close, tap "Join a game" to push, then start the Back swipe at the screen's left edge and release it before halfway. Then go Back properly: the start page still loads fresh, and the server's terminal (the `web/` server from step 1) shows a new `Started GET "/"` line for that Back (the cancelled swipe may add one too).
7. A sheet that sends you to sign in, cold and then warm. Sign out (the person icon, then "Sign out"; the start page shows "Sign in to host a game") and quit and relaunch the app, so the sheets start cold. Tap "Sign in to host a game". The sign-in page shows inside the sheet, with no person icon in the sheet's bar. "Email me a link" closes the sheet and pushes "Check your email" over the start page, and the typed code opens the Create a game sheet over the start page, signed in, with no "Sign in" or "Check your email" page behind it. Close shows the start page, with no Back (`docs/navigation.md`, "Sheets", "After a sign-in form"). In both the cold and the warm case below the sheet's bar can still read "Sign in" over the Create a game form (Issue #293). Now the sheet's web view has loaded a page, so sign out again without relaunching and tap "Sign in to host a game" a second time: the sheet closes and Sign in is pushed over the start page, with the person icon and a Back button. Tap "Email me a link" there: "Check your email" is pushed on top of Sign in. Go Back twice, first to Sign in and then to the start page, which returns with its "Server" button and loads fresh (the web server's terminal shows a new `Started GET "/"` line for it) (`docs/navigation.md`, "Sheets"). Tap "Sign in to host a game" once more, send the email, and type the code: the Create a game sheet opens over the start page, with nothing from sign-in behind it, and Close shows the start page with no Back. Last, the earlier return path wins: sign out, tap the person icon (Sign in pushes), go Back, tap "Sign in to host a game" (Sign in pushes again), and sign in: the account page lands, pushed over the start page, with one Back to it, not Create a game.
8. Join as a guest, in a game this phone holds no seat in. A phone that already holds a seat in a game, as the one that created it does, goes straight to that seat from the join code. So open `http://localhost:3000` in the Mac's browser, sign in there with another email address (its code is in the server's terminal too), create a game, and keep its host page open. In the app, tap "Join a game" on the start page, type that game's join code and take a seat. The join pages push. Without a reload, the browser's host page shows the app's power as "Not submitted": live updates reach the other side.
9. Enter orders with the picker: on the seat's orders page, tap a unit. The picker opens as a sheet, and each further step of the order pushes inside the sheet; the last choice closes it and the orders page shows the order. Close from a later step closes the whole sheet and shows the orders page, not the step before. Pull down on the orders page to reload it; pulling down on a sheet moves the sheet down, and dismisses it if you pull far enough, instead of reloading.
10. Reveal: as the host, open the host page and reveal the phase. The confirmation is a sheet. Then check "Dismiss": have a seat raise a board flag (a guest who joined that game in the Mac's browser can, on its seat page), and on the host page in the app tap "Dismiss" on the banner. The page loads in place on the same screen with "Dismissed … flag. The board is unchanged." and no banner, and one Back returns to the page the host page was pushed over, with no extra page. Raise another flag and open "Reveal orders": its sheet shows the same banner, "Dismiss" there leaves the sheet open on the confirmation with the line and no banner, and Close shows the host page (`docs/navigation.md`, "Pushing, and going back").
11. Results and history: open the results page and the game's history. Both push, and Back returns.
12. Deep in the stack, go Back until you cannot: it ends on the start page, with the "Server" button and no Back. Then follow the start page's own links, as `docs/navigation.md` says: "Create a game" opens as a sheet (step 6), while "Join a game" and the person icon's Account page push, each with its Back. The reset to the start page is exercised by a page that links to `/`, such as "Not now" in step 5; no link on the start page itself goes there.
13. Open the About page and follow its source link. It opens in Safari's in-app view, not in the shell, and its close button (Done, or an X on newer iOS) returns to the About page.
14. Change server and back: tap "Server", tap "Use the default", tap Save. The hosted start page loads. Then tap "Server", enter `http://localhost:3000`, tap Save. The local start page loads and you are still signed in, and the server's terminal shows one more `Started GET` line for `/native/path-configuration/v1.json`.
15. Stop the web server (Control-C in its terminal) and pull down to reload. The "Can't reach http://localhost:3000." screen covers the page. Start the server again and tap "Try again"; the page loads.
16. Point the app, through the Server screen, at an instance that answers 404 for `/native/path-configuration/v1.json` (check with `curl -i`). The Server screen saves only an address whose `/up` answers 200, so use an older web release, from before the rules route, or any server that answers 200 for `/up` and 404 for the rules address. The app behaves as it did against the local server, because the bundled rules are in force: "Create a game" opens as a sheet and the other pages push, as in steps 6 and 12, and no error shows anywhere.
17. Large text: in the simulator's Settings, set Accessibility > Display & Text Size > Larger Text to the largest accessibility size. Open the Server screen and, with the keyboard up and then down, in portrait and landscape, check that every control and the message can be reached by scrolling. Make the server unreachable as in step 15 and check the "Can't reach" screen the same way (`docs/server.md`, "Large text and screen readers").

#### On an iPhone, against the hosted instance

1. Set up signing and run the app on the phone (above). It opens `https://play.trucebearer.app`.
2. Walk steps 4 to 13 above on the hosted instance, with a real email address: the code arrives by email instead of in a terminal. In step 7, leave out the checks of the server's terminal. At step 8, create the other game in a computer's browser, signed in with another address, and join it from the phone.
3. At step 4, also tap the emailed link on the phone. It opens the phone's browser, not the app, because the app has no associated domains; the typed code is the way to sign in inside the app. **Record** what happens.
4. At step 5, walk only the half that matches what the hosted instance shows, since you cannot restart it with another setting, and **record** which it is and what the passkey does on a real device, as exactly as you can: the prompt, any error, and whether a passkey saved in the phone's browser for the hosted instance is offered. If adding one works, sign out and sign in with it.
5. Change server and back: point the phone at a server on your own network: with the phone on the same Wi-Fi as your Mac, run `bin/rails server -b 0.0.0.0`, find the Mac's address with `ipconfig getifaddr en0`, and enter `http://<that address>:3000` (the number, not a `.local` name: the web app in development accepts any IP address as its host but refuses a `.local` name, so `/up` would not answer and Save would say no server answered). Allow the local-network prompt the first time, then tap "Server", "Use the default" and Save to return.
6. With VoiceOver on, open "Create a game": the item at the right of the bar is read as "Close, button", and a double tap closes the sheet. Then turn the phone to landscape with a sheet open: Close is the only way out, so tap it.
7. VoiceOver on the "Can't reach" screen, on the smallest iPhone you have: turn on VoiceOver and make the server unreachable with Airplane Mode, once before launching the app and once before tapping a link in a loaded page. Check that VoiceOver moves to the message, that the page's content is not reachable, and that Back and "Server" still are. **Record** what it does.

#### Recording what you found

- Anything that differs from `docs/navigation.md` or `docs/server.md` is corrected there, as a present-tense rule, in the pull request that finds it.
- What a passkey and the typed code do on a real iPhone go in `docs/server.md`, "Signing in inside a shell", in place of its "Not yet known" sentence, and as a comment on Issue #244, which checks passkeys on a phone.
- A page that pushes but should be a sheet, or the other way round, is fixed in the bundled `path-configuration.json` with its row in `NavigationRulesTests`, in a `mobile` pull request, and in the web app's served rules, which the web side owns (a "Web request" Issue).
- Anything the web app would need to change becomes an Issue with the "Web request" template. Anything else wrong in the shell becomes a `mobile` Issue.

### Icon and colors

The app icon is rendered from the brand masters in `assets/brand/masters/`: `mark-square.svg` for the default appearance (the system rounds the corners), `ios-dark.svg` for dark and `ios-tinted.svg` for tinted, each at 1024 by 1024 pixels with no alpha channel, which an App Store icon may not have. To change it, change the master and render it again, for example `rsvg-convert -w 1024 -h 1024 assets/brand/masters/mark-square.svg -o icon.png`, then `magick icon.png -background black -alpha remove -alpha off -strip PNG24:mobile/ios/Trucebearer/Assets.xcassets/AppIcon.appiconset/AppIcon.png`.

The native bar uses the web app's brand colors: `BarBackground` is Ice (`#A7C4D4`) and `BarText`, for the title and the bar buttons, is Iron (`#22262B`), the brand tokens behind the web app's `--color-ice` and `--color-text`. The web app is light only, so the app is too (`UIUserInterfaceStyle` is `Light`), and the colors have no dark variant. Without the light lock, the status bar and the native screens would turn dark over a light page.

## License

Everything in `mobile/` is under the Mozilla Public License 2.0 (`LICENSE`), with two exceptions that the root `NOTICE` lists. The app icon images in `ios/Trucebearer/Assets.xcassets/AppIcon.appiconset/` are rendered from `assets/brand/masters/` and stay under CC BY-SA 4.0. `ios/TrucebearerUITests/Fixtures/turbo.js` is an unchanged copy of Turbo under the MIT license (`TURBO-LICENSE` beside it), used only by the UI tests. Hotwire Native is under the MIT license.
