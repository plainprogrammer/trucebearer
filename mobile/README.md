# Trucebearer native shells

The native apps for Trucebearer, built with Hotwire Native. Each one shows the web app's pages and adds native navigation around them. The iOS shell is in `ios/`; the Android shell comes next (`android/README.md`).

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

### Icon and colors

The app icon is rendered from the brand masters in `assets/brand/masters/`: `mark-square.svg` for the default appearance (the system rounds the corners), `ios-dark.svg` for dark and `ios-tinted.svg` for tinted, each at 1024 by 1024 pixels with no alpha channel, which an App Store icon may not have. To change it, change the master and render it again, for example `rsvg-convert -w 1024 -h 1024 assets/brand/masters/mark-square.svg -o icon.png`, then `magick icon.png -background black -alpha remove -alpha off -strip PNG24:mobile/ios/Trucebearer/Assets.xcassets/AppIcon.appiconset/AppIcon.png`.

The native bar uses the web header's colors, so the two read as one surface: `BarBackground` is Ice (`#A7C4D4`) and `BarText`, for the title and the bar buttons, is Iron (`#22262B`), the brand tokens behind the header's `--color-ice` and `--color-text`. The web app is light only, so the app is too (`UIUserInterfaceStyle` is `Light`) and the colors have no dark variant; otherwise the bar, the status bar and the native screens would turn dark over a light page.

## License

Everything in `mobile/` is under the Mozilla Public License 2.0 (`LICENSE`), with two exceptions that the root `NOTICE` lists. The app icon images in `ios/Trucebearer/Assets.xcassets/AppIcon.appiconset/` are rendered from `assets/brand/masters/` and stay under CC BY-SA 4.0. `ios/TrucebearerUITests/Fixtures/turbo.js` is an unchanged copy of Turbo under the MIT license (`TURBO-LICENSE` beside it), used only by the UI tests. Hotwire Native is under the MIT license.
