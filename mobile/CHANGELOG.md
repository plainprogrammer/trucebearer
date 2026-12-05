# Changelog

All notable changes to the Trucebearer native shells are recorded here. The shells are not part of a release yet.

## Unreleased

### Added

- The iOS shell (#213). An iPhone app, built with Hotwire Native, that opens `https://play.trucebearer.app`. Pages push and go back, and single forms and confirmations open as sheets, by the rules in `path-configuration.json`. Its Server screen points it at another server once that server answers, and a screen offers that when the server cannot be reached. It has the Trucebearer icon in its default, dark and tinted appearances, and its bar takes the web app's brand colors. `ios/bin/ci` checks the license notices and the formatting and runs the unit and UI tests in a simulator.
- The iOS shell asks the server it is pointed at for its navigation rules (#222), at launch and on each server switch, and uses them in place of the bundled ones. A server that does not serve them, or whose answer is not a rules document, leaves the bundled `path-configuration.json` in force. No served copy is stored.

### Changed

- The manual check and the navigation notes (#223) no longer assume the web app draws its own header inside a shell. The check looks at the "Sign in" / "Account" button the start page carries instead, and goes Back to the start page instead of tapping the header's "Trucebearer" link. The start page's reset rule is now explained as protection against an older web release's header link.
