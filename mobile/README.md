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

## License

Everything in `mobile/` is under the Mozilla Public License 2.0 (`LICENSE`). Hotwire Native is under the MIT license.
