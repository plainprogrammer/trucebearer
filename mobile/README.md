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

It checks that every Swift file starts with the MPL-2.0 notice, checks the formatting with `swift format lint --strict`, and runs the unit and UI tests on an iPhone 17 simulator. Set `IOS_DESTINATION` to use another simulator. CI runs the same script on every pull request that touches `mobile/`.

### The manual check

The tests run against small fixture pages, not the real web app, so before a pull request that changes how the shell behaves, walk the real screens by hand: first in the simulator against a local `web/` server, then on an iPhone against the hosted instance. Write down what you see at each step marked **Record**, and anything that does not match `docs/navigation.md` or `docs/server.md`.

#### In the simulator, against a local server

1. In one terminal, start the web app from the repository root: `cd web`, then `bin/setup --skip-server` the first time, then `bin/rails server`. It listens on `http://localhost:3000`, which the simulator reaches as its own. Keep this terminal in view: with no mail server set up, the app writes each sign-in link and code to it.
2. Run the app in the simulator (above). It opens `https://play.trucebearer.app` with a "Server" button in the bar. If the UI tests have run on this simulator, one of them saved a fixture server that has since stopped, so the app opens on "Can't reach http://127.0.0.1:…" instead: tap "Change server", "Use the default" and Save (or delete the app first). Check that the bar and the web header beneath it read as one surface.
3. Tap "Server". Check that the field shows `play.trucebearer.app`. Replace it with `http://localhost:3000` and tap Save. The sheet closes and the local start page loads, with the "Server" button.
4. Sign in with the typed code: tap "Sign in to host a game", enter an email address, find the line with the code in the server's terminal, and type the eight digits. Sign-in pushes page by page and ends signed in. **Record** that it worked, or what went wrong.
5. Try a passkey: accept the offer to add one after signing in, or open the account page and add one (a sheet). Then sign out and try to sign in with it. **Record** what happens: whether the passkey prompt appears, fails, or is not offered at all. Sign in with the typed code again if it did not work.
6. Create a game: tap "Create a game" on the start page. The form is a sheet; submitting it closes the sheet and shows the game's host page.
7. A sheet that sends you to sign in: go back to the start page, so "Create a game" shows. In a second terminal in `web/`, end every session with `bin/rails runner 'Session.delete_all'`. Now tap "Create a game". `/games/new` opens as a sheet and the web app sends the signed-out person to sign in. **Record** what the shell does: whether sign-in shows in the sheet, pushes behind it, or something else, and where you end up after signing in again with the typed code.
8. Join as a guest: from the host page, note the join code, go back to the start page, tap "Join a game" and type the code, then take a seat. The join pages push.
9. Enter orders with the picker: on the seat's orders page, tap a province. The picker opens as a sheet; choosing an order closes it and the orders page shows the order. Pull down on the orders page to reload it; pulling down on a sheet dismisses the sheet instead.
10. Reveal: as the host, open the host page and reveal the phase. The confirmation is a sheet.
11. Results and history: open the results page and the game's history. Both push, and Back returns.
12. Deep in the stack, tap the header's "Trucebearer" link. The stack resets to the start page, with the "Server" button and no Back.
13. Open the About page and follow its source link. It opens in Safari's in-app view, not in the shell, and Done returns to the app.
14. Change server and back: tap "Server", tap "Use the default", tap Save. The hosted start page loads. Then tap "Server", enter `http://localhost:3000`, tap Save. The local start page loads and you are still signed in.
15. Stop the web server (Control-C in its terminal) and pull down to reload. The "Can't reach http://localhost:3000." screen covers the page. Start the server again and tap "Try again"; the page loads.

#### On an iPhone, against the hosted instance

1. Set up signing and run the app on the phone (above). It opens `https://play.trucebearer.app`.
2. Walk steps 4 to 13 above on the hosted instance, with a real email address: the code arrives by email instead of in a terminal. Skip step 7, which needs the server's console. Join as a guest from the phone itself, as in the simulator.
3. At step 4, also tap the emailed link on the phone. It opens the phone's browser, not the app, because the app has no associated domains; the typed code is the way to sign in inside the app. **Record** what happens.
4. At step 5, **record** what the passkey does on a real device, as exactly as you can: the prompt, any error, and whether a passkey saved in the phone's browser for the hosted instance is offered.
5. Change server and back: point the phone at a server on your own network: with the phone on the same Wi-Fi as your Mac, run `bin/rails server -b 0.0.0.0`, find the Mac's address with `ipconfig getifaddr en0`, and enter `http://<that address>:3000` (the number, not a `.local` name: the web app in development accepts any IP address as its host but refuses a `.local` name, so `/up` would not answer and Save would say no server answered). Allow the local-network prompt the first time, then tap "Server", "Use the default" and Save to return.

#### Recording what you found

- What a sheet does when its page redirects to sign-in goes in `docs/navigation.md`, "Not yet known", rewritten as a present-tense rule.
- What a passkey and the typed code do inside the shell go in `docs/server.md`, "Not yet known", the same way, and as a comment on Issue #217, which decides passkeys and app links in the shells.
- A page that pushes but should be a sheet, or the other way round, is fixed in `path-configuration.json` with its row in `NavigationRulesTests`, in a `mobile` pull request.
- Anything the web app would need to change becomes an Issue with the "Web request" template. Anything else wrong in the shell becomes a `mobile` Issue.

### Icon and colors

The app icon is rendered from the brand masters in `assets/brand/masters/`: `mark-square.svg` for the default appearance (the system rounds the corners), `ios-dark.svg` for dark and `ios-tinted.svg` for tinted, each at 1024 by 1024 pixels with no alpha channel, which an App Store icon may not have. To change it, change the master and render it again, for example `rsvg-convert -w 1024 -h 1024 assets/brand/masters/mark-square.svg -o icon.png`, then `magick icon.png -background black -alpha remove -alpha off -strip PNG24:mobile/ios/Trucebearer/Assets.xcassets/AppIcon.appiconset/AppIcon.png`.

The native bar uses the web header's colors, so the two read as one surface: `BarBackground` is Ice (`#A7C4D4`) and `BarText`, for the title and the bar buttons, is Iron (`#22262B`), the brand tokens behind the header's `--color-ice` and `--color-text`. The web app is light only, so the app is too (`UIUserInterfaceStyle` is `Light`), and the colors have no dark variant. Without the light lock, the status bar and the native screens would turn dark over a light page.

## License

Everything in `mobile/` is under the Mozilla Public License 2.0 (`LICENSE`), with two exceptions that the root `NOTICE` lists. The app icon images in `ios/Trucebearer/Assets.xcassets/AppIcon.appiconset/` are rendered from `assets/brand/masters/` and stay under CC BY-SA 4.0. `ios/TrucebearerUITests/Fixtures/turbo.js` is an unchanged copy of Turbo under the MIT license (`TURBO-LICENSE` beside it), used only by the UI tests. Hotwire Native is under the MIT license.
