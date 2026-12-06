# Changelog

All notable changes to the Trucebearer native shells are recorded here. The shells are not part of a release yet.

## Unreleased

### Added

- A Close control on every sheet (#233). The system's Close item sits at the right of the bar on each sheet and on each step a sheet pushes inside itself, and dismisses the whole sheet. VoiceOver reads it as "Close, button", and on an iPhone turned to landscape, where a sheet fills the screen and cannot be swiped away, it is the way out.
- The Account button (#220). A person icon in the native bar of the start page and of every page that pushes opens Account when signed in and Sign in when not, so "Sign in" and "Account" are one tap away from anywhere in a game. Sheets have no button.
- The iOS shell (#213). An iPhone app, built with Hotwire Native, that opens `https://play.trucebearer.app`. Pages push and go back, and single forms and confirmations open as sheets, by the rules in `path-configuration.json`. Its Server screen points it at another server once that server answers, and a screen offers that when the server cannot be reached. It has the Trucebearer icon in its default, dark and tinted appearances, and its bar takes the web app's brand colors. `ios/bin/ci` checks the license notices and the formatting and runs the unit and UI tests in a simulator.
- The iOS shell asks the server it is pointed at for its navigation rules (#222), at launch and on each server switch, and uses them in place of the bundled ones. A server that does not serve them, or whose answer is not a rules document, leaves the bundled `path-configuration.json` in force. No served copy is stored.

### Changed

- `docs/navigation.md` and the manual check (#278) (and `docs/server.md`) describe the typed code, the emailed link's confirmation and "Sign out" as Turbo forms: each ends as a visit, and one that ends on the start page resets the stack to it, with no Back. The manual check says what the start page shows with and without the web app's native-only "Sign in" / "Account" row.
- `ios/bin/ci` can build once and run one UI-test suite against that build (#263), so CI can run the suites in parallel jobs: `bin/ci build`, `bin/ci ui-suites` and `bin/ci ui-suite <Name>`. With no arguments it runs everything, as before. The suite list is read from the UI tests' source, and the checks fail on a test class written in a form the list would miss.
- The iOS UI tests (#262) dismiss sheets by tapping the Close control, which does not fail on a loaded machine the way dragging the sheet down sometimes did. Two tests keep the swipe.
- The UI test that a server's served rules do not follow the person to another server (#265) is shorter. It no longer opens a sheet on the first server, with its drag-dismiss, and it checks only the page that tells the two rule sets apart (New game: a push under the served rules, a sheet under the bundled ones). It was red on `main` on a loaded CI runner, where the wait after the server switch took two minutes in one green run and timed out in the red ones; the shorter test lowers that exposure and does not remove it. "Second page" turning back from a sheet to a push after a switch is checked by the unit tests of the rules loader instead. The app is unchanged.
- The iOS tests (#232) share no preferences and leave none on the simulator: the store and form tests use in-memory defaults, and the scheme's Test action removes the app from the test destination afterwards, so a server a UI test saved no longer makes the next launch open on "Can't reach". The UI tests no longer rely on the English "Clear text" button and pass on a simulator set to another language. A unit test fails if the health check's session starts to use a cache or cookies, or gets more than ten seconds in total.
- The manual check and the navigation notes (#223) no longer assume the web app draws its own header inside a shell. The check looks at the "Sign in" / "Account" button the start page carries instead, and goes Back to the start page instead of tapping the header's "Trucebearer" link. The start page's reset rule is now explained as protection against an older web release's header link.

### Fixed

- Sign in keeps a way back when a sheet sends a signed-out person to it (#258). Tapping "Create a game" a second time, once the sheet had loaded a page, replaced the start page with Sign in, which had no Back and no "Server" button. Sign in is now pushed over the page the sheet opened from, so Back returns to it. The first tap, where the sheet itself shows Sign in, is unchanged, and so is every other redirect.
- The "Can't reach" screen and the Server screen (#230) work at the largest accessibility text size on a small phone, in portrait and landscape, and VoiceOver is told when the "Can't reach" screen appears.
- The page a sheet was opened from no longer comes back stale (#233). After a form in a sheet finishes on another page, as creating a game does, Back shows the start page with the new game in it, without pulling down. The page loads fresh once, the next time Back reaches it after a push.
