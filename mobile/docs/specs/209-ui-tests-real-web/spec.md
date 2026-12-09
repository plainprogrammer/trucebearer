# Run the mobile UI tests against the real web app on a schedule

Issue #209. Side: `mobile/` for the tests and the script; a root pull request for the workflow and `docs/repository-layout.md`. iOS now; Android when it is built (`docs/android.md`).

## The problem

The iOS shell's UI tests run against fixture pages, so CI needs no Rails server and a `mobile/` pull request never waits on `web/`. That is also their blind spot. The web app now serves the shell its own header rule (the layout leaves its header out of a shell's pages) and its own navigation rules (`GET /native/path-configuration/v1.json`), and nothing in CI looks at the two together. A web release that renames a title, drops a page's sheet rule or draws a header inside a shell passes the web suite and the shell's suite and is wrong on a phone. The manual check (`README.md`, "The manual check") is the only thing that catches it today.

## Behavior

A scheduled workflow, `.github/workflows/mobile-real-web.yml`, boots the web app on a macOS runner, runs one UI-test suite, `RealWebUITests`, against it through real screens, and ends red when a test fails. It runs on a schedule and by hand, and on a pull request only when that pull request edits the workflow file itself (as `mobile-ios.yml` and `early-warning.yml` do, so a change to the jobs proves them). It is never a required check, so it blocks nothing.

### Which web app

**`main`'s working copy**, the one the run checks out: the schedule runs on the default branch, so the shell and the web app under test are the same commit. The question the run answers is whether the shell and the web app about to ship still agree, which is what a pull request on either side cannot show. A run started by hand uses the branch it is started on (`gh workflow run --ref <branch>`), which checks that whole tree out, shell tests and web app together.

This is not a test of the shell against a published `web-v*` release. "Any instance, any release" (`docs/architecture.md`, "The boundary between the app and the native shells") is a promise about older and newer instances, and the shell keeps it with the bundled rules and the checks in `server.md`; the manual check's step 16 walks an instance without the rules route. A run started on a `web-v*` tag runs that tag's shell tests against that tag's web app, which is a check of that release and not of the pair. Booting a release's web app under `main`'s shell tests would take a second checkout; it is not done, and a mismatch with an older release is found by the manual check.

### How `web/` is booted, without changing it

On the runner, the way the manual check does it, and the way `web/README.md` says:

1. Ruby from the root `.ruby-version`, and the gems, through `ruby/setup-ruby` with `bundler-cache` for `web/` (the web workflow does the same on Linux). No workflow runs Ruby on macOS today, and `web/Gemfile.lock` lists one macOS platform, `arm64-darwin-25`. The `xcode-27` runner is GitHub-hosted and arm64 (its image is `xcode-27-arm64`), so the platform is expected to match; the first run on the runner proves it. `bundler-cache` installs in deployment mode inside the setup step, so a platform that is not in the lockfile fails there. The fallback is then the one `early-warning.yml` uses for its own conflict with the lockfile: no `bundler-cache`, `BUNDLE_FROZEN=false`, and a plain `bundle install`, which resolves for the runner's platform on the runner only. The lockfile is `web/`'s and is not changed here.
2. `bin/rails db:prepare` in `web/`, which creates the development database (SQLite, a file under `web/storage/`, empty on a fresh runner).
3. `bin/rails server -b 127.0.0.1 -p 3000`, in the background, its output in a file the run keeps if it fails. The step waits for `GET /up` to answer 200, for at most two minutes, and fails the run with the server's log if it does not. The log holds each sign-in link and code the walk asks for, which is harmless on a server that is gone when the run ends.

**The development environment, not production.** It needs no secret and no master key, it is the environment the manual check and the README use, and it logs the sign-in link and code instead of mailing them (`SignInDelivery`), so a sign-in walk needs no mail server. Its differences from production (code reloading, error pages) do not touch the pages the walk reads.

**No seed data.** The walk goes only through screens a signed-out visitor sees on an empty database: the start page, Join a game, Sign in and Check your email. `TRUCEBEARER_IOS_APP_ID` is not set, so the instance serves no association file and a shell on it is told that passkeys work in the browser ("Passkeys in a shell" in `web/docs/behavior/native-shells.md`). That is the state of every instance except the hosted one, which is the case the shell must handle. No other setting is set. The sign-in walk stops at "Check your email": reading the typed code from the server's log and signing in is possible and is left out, because it ties the test to a log line. Sign-in requests are rate-limited, 5 per address in 15 minutes and 10 per client address in 3 minutes (`web/app/controllers/sign_in_emails_controller.rb`), and the limits live in the server's memory. Every request comes from 127.0.0.1, and one run sends one, so the second limit is not in play. Each run types an address made for it (`real-web-<uuid>@example.com`), so a rerun against a server that is still up never trips the first.

The web app lacks nothing the walk needs, so no "Web request" Issue is opened.

### How the shell reaches it

The shell reads the server from the `ServerOrigin` preference, and the scheme's Test action pins it to a dead address (`-ServerOrigin http://127.0.0.1:59999`) for the hosted unit tests. Every UI test already overrides that with its own launch arguments, so the real-web tests launch with `-ServerOrigin <origin>` too. The app holds no test-only code and gains none.

The origin comes from the environment of the test runner: `RealWebUITests` reads `TRUCEBEARER_WEB_ORIGIN`, and `bin/ci real-web` passes it on as `TEST_RUNNER_TRUCEBEARER_WEB_ORIGIN`, the prefix `xcodebuild` strips before it hands the variable to the runner. The script's value for `TRUCEBEARER_WEB_ORIGIN` defaults to `http://127.0.0.1:3000`, where `bin/rails server` listens, so on a Mac that runs `bin/rails server` the command is `mobile/ios/bin/ci real-web`. The simulator reaches the Mac's loopback as its own, as the fixture server relies on.

### Which screens

One suite, `RealWebUITests`, of a few tests, each starting a fresh launch against the real server. They check what the fixture tests cannot, which is what the real pages are called and what the real rules do:

| Test | What it walks | What it would catch |
|---|---|---|
| The start page | The app opens on a bar titled "Trucebearer" with the Server and Account buttons. The page has the links "Join a game" and "Sign in to host a game" and none called "Trucebearer" or "Sign in" at the top, which is where the web app's own header, left out in a shell, would put them.| A web release that draws its header in a shell, renames the start page, or stops serving the rules |
| A push | "Join a game" pushes a page titled "Join a game" with Back, and Back returns to the start page | A web release whose page titles or links changed |
| A sheet | On a fresh launch, "Sign in to host a game" opens a sheet (Close, no Back, the start page beneath) that shows the Sign in page the web app redirects a signed-out visitor to, and Close shows the start page again. It is the first sheet of the launch, which shows the redirect inside the sheet; a later tap would push Sign in instead (`navigation.md`, "Sheets") | A web release that moves Create a game out of the served sheet rules, or changes where it redirects |
| Sign in to the email step | The Account button pushes Sign in, an address typed into it and "Email me a link" push "Check your email" with its code field, and Back twice returns to the start page | A web release that changes the sign-in pages or their form fields |

Every wait uses the timeouts in `FirstScreen.swift`. Each test first asks the server for `/up` from the test runner's own process and fails with the answer if it is not 200, so a server that is down reads as that and not as a missing screen. The first-screen wait is `waitForFirstScreen` with no fixture server, which describes what is on screen.

**What the suite cannot tell.** It cannot tell the served rules from the bundled ones, because both make Create a game a sheet and the rest push. The workflow's last step reads the web server's log for a request to `/native/path-configuration/v1.json` and fails the run if there is none. The test runner never asks for that address (it asks only for `/up`, which the log check ignores), and the simulator's loopback is the Mac's, so any such line is the app's: a shell that stopped fetching the rules is noticed. Each launch fetches once (the fetch uses an ephemeral session with no cache), so the check asks for at least one.

The tests do not sign in, create a game or join one. They do not try to catch every drift: a screen is added when a mismatch between the two sides reaches a phone.

### Where the suite lives

`RealWebUITests` is a `final class <Name>: XCTestCase` in `TrucebearerUITests/RealWebUITests.swift`, in the same bundle as the fixture suites, so it shares their helpers and needs no project change.

- **Skipped by pull request CI.** `bin/ci ui-suites` leaves `RealWebUITests` out of its list, so the matrix has no job for it. The stray-class check is unchanged: it still fails on any test class written in a form the list would miss, `RealWebUITests` included when it is not written as `final class RealWebUITests: XCTestCase {`. The one name the list leaves out is `RealWebUITests`, so any other suite, in whatever file, is listed and gets a job. `bin/ci real-web` fails when the suite is gone.
- **Skipped by `bin/ci` and by Xcode.** The suite skips itself (`XCTSkipUnless`) when `TRUCEBEARER_WEB_ORIGIN` is not in the test runner's environment, so a full `bin/ci` and Command-U need no Rails server and pass. A skip must not pass for a run, so `bin/ci real-web` always sets it and then reads the result bundle (`xcresulttool get test-results summary`): it fails unless the number of passed tests equals the number of `func test` in the suite's source and none failed or skipped, so a variable that did not arrive, or a name that matched nothing, ends red. The run writes its bundle to a path the script names (`-resultBundlePath`, under the derived-data folder, removed first), so a bundle left by an earlier local run is never read, and the workflow uploads that same path when the run did not pass.
- **Its own mode.** `bin/ci real-web` runs the checks, then `xcodebuild test` with `-only-testing:TrucebearerUITests/RealWebUITests` in one run, with the same service quieting on CI as `ui-suite`. It builds as well as tests, because the scheduled workflow is its own job and shares no build with the pull request workflow.

### How a failure is reported

The run's red status, on the Actions tab. GitHub emails the person who last changed the workflow's schedule when a scheduled run fails. The workflow also keeps, for 7 days and only when the run did not pass, the web server's log and the test result bundle, which holds the screenshots and the app's element trees, as the iOS workflow does for a failed shard.

**No Issue is opened.** Opening or updating one would need `issues: write` for the workflow's token and a label, and the work-selection rule in `AGENTS.md` reads an Issue under `mobile` with nothing listed under "Needs" as ready, so a machine-made Issue would be picked up as work. A red run is the report; the maintainer files the Issue when they read it.

### Schedule and cost

Daily, at 06:17 UTC (an off-peak minute, as GitHub advises), and by hand (`workflow_dispatch`). The repository is public and the runner is GitHub-hosted, so the minutes are free; each run uses one macOS runner for an estimated 30 to 40 minutes, extrapolated from the shards, whose load differs: the build alone took about 6 minutes in the iOS workflow, a cold gem install a few more, and each UI job adds 8 to 9 of simulator and xcodebuild start-up and wrap-up (`mobile-ios.yml`). A daily run finds a mismatch within a day of the change that caused it, which a weekly one would not, and a pull request that touched `mobile/` or `web/` is not made to wait on it. A job time limit of 60 minutes leaves room for a slow runner, a slow package download or a cold gem install, as each shard of the iOS workflow gets 40 for its tests alone. A concurrency group keeps two runs from overlapping and never cancels one that is running. The job runs only in this repository (`github.repository`), so a fork's copy of the schedule does nothing. GitHub stops scheduled runs after 60 days without activity in the repository, which does not matter while the project is worked on.

## What must not change

- No file under `web/` changes, and the app gains no test-only code. The scheme's Test action keeps its `-ServerOrigin http://127.0.0.1:59999`.
- Pull request CI: the same jobs, the same suite matrix, the "iOS shell" check.
- A full `bin/ci` and `bin/ci build` need no Rails server.
- The workflow is not a required check and never will be: the root pull request writes that rule into `docs/repository-layout.md`, "CI", beside the early-warning job's.

## Tests

Test first, as the Issue is a test suite: `RealWebUITests` is written against a local `web/` server, and is seen failing first with the server stopped, which is the failure the scheduled run reports.

- The suite's tests are the table above.
- `bin/ci` changes are checked by running them: `bin/ci ui-suites` does not list `RealWebUITests` and still lists the others; `bin/ci real-web` fails with a clear message when `TRUCEBEARER_WEB_ORIGIN` points at nothing; a full `bin/ci` skips the suite.
- The workflow is proved by its own pull request, which runs it on the merge of the pull request and `main`, so the mobile pull request must be merged first. A commit on that pull request that stops the server before the tests, reverted before merge, shows the red status and the kept logs once. The mobile pull request records what can be run before then: the suite against a local `web/` server, and a failing run against a stopped one.

## Documents

In the mobile pull request that ships it: `README.md` ("Checking": `bin/ci real-web`, the suite, how to run it on a Mac, the list of suites that leaves it out; the usage text at the top of `bin/ci`), `AGENTS.md` ("Testing": the fixture tests and the real-web suite, and that the suite is the one place a test meets `web/`), and `CHANGELOG.md`, "Added". `docs/navigation.md` and `docs/server.md` state how the shell behaves and no rule of theirs changes. The mobile side keeps how its checks run in `README.md`, "Checking", and `AGENTS.md`, "Testing", and `docs/` holds behavior, so the lasting rules go there. This spec and its plan are deleted in the same pull request.

In the root pull request: `docs/repository-layout.md`, "CI", a bullet for the real-web job (and the list of workflows near its start), and the line in "The native shells" that says how the two sides are checked together.

## Order of merging

**The risk of that order.** `workflow_dispatch` and the schedule need the workflow on `main`, and the pull request trigger needs the suite there, so the suite meets a hosted runner for the first time in the root pull request. A suite that is slow or flaky there is fixed in a second `mobile/` pull request. The mobile pull request is proven before merge on a Mac against a local `web/` server, which is also how the suite was written.

The mobile pull request merges first: the workflow calls `bin/ci real-web`, which exists only after it, and the root pull request's proof run needs the suite on `main`. A workflow merged first would fail its first scheduled run.
