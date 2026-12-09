# Real-web UI tests on a schedule: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** A scheduled workflow boots `web/` on a macOS runner and runs four UI tests through its real screens, ending red on a mismatch and blocking no pull request.

**Architecture:** One new UI-test suite, `RealWebUITests`, in the existing UI-test bundle, reads the web app's origin from the test runner's environment and launches the app with `-ServerOrigin`. `bin/ci` gains a `real-web` mode and leaves the suite out of `ui-suites`. A separate root pull request adds the workflow, which boots `web/` and calls `bin/ci real-web`.

**Tech Stack:** Swift and XCUITest, POSIX sh (`bin/ci`), GitHub Actions on `xcode-27`, Ruby (the web app, unchanged).

**Spec:** `mobile/docs/specs/209-ui-tests-real-web/spec.md`

## Global Constraints

- Never change `web/` or add test-only code to the app. The scheme's Test action keeps `-ServerOrigin http://127.0.0.1:59999`.
- Two pull requests, one side each: `mobile/209-ui-tests-real-web` (tests, `bin/ci`, `mobile/` docs) and `repo/209-scheduled-ios-workflow` (workflow, `docs/repository-layout.md`). The mobile one merges first. Neither is marked ready before then if it would fail: the root one is a draft until the mobile one is on `main`, and its suite step is expected to fail until then (say so in its body).
- Every `.swift` file starts with the three-line MPL-2.0 notice. `swift format lint --strict` must pass.
- Test first. Never name anything after "Diplomacy" or "Dip". "Trucebearer" is one word. No copied rules text.
- Simulator: always `IOS_DESTINATION="platform=iOS Simulator,id=70316AC3-C7F6-4FB5-8C80-EB08CB9A9612"`. A full `bin/ci` needs a slot from the coordinator (`ask`, then "slot released" with the SHA and result). Targeted runs need none. Never run two test runs at once.
- Local web for development: `cd web && bin/rails server -b 127.0.0.1 -p 3209 -P tmp/pids/server-3209.pid` (already running from the probe; `curl http://127.0.0.1:3209/up` answers 200). Never edit `web/`.
- Timeouts come from `FirstScreen.swift`: `firstScreenTimeout` 120, `pageTimeout` 45, `controlTimeout` 20.
- One git operation per shell call; commit messages end with the attribution line the session gives (`Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`), and each PR body ends with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.

## Review Focus

- A launch where `TRUCEBEARER_WEB_ORIGIN` never arrives: the suite skips, and `bin/ci real-web` must end red on the result bundle (Task 2).
- A web server that is down or slow to start: `bin/ci real-web` fails in a second with a message naming the address, and a test whose server died mid-run says so instead of reporting a missing screen (Tasks 1 and 2).
- A second test run against the same long-lived server: the sign-in address is unique per run, so the rate limit never trips (Task 1).
- A new suite added by someone else still gets a PR CI job, and a plain `bin/ci` and `bin/ci build` still need no Rails server (Tasks 2 and 3).
- A stale result bundle from an earlier run is never read (Task 2).

---

## Mobile pull request (`mobile/209-ui-tests-real-web`)

### Task 1: The `RealWebUITests` suite

**Files:**
- Create: `mobile/ios/TrucebearerUITests/RealWebUITests.swift`

**Interfaces:**
- Consumes: from `ShellUITestHelpers.swift`, `launch(on: String) -> XCUIApplication`, `dismissSheet`-style identifiers `sheet-close-button`, `server-button`, `account-button`, and `BackButton`; from `FirstScreen.swift`, `waitForFirstScreen(_:in:server:)` (pass `server: nil`) and the three timeouts.
- Produces: `final class RealWebUITests: XCTestCase` with exactly four tests named below, and the environment variable name `TRUCEBEARER_WEB_ORIGIN`, which Task 2 passes as `TEST_RUNNER_TRUCEBEARER_WEB_ORIGIN`. Task 2 counts the tests by the lines `  func test` in this file, so every test starts that way and no helper does.

- [ ] **Step 1: Write the suite, test first.** The class line is exactly `final class RealWebUITests: XCTestCase {`. `setUpWithError` sets `continueAfterFailure = false`, throws `XCTSkip` through `XCTSkipUnless` when the environment has no `TRUCEBEARER_WEB_ORIGIN`, then asks the server for `GET <origin>/up` from the runner's own process (a private copy in this file of the ephemeral-`URLSession`, 5 s-timeout request that `FirstScreen.swift`'s private `probe` makes; do not change `FirstScreen.swift`) and throws a plain error (`struct ServerDown: Error, CustomStringConvertible`) whose description is `"No web app answers at <origin>/up: <result>"`, unless it is 200, so no test body runs and the failure names the server. Four tests, each launching with `launch(on: origin)` and waiting with `waitForFirstScreen(app.navigationBars["Trucebearer"], in: app, server: nil)`:
  - `testTheStartPageHasNoHeaderOfItsOwn`: the bar has `server-button` and `account-button`; `app.webViews.links["Join a game"]` and `["Sign in to host a game"]` are waited for (`pageTimeout`) and only then `app.webViews.links["Trucebearer"]` and `app.webViews.links["Sign in"]` are asserted absent, so the absence is not just a page that has not loaded.
  - `testJoinAGamePushesAndBackReturns`: tapping the "Join a game" link shows `app.navigationBars["Join a game"]` with its `BackButton`; tapping Back shows the start page's `server-button`.
  - `testTheFirstSheetShowsSignInWithClose`: tapping "Sign in to host a game" shows `app.buttons["sheet-close-button"]` and the Sign in page's `app.webViews.buttons["Email me a link"]`, and `app.buttons["BackButton"]` does not exist (the page, not the bar title: a sheet's bar title after a redirect is another Issue's, #293). The sheet is closed with the existing `dismissSheet(_:in:)` on the bar found as `app.navigationBars.containing(.button, identifier: "sheet-close-button").firstMatch` (as `SignInRedirectUITests.swift` finds it), and the start page's `server-button` shows again. Add a comment that it is the first sheet of a fresh launch, which shows the redirect inside the sheet, and a later tap would push Sign in (`mobile/docs/navigation.md`, "Sheets").
  - `testSignInReachesCheckYourEmail`: tapping `account-button` shows `app.navigationBars["Sign in"]` with a `BackButton`; the field `app.webViews.textFields["Email address"]` takes `real-web-<UUID lowercase>@example.com` (`typeText`); `app.webViews.buttons["Email me a link"]` is tapped; `app.navigationBars["Check your email"]` shows with `app.webViews.textFields["Code from the email"]`; Back from it waits for `app.navigationBars["Sign in"]`, Back from that shows the start page's `server-button`. **The keyboard:** tap the email field before `typeText`; after typing, dismiss the software keyboard by tapping the form's heading (`app.webViews.staticTexts["Sign in"]`'s first match) before tapping "Email me a link", so the button is never under it, whether or not the Mac's hardware keyboard is connected. Step 3 is run once with I/O > Keyboard > Connect Hardware Keyboard turned off, which is how a runner behaves (`LargeTextUITests.swift` explains the difference).
  Every wait uses the named timeouts. Each `XCTAssert` carries a message naming the screen it waited for.

- [ ] **Step 2: Run it with no origin, then with a stopped server; neither may pass.** Build and run once with the targeted command below and no variable: expect 4 skipped, 0 passed. Keep that run's bundle: add `-resultBundlePath /private/tmp/claude-501/s/313657043626/scratchpad/skipped.xcresult` (removed first) to that command, for Task 2's guard check. Then stop the local server (`kill $(cat web/tmp/pids/server-3209.pid)`), run with `TEST_RUNNER_TRUCEBEARER_WEB_ORIGIN=http://127.0.0.1:3209`: expect 4 failures, each `No web app answers at http://127.0.0.1:3209/up`. Restart the server (same command as in Global Constraints).

  ```sh
  cd mobile/ios && TEST_RUNNER_TRUCEBEARER_WEB_ORIGIN=http://127.0.0.1:3209 xcodebuild test -project Trucebearer.xcodeproj -scheme Trucebearer -destination "platform=iOS Simulator,id=70316AC3-C7F6-4FB5-8C80-EB08CB9A9612" -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO -only-testing:TrucebearerUITests/RealWebUITests
  ```

- [ ] **Step 3: Run it against the live server; expect 4 passed.** Same command with the server up. If a test fails, look at the real page's element tree (it prints on a first-screen failure; otherwise add a temporary `print(app.debugDescription)` and remove it) and correct the query, never the web app. Run it a second time against the same server: expect 4 passed again (the unique address).

- [ ] **Step 4: Format, lint and commit.** `swift format --in-place mobile/ios/TrucebearerUITests/RealWebUITests.swift`, then `swift format lint --strict` on it (`bin/ci` does not know the suite yet). Commit "Add the RealWebUITests suite: four walks of the real web app (#209)".

### Task 2: `bin/ci real-web`, and the suite left out of `ui-suites`

**Files:**
- Modify: `mobile/ios/bin/ci` (the header comment and `usage`'s `sed -n '5,8p'` range, `ui_suites`, a new `real-web` case)

**Interfaces:**
- Consumes: Task 1's class name `RealWebUITests`, its `  func test` count, and `TRUCEBEARER_WEB_ORIGIN`.
- Produces: `bin/ci real-web` (no other argument) and `real_web_suite=RealWebUITests`; `bin/ci ui-suites` no longer prints it.

- [ ] **Step 1: Write the failing checks (they are commands, run before editing).** Record the three results the change must flip: `mobile/ios/bin/ci ui-suites` lists `RealWebUITests` (must not after); `mobile/ios/bin/ci real-web` prints the usage and exits 64 (must instead fail with the address message after); `mobile/ios/bin/ci nonsense` (the usage text, never a bare `bin/ci`, which starts a full run) lists no `real-web` line (must after).

- [ ] **Step 2: Implement in `mobile/ios/bin/ci`.**
  - Header comment gains `#   bin/ci real-web        the real-web UI tests against a web app that is already running` and `usage` prints lines 5 to 9.
  - `real_web_suite=RealWebUITests` beside `suite_line`; `ui_suites` pipes through `grep -vx "$real_web_suite"` before `sort`, so `sort` stays last and the exit status is `sort`'s.
  - `real-web` case, in this order: `checks` (which already stops on a stray suite class); fail with `"No UI-test suite named RealWebUITests."` unless `ui_suites`' source holds the line `final class RealWebUITests: XCTestCase {`; `origin=${TRUCEBEARER_WEB_ORIGIN:-http://127.0.0.1:3000}`; fail in a second with `"No web app answers at $origin/up. Start one: cd web && bin/rails server (mobile/README.md, \"Checking\")."` unless `curl -fsS --max-time 5 "$origin/up"` succeeds; `export TEST_RUNNER_TRUCEBEARER_WEB_ORIGIN="$origin"`; under `CI`, `quiet_simulator` and the load trap, as `ui-suite` does; `result="$derived_data/Logs/real-web.xcresult"` and `expected=$(grep -c '^  func test' TrucebearerUITests/RealWebUITests.swift)` (both assigned before use, since `set -u` is on); `mkdir -p "$derived_data/Logs"` and remove `"$result"`; `scheme test -derivedDataPath "$derived_data" -resultBundlePath "$result" -only-testing:TrucebearerUITests/RealWebUITests`; then `check_real_web_result "$result" "$expected"`.
  - `check_real_web_result <bundle> <expected>`: reads `xcrun xcresulttool get test-results summary --path <bundle>` through `plutil -extract <field> raw -o - -` for `passedTests`, `failedTests` and `skippedTests`, and fails with `"real-web: expected <n> passed, 0 failed, 0 skipped; got <p>, <f>, <s>"` unless passed equals `<expected>` and the other two are 0.

- [ ] **Step 3: Verify.** (a) `mobile/ios/bin/ci ui-suites` lists every fixture suite and not `RealWebUITests`. (b) With the server stopped, `bin/ci real-web` fails within seconds with the address message and builds nothing. (c) With the server up on 3209, `TRUCEBEARER_WEB_ORIGIN=http://127.0.0.1:3209 IOS_DESTINATION="platform=iOS Simulator,id=70316AC3-C7F6-4FB5-8C80-EB08CB9A9612" mobile/ios/bin/ci real-web` ends 4 passed and exit 0. (d) The skipped/zero guard, which runs the function itself: `check_real_web_result` is a function in the script, so verify it with `sh -c` that sources a copy of the function text: run it on the scratch `skipped.xcresult` from Task 1 step 2 with expected 4 (must exit non-zero with the `got 0, 0, 4` message) and on the passing run's `DerivedData/Logs/real-web.xcresult` (must exit 0). Record both outputs in the PR. (e) The stray-class check still fails for a throwaway `final class Other: XCTestCase{` line (no space), then remove it.

- [ ] **Step 4: Commit.** "bin/ci real-web runs the real-web suite and refuses a run that skipped (#209)".

### Task 3: Plain runs still need no Rails server

**Files:** none changed; this task is the full local proof.

- [ ] **Step 1: Ask for a slot** (`orca orchestration ask`), stop the local server so a stray dependency would show, then run `IOS_DESTINATION="platform=iOS Simulator,id=70316AC3-C7F6-4FB5-8C80-EB08CB9A9612" mobile/ios/bin/ci` from the repository root. Expect green with `RealWebUITests` skipped (4 skips), and every other test as before. Run `mobile/ios/bin/ci ui-suites` once more. Send "slot released" with the SHA and result. Restart the local server afterwards if later steps need it.

### Task 4: Documents, changelog, and retiring the spec

**Files:**
- Modify: `mobile/README.md` ("Checking"), `mobile/AGENTS.md` ("Testing"), `mobile/CHANGELOG.md` ("Unreleased", "Added")
- Delete: `mobile/docs/specs/209-ui-tests-real-web/spec.md`, `.../plan.md`

- [ ] **Step 1: `README.md`, "Checking".** After the `build`/`ui-suites`/`ui-suite` block's paragraphs, add a paragraph and a command block for `bin/ci real-web`: what it is (the one suite, `RealWebUITests`, that meets the real web app); how to run it on a Mac (start `web/` with `bin/setup --skip-server` once, then `bin/rails server`, and run `mobile/ios/bin/ci real-web`; `TRUCEBEARER_WEB_ORIGIN` for another origin, default `http://127.0.0.1:3000`); that the suite is left out of `ui-suites`, skips itself without the variable, so a plain `bin/ci` and Xcode need no server, and that `bin/ci real-web` fails unless every test passed; which screens it walks and why those; what it cannot tell (served from bundled rules, and the workflow's log check); that the scheduled workflow (`.github/workflows/mobile-real-web.yml`, daily, never a required check) runs it. The mobile PR is merged first, so the README names the workflow as a present fact for the few days before the root PR merges it; accepted, and the PR body says so. In the manual check's opening sentence, say the scheduled run covers a few of its steps and the check is still walked. Touch no other part of the README (another worker is rewriting steps 4 and 5).

- [ ] **Step 2: `AGENTS.md`, "Testing".** Edit the UI-tests bullet so it says UI tests run against fixture pages "except `RealWebUITests`, the one suite that meets the real web app and runs only on a schedule and by `bin/ci real-web`" and add one bullet: new real-web tests go in that class, the suite never runs in pull request CI, and a test of it never signs in, creates a game or joins one. Update the `bin/ci` bullet's list of modes.

- [ ] **Step 3: `CHANGELOG.md`.** One "Added" entry under "Unreleased": the real-web suite, `bin/ci real-web`, with the Issue number #209 and what a person gets (a nightly check that the shell and the web app still agree).

- [ ] **Step 4: Check no document cites a spec number, and that the folded text matches the spec's lasting rules.** `grep -rn "209" mobile/README.md mobile/AGENTS.md mobile/ios --exclude-dir=DerivedData` shows nothing, and `mobile/CHANGELOG.md` is the only file that names the Issue. Delete the spec folder in this same commit.

- [ ] **Step 5: Commit** "Document the real-web suite and retire its spec (#209)". Then: Fable implementation review (read-only) on the branch diff; handle findings; `mobile/ios/bin/ci` once more only if a finding changed Swift or the script (ask for a slot); push; open the **draft** PR with the local pass, the failing-run and the skip-guard evidence; wait for GitHub CI; `gh pr ready`; `gh pr edit --add-assignee @me`.

---

## Root pull request (`repo/209-scheduled-ios-workflow`)

Work in a second worktree, `git worktree add /private/tmp/claude-501/s/313657043626/scratchpad/root-w209 -b repo/209-scheduled-ios-workflow origin/main`, so the two branches never share a checkout. Tell the coordinator before the PR is opened; the coordinator has approved opening it early as a draft. The worktree is in the scratch folder, so push the branch after every commit; nothing exists only there.

### Task R1: The workflow, run early on the hosted runner

**Files:**
- Create: `.github/workflows/mobile-real-web.yml`

**Interfaces:**
- Consumes: `mobile/ios/bin/ci real-web` and `TRUCEBEARER_WEB_ORIGIN` (Task 2), the action SHAs already pinned in `mobile-ios.yml` and `web.yml`.
- Produces: a job named `real-web` in workflow `Mobile iOS against the real web app`.

- [ ] **Step 1: Write the workflow.** `on:` `schedule` cron `17 6 * * *`, `workflow_dispatch`, and `pull_request` with `paths: [".github/workflows/mobile-real-web.yml"]`. `permissions: contents: read`. `concurrency: group: mobile-real-web, cancel-in-progress: false`. One job, `if: github.repository == 'plainprogrammer/trucebearer'`, `runs-on: xcode-27`, `timeout-minutes: 60`, `env: TRUCEBEARER_WEB_ORIGIN: http://127.0.0.1:3000`. A comment block says: a scheduled check, never a required check, no signing and no secret, and why the development environment. Steps, in order: checkout (`persist-credentials: false`); select Xcode 27.2; read the root `.ruby-version` into an output; `ruby/setup-ruby` with `bundler-cache: true`, `working-directory: web`; `bin/rails db:prepare` in `web/`; "Start the web app" (`nohup bin/rails server -b 127.0.0.1 -p 3000` in `web/`, output to `$RUNNER_TEMP/web.log`, then wait up to 120 s for `curl -fsS http://127.0.0.1:3000/up`, printing the log and failing when it never answers); "Start the simulator" (`continue-on-error: true`, `xcrun simctl bootstatus "iPhone 17" -b`, as `mobile-ios.yml`); "Run the real-web UI tests" (`mobile/ios/bin/ci real-web`); "Check that the app asked for the served rules" (`grep -q 'Started GET "/native/path-configuration/v1.json"' "$RUNNER_TEMP/web.log"`, with a message saying the shell did not fetch the rules); and one `actions/upload-artifact` step, `if: ${{ !success() }}`, named `real-web-failure`, keeping `${{ runner.temp }}/web.log` (the `path:` input does not expand `$RUNNER_TEMP`) and `mobile/ios/DerivedData/Logs/real-web.xcresult` for 7 days with `if-no-files-found: ignore`.

- [ ] **Step 2: Lint.** `mise x actionlint@1.7.12 -- actionlint .github/workflows/mobile-real-web.yml` (the bare shim has no version set). It may flag the `xcode-27` label as unknown, which `mobile-ios.yml` also uses; lint that file the same way and compare, and treat only differences as findings.

- [ ] **Step 3: Commit, push, open the draft PR** with a body that says: the suite step is expected to fail until `mobile/209-ui-tests-real-web` is merged and this branch has merged `main`; the run's purpose now is to prove the macOS Ruby and gem install and the web boot; do not mark ready before the mobile PR merges. Watch the run (`gh run watch`). If the gem install fails on the platform, switch to the fallback in the spec (no `bundler-cache`, `BUNDLE_FROZEN: "false"`, `bundle install`) and push again. The run fails at the suite step until the mobile PR is on `main`, which already proves the artifact: confirm `real-web-failure` is uploaded and holds `web.log` (the result bundle is absent if `bin/ci real-web` stopped at its address check). Record what the run showed in the PR.

### Task R2: `docs/repository-layout.md`

**Files:**
- Modify: `docs/repository-layout.md` ("The native shells", "CI", and the list of workflows around line 53)

- [ ] **Step 1:** In "CI", add a bullet "Real-web job" in the style of the others (and add the workflow to the workflow list at line 53's sentence): file, when it runs (daily, by hand, and for a pull request that edits the file), what it does (boots `web/` in development on the runner, runs `bin/ci real-web`), that it never blocks a merge and must never be a required check, what it keeps when it fails (web log and result bundle, 7 days), and that the suite lives in `mobile/` and is skipped by pull request CI. In "The native shells", add one sentence to "How work moves between `mobile/` and `web/`": the shell's fixture tests need no web app, and a scheduled run of the shell against the real web app on `main` is what finds a mismatch between the two. Keep the document's date line as the maintainer left it unless the file's convention says to bump it.
- [ ] **Step 2: Commit and push** "Document the real-web job (#209)".

### Task R3: Prove it once the mobile PR is on `main`

- [ ] **Step 1:** When the coordinator says the mobile PR merged, merge `origin/main` into this branch and push. The pull-request run now meets the suite: expect green. Record the run URL, its duration and its test count in this PR and, as a comment, in the mobile PR.
- [ ] **Step 2: The red path, once.** Add a temporary commit with a step after "Start the web app" that kills the server by its pid file (`kill "$(cat web/tmp/pids/server.pid)"`; Puma renames its process, so `pkill -f` is unreliable), push, and confirm the run is red at that run step (`bin/ci real-web` stops at its address check, before any build) with `real-web-failure` uploaded holding `web.log`. Revert that commit and push; the final run is green. Record both run URLs.
- [ ] **Step 3:** `gh pr ready`, `gh pr edit --add-assignee @me`, and send the coordinator `worker_done` covering both PRs.
