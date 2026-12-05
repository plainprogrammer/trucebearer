# Native Account button Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A trailing bar button on the start page and every pushed page that opens `/account`, which the web app resolves to Account or Sign in.

**Architecture:** One `HotwireWebViewController` subclass carries the button and a closure; `StartPageViewController` subclasses it and keeps only its "Server" button. `ShellCoordinator.handle(proposal:)` picks the controller by the proposal's context. `ServerAddress` supplies the target URL.

**Tech Stack:** Swift 6, UIKit, Hotwire Native iOS 1.3.1, Swift Testing (unit), XCUITest (UI) against the fixture server.

**Spec:** `mobile/docs/specs/220-native-account-button/spec.md`

## Global Constraints

- Every `.swift` file starts with the three-line MPL-2.0 notice (`mobile/AGENTS.md`). New files get it.
- Swift 6 language mode; `swift format lint --strict` must pass (`swift format --in-place --recursive ios` fixes most findings), run from `mobile/`.
- No bridge component, no JavaScript evaluation, no new request, no change to `web/`, no test-only code in the app: tests change the app only through launch arguments (this feature needs none).
- Button: trailing side, SF Symbol `person.crop.circle`, `accessibilityLabel` "Account", `accessibilityIdentifier` "account-button". Same label signed in or out.
- No button on a sheet (a proposal whose `context` is `.modal`), none on the native Server screen.
- Targeted test runs use only the simulator iPhone 18 Pro: `xcodebuild test -project mobile/ios/Trucebearer.xcodeproj -scheme Trucebearer -destination "platform=iOS Simulator,name=iPhone 18 Pro" -only-testing:<Target/Suite>` with `-derivedDataPath` inside the worktree's ignored build area. A full `ios/bin/ci` run needs a slot from the coordinator.
- Keep edits to shared files small: `ShellCoordinator.swift`, the UI-test helpers, `navigation.md`, `README.md`, `CHANGELOG.md` are edited by other workers too.
- Never cite a spec number in code or system docs; point at the document and section.

## Review Focus

- A server switch: the button must open `/account` on the *new* server, never the old one (Task 1 test with a custom origin and port; Task 2 coordinator reads `store.current` at tap time).
- Tapping Account while Account is on top: one page, no stack growth (Task 2 test).
- Tapping Account on the Sign in page: stays one Sign in page (Task 3 test).
- A sheet's own bar has no button although the start page beneath it does (Task 3 test).
- Signed out redirect leaves one page, so one Back returns to where the person was (Task 3 test).

---

### Task 1: The account address

**Files:**
- Modify: `mobile/ios/Trucebearer/Server/ServerAddress.swift` (beside `startURL`, line 73)
- Test: `mobile/ios/TrucebearerTests/ServerAddressTests.swift`

**Interfaces:**
- Produces: `ServerAddress.accountURL: URL`, the origin followed by `/account`.

- [ ] **Step 1: Write the failing test** in `ServerAddressTests`, `@Test func accountURLIsTheOriginFollowedByAccount()` with `#expect` on three addresses built with `try ServerAddress(userInput:)`: `play.example.org` gives `https://play.example.org/account`; `http://localhost:3000` gives `http://localhost:3000/account`; `play.example.org:8443` gives `https://play.example.org:8443/account`.
- [ ] **Step 2: Run** `-only-testing:TrucebearerTests/ServerAddressTests`. Expected: build FAIL, `accountURL` not defined.
- [ ] **Step 3: Implement** `var accountURL: URL { url(path: "/account") }` next to `startURL`, with a one-line doc comment saying the web app resolves it to Account or Sign in (`docs/navigation.md`, "The Account button").
- [ ] **Step 4: Run** the same command. Expected: PASS.
- [ ] **Step 5: Commit** "Add the account address to ServerAddress".

### Task 2: The button on the start page and pushed pages

**Files:**
- Create: `mobile/ios/Trucebearer/Shell/ShellPageViewController.swift`
- Modify: `mobile/ios/Trucebearer/Shell/StartPageViewController.swift`, `mobile/ios/Trucebearer/Shell/ShellCoordinator.swift` (`handle(proposal:)` and one new method)
- Create: `mobile/ios/TrucebearerUITests/Fixtures/account.html`, `mobile/ios/TrucebearerUITests/Fixtures/sign-in.html`
- Modify: `mobile/ios/TrucebearerUITests/FixtureResponder.swift` (routes), `mobile/ios/TrucebearerUITests/ShellNavigationUITests.swift`

**Interfaces:**
- Consumes: `ServerAddress.accountURL` (Task 1).
- Produces:
  - `class ShellPageViewController: HotwireWebViewController` with `init(url: URL, onAccount: @escaping () -> Void)`; `viewDidLoad` sets `navigationItem.rightBarButtonItem`; `StartPageViewController` and any later page controller subclass it.
  - `StartPageViewController.init(url: URL, onAccount: @escaping () -> Void, onServer: @escaping () -> Void)`.
  - `ShellCoordinator.showAccount()` routes `store.current.accountURL` through the coordinator's `navigator` property.

- [ ] **Step 1: Add the fixture pages** `account.html` (title and `<h1>` "Account") and `sign-in.html` ("Sign in"), copies of `page.html` with those titles, and register `/account` and `/sign-in` in `FixtureResponder.routes` with `html` type like `/page`. Update the type's doc comment to list them.
- [ ] **Step 2: Write the failing UI tests** in `ShellNavigationUITests`, each using `launchAgainstFixture()`:
  - `testStartPageCarriesTheAccountAndServerButtons`: `app.navigationBars["Fixture start"].buttons["account-button"]` exists, its `label` is "Account", and `server-button` exists.
  - `testAccountButtonOpensAccountAndBackReturns`: tap `account-button` on the start page; `app.navigationBars["Account"]` appears (timeout 15); tap its `BackButton`; the start bar and `server-button` reappear.
  - `testAccountButtonOnAPushedPage`: tap link "Second page"; in `app.navigationBars["Second page"]` the `account-button` exists; tap it; the "Account" bar appears; tap `BackButton`; the "Second page" bar appears.
  - `testTappingAccountOnAccountStaysOnOnePage`: from the start page open Account, tap `account-button` again, wait until `server.log` shows a second `GET /account`, then tap `BackButton`: the start bar appears (so no second Account page was stacked). `launchAgainstFixture` must return the server too: change its return to `(app: XCUIApplication, server: FixtureServer)` and update the three existing callers (small edit).
- [ ] **Step 3: Run** `-only-testing:TrucebearerUITests/ShellNavigationUITests`. Expected: the four new tests FAIL (no `account-button`); the existing ones PASS.
- [ ] **Step 4: Implement** `ShellPageViewController` (the notice, `import HotwireNative`, `import UIKit`): stores `onAccount`; `viewDidLoad` calls super and sets `navigationItem.rightBarButtonItem` to a `UIBarButtonItem(image: UIImage(systemName: "person.crop.circle"), primaryAction: UIAction { [weak self] _ in self?.onAccount() })` with `accessibilityLabel` "Account" and `accessibilityIdentifier` "account-button"; the `@available(*, unavailable) init?(coder:)` pattern from `StartPageViewController`. Make `StartPageViewController` subclass it, taking `onAccount` and `onServer`, keeping only the Server button. In `ShellCoordinator`: add `func showAccount()` (`navigator?.route(store.current.accountURL)`), and in `handle(proposal:)` return the start controller for the start URL (passing `onAccount` and `onServer` closures with `[weak self]`), `.accept` when `proposal.context == .modal`, else `.acceptCustom(ShellPageViewController(url: proposal.url) { [weak self] in self?.showAccount() })`. Update the class doc comments (the start page's no longer says it is the only page with a bar button).
- [ ] **Step 5: Run** the same command, then `swift format lint --strict --recursive ios` from `mobile/`. Expected: all PASS, lint clean. If the symbol's tint is not `BarText`, set `tintColor` the way the Server button gets it (check by screenshot in Task 5).
- [ ] **Step 6: Commit** "Add the Account button to the start page and pushed pages".

### Task 3: Signed out, and the sheet

**Files:**
- Modify: `mobile/ios/TrucebearerUITests/FixtureResponder.swift`, `mobile/ios/TrucebearerUITests/FixtureServer.swift`, `mobile/ios/TrucebearerUITests/ShellNavigationUITests.swift`

**Interfaces:**
- Consumes: `launchAgainstFixture()` returning `(app, server)` (Task 2).
- Produces: `FixtureServer.signedOut: Bool` and `FixtureResponder.signedOut: Bool`, lock-protected like `healthStatus`. While true, `GET /account` answers `303 See Other` with `Location: /sign-in` and no body. `launchAgainstFixture(signedOut: Bool = false)` sets it before the app launches.

- [ ] **Step 1: Write the failing UI tests**:
  - `testSignedOutAccountRedirectReplacesInsteadOfPushing`: `launchAgainstFixture(signedOut: true)`; tap `account-button`; `app.navigationBars["Sign in"]` appears; tap its `BackButton`; the "Fixture start" bar appears and `server-button.isHittable` (one Back, so the transient `/account` page was replaced, not stacked).
  - `testTappingAccountOnSignInStaysOnOnePage`: signed out; open Sign in as above; tap `account-button` on it; wait until `server.log` holds a second `GET /account`; the "Sign in" bar exists; tap `BackButton`; the start bar appears.
  - `testASheetHasNoAccountButton`: tap link "New game"; `let sheet = app.navigationBars["New game"]` appears; `XCTAssertFalse(sheet.buttons["account-button"].exists)` (asserted on the sheet's own bar, because the start bar beneath it keeps its button).
- [ ] **Step 2: Run** `-only-testing:TrucebearerUITests/ShellNavigationUITests`. Expected: build FAIL (`signedOut` undefined).
- [ ] **Step 3: Implement** the `signedOut` properties and the 303 branch in `FixtureResponder.respond` (a `location` parameter on `response(status:type:body:)` that adds a `Location` header; reason "See Other" for 303), and the `signedOut: Bool = false` parameter on `launchAgainstFixture`. Update the responder's doc comment.
- [ ] **Step 4: Run** the same command. Expected: all PASS, including the sheet test with no change to app code (the app already treats modal proposals with `.accept`).
- [ ] **Step 5: Run** `swift format lint --strict --recursive ios` from `mobile/`. Expected: clean.
- [ ] **Step 6: Commit** "Test the Account button signed out and on a sheet".

### Task 4: Doc comments that still mention the web header

Asked for by the #223 worker, whose docs change leaves two Swift comments describing the bar and the start page in terms of the web header a shell's pages no longer draw. Comment-only, so no test; the check is the lint and a grep.

**Files:**
- Modify: `mobile/ios/Trucebearer/AppDelegate.swift:23` (the doc comment on `styleNavigationBars`), `mobile/ios/Trucebearer/Shell/StartPageViewController.swift` (its type doc comment, rewritten in Task 2; this task confirms no mention of the web header or its "Trucebearer" link remains)

- [ ] **Step 1:** Reword the `styleNavigationBars` comment to say the bar takes the colors the web header has in a browser, so the app's bar and the web app's pages read as one surface (`mobile/README.md`, "Icon and colors"); it must not say a header sits beneath the bar. Merge `origin/main` first if the #223 change has landed, and match the wording it settles on in `docs/navigation.md` and `README.md`.
- [ ] **Step 2:** Run `grep -rn "web header" mobile/ios` and confirm every remaining hit is about colors, not about a link or a header the shell's pages show.
- [ ] **Step 3:** Run `swift format lint --strict --recursive ios` from `mobile/`. Expected: clean.
- [ ] **Step 4: Commit** "Reword the doc comments that mention the web header".

---

### Task 5: Walk it in the simulator

Done by the supervising agent, not an implementer. No code unless it finds a bug (a bug starts with a failing test).

- [ ] **Step 1:** Start `web/` locally as the README's manual check says (read-only use of `web/`; the ignored local database files it makes are not committed), run the app on iPhone 18 Pro pointed at `http://localhost:3000`.
- [ ] **Step 2:** Walk README steps 3, 4, 6, 7 and 12 and, new: signed out, tap the button from the start page and from a pushed page (Join a game): Sign in shows and Back returns. Signed in: Account shows. A sheet ("Create a game") has no button.
- [ ] **Step 3:** Walk the warm-sheet redirect: end every session (`bin/rails runner 'Session.delete_all'` in `web/`), open "Create a game" twice (the second time the sheet's web view is warm). **Record** whether the Sign in page shows inside the sheet with no button or replaces the page below with the button, for each of the two taps.
- [ ] **Step 4:** Take screenshots (start page with both buttons, Account from a pushed page, a sheet without it) and a short GIF of the tap and Back; keep them in the scratchpad for the PR (`pr-media` branch, `pr-media/<PR number>/`).
- [ ] **Step 5:** Note on the commit log nothing; keep the observations for Task 6.

### Task 6: Documents, retire the spec

**Files:**
- Modify: `mobile/docs/navigation.md`, `mobile/docs/android.md`, `mobile/README.md`, `mobile/CHANGELOG.md`
- Delete: `mobile/docs/specs/220-native-account-button/` (spec and this plan)

- [ ] **Step 1: `navigation.md`:** add a rule "The Account button" under "Pushing, and going back" (or its own section above "Sheets"), in present-tense facts with reasons: what it is and where (trailing, start page and every pushed page, not on sheets or the Server screen); the fixed target `/account` and why one button is enough (signed out it redirects to Sign in, signed in `/sign-in` redirects to Account, both resolved by the web app, so the shell holds no account state); the button follows the screen not the page loaded in it, with what Task 5 recorded for the cold and warm sheet redirect; tap on Account or on Sign in leaves one page (library's own stack behavior); after signing in the person lands where the web app sends a fresh sign-in, not on Account; an instance that still draws its header shows its own link beside the button and the shell hides nothing. Correct the two sentences the button falsifies: the opening line ("a shell's own navigation code goes no further than the start page's Server button, switching servers and the "Can't reach" screen") and the "Sign out" note (the start page there has the Account button but no "Server" button). Write nothing about a sheet close control and do not cite Issue numbers except web Issue #253 for the landing.
- [ ] **Step 2: `android.md`:** one line: the Android shell carries the same button as a trailing top-bar action on the same screens, with the same fixed target.
- [ ] **Step 3: `README.md`:** in the manual check, mention the Account button in step 4's end ("the start page shows the Account button, and "Account" and the "Server" button") and add the signed-out Sign in tap and the warm-sheet redirect from Task 5 as a short step; keep the edit small.
- [ ] **Step 4: `CHANGELOG.md`:** one line under Unreleased, "Added": the Account button (#220): a button in the native bar of the start page and every pushed page opens Account when signed in and Sign in when not.
- [ ] **Step 5:** `git rm -r mobile/docs/specs/220-native-account-button`. Run `grep -rn "220-native\|spec" mobile/docs mobile/ios` to confirm nothing cites the spec folder.
- [ ] **Step 6: Commit** "Fold the Account button rules into navigation.md".

### Task 7: Verify and ship (supervising agent)

- [ ] Opus read-only implementation review of the diff; fix what it finds.
- [ ] Ask for a CI slot, run `mobile/ios/bin/ci` on iPhone 17 and release the slot with the SHA and result.
- [ ] Push, open a draft PR with the template (`mobile/` only), screenshots and GIF on `pr-media`, the Verification section, the note that the Issue's "any screen" was narrowed to pushed pages by the maintainer, and the two web Issues (#252, #253). Wait for GitHub CI green, `gh pr ready`, add the assignee, then `worker_done`.
