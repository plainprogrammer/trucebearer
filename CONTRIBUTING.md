# Contributing to Trucebearer

Thank you for helping. There is no contributor agreement to sign and no sign-off line to add. Open a pull request.

## How your contribution is licensed

A contribution is licensed under the nearest `LICENSE` file at or above the file it changes. There are two exceptions. Brand artwork (the logo, wordmark and icons) stays CC BY-SA 4.0 wherever it is copied, including into `web/`, `mobile/` and `site/`. The other is the one reference copy of the DATC in `adjudicator/docs/reference/`, which keeps its author's own license (see `NOTICE`). This is the same "inbound = outbound" rule that GitHub's Terms of Service already apply to every repository that states a license.

| Folder | License |
|---|---|
| `web/` | AGPL-3.0-or-later, with the additional term in `web/NOTICE` |
| `adjudicator/` | AGPL-3.0-or-later, except the DATC reference copy (see `NOTICE`) |
| `mobile/` (the native app shells) | MPL-2.0, except the app icon copies (CC BY-SA 4.0) and the copy of Turbo in the test fixtures (MIT); see `NOTICE` |
| `assets/`, `docs/` | CC BY-SA 4.0 |
| `guide/` | CC BY-SA 4.0, except `guide/capture/` (the scripts that film the app), which is AGPL-3.0-or-later |
| `site/` | CC BY-SA 4.0, except `site/assets/js/`, `site/assets/css/demo.css` and `site/spec/`, which are AGPL-3.0-or-later, and the two font files (SIL Open Font License 1.1) and five glyphs (MIT); see `NOTICE` |
| Root files | AGPL-3.0-or-later |

By opening a pull request you confirm that you have the right to contribute the work under that license. You keep the copyright in what you write.

## Before you start

- Read `AGENTS.md` at the root and in the folder you are working in. The rules there apply to people as well as agents.
- A pull request changes one side only: `adjudicator/`, `web/`, `guide/`, `mobile/` or `site/`. Root files, `docs/`, `.github/` and license files go in pull requests of their own.
- Never copy text from the game's rulebook or from the DATC document. Write explanations in your own words and cite section numbers. The one exception is the unmodified reference copy of the DATC at `adjudicator/docs/reference/datc-v3.4.html`, which is for reading only: quotes from it stay forbidden everywhere else, and no other copy of the DATC may be added.
- Don't copy or translate code from other engines. Read them as references only.
- Write the test first, with the side's own test framework: RSpec on the Ruby sides, Swift Testing and XCUITest in `mobile/ios/`.

## Questions

Open an Issue, or write to james@thomps.onl.
