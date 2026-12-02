# Changelog

All notable changes to the Trucebearer native shells are recorded here. The shells are not part of a release yet.

## Unreleased

### Added

- The iOS shell (#213). An iPhone app, built with Hotwire Native, that opens `https://play.trucebearer.app`. Pages push and go back, and single forms and confirmations open as sheets, by the rules in `path-configuration.json`. Its Server screen points it at another server once that server answers, and a screen offers that when the server cannot be reached. It has the Trucebearer icon in its default, dark and tinted appearances, and its bar takes the web header's colors. `ios/bin/ci` checks the license notices and the formatting and runs the unit and UI tests in a simulator.
