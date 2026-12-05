# Fetch the navigation rules the app serves: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The iOS shell fetches the current server's navigation rules at launch and on every server switch, applies them to that server only, and always falls back to the bundled rules when a fetch fails.

**Architecture:** A `Sendable` fetcher (`ServedRulesFetcher`, shaped like `ServerChecker`) returns the served document's bytes or nil. A `@MainActor` `NavigationRules` resets the library's shared path configuration to the bundled file, then fetches without blocking and, on a good answer, replaces the sources with `[bundled, served]`. Each load cancels the one before it, so a stale answer never applies. `ShellCoordinator.start()` calls it before it builds a navigator. The library's own `.server` source is never used, so nothing is cached on disk.

**Tech Stack:** Swift 6, UIKit, Hotwire Native iOS 1.3.1 (pinned), Swift Testing (unit), XCUITest (UI).

**Spec:** `mobile/docs/specs/222-served-navigation-rules/spec.md`. Read it before starting; it holds the reasons, the library facts and the rejected alternatives.

## Global Constraints

- Swift 6 language mode, iOS 17.2 minimum, iPhone only. No new dependency, no bridge component.
- Every `.swift` file starts with the three-line MPL-2.0 notice (`mobile/AGENTS.md`, "Standing rules"). `swift format lint --strict` must pass; `swift format --in-place --recursive ios` fixes most findings.
- The app holds no test-only code. Tests change what the app does only through launch arguments (`-ServerOrigin`).
- Request: `GET <origin>/native/path-configuration/v1.json`, `timeoutInterval = 10`, session `timeoutIntervalForResource = 10`, ephemeral, no cache, no cookie storage, redirect refused, only a direct 200 counts, and a body counts only if it is a JSON object whose `rules` is an array.
- The fetch never blocks a launch and never shows an error. A failed fetch leaves the bundled rules. No served copy is kept on disk or across launches. Never use `PathConfiguration.Source.server`.
- Never change `web/` or root files. Edit only the paragraphs of `mobile/docs/navigation.md` and `mobile/README.md` the spec names; another worker edits the rest of those files. Keep edits to `ShellCoordinator.swift`, `FixtureResponder.swift`, `FixtureServer.swift` and `ServerUITests.swift` small and local (#220 and #232 touch the same files).
- Docs state present-tense facts, never history, and never cite a spec number. A code comment points at `mobile/docs/navigation.md` or `server.md`, or gives the reason itself.
- Targeted test runs use only the simulator `iPhone 18 Pro Max` and a private derived-data path:
  `xcodebuild test -project mobile/ios/Trucebearer.xcodeproj -scheme Trucebearer -destination "platform=iOS Simulator,name=iPhone 18 Pro Max" -derivedDataPath /private/tmp/claude-501/s/450978554799/scratchpad/dd-222 CODE_SIGNING_ALLOWED=NO -only-testing:<Target/Suite>`
  Call this `TEST <Target/Suite>` below. A full `ios/bin/ci` run needs a slot from the coordinator and is not part of any task here.
- One commit per task, imperative subject, a body that says why, ending with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. One git operation per shell call.

## Review Focus

Inputs and conditions the spec implies that no task's headline tests exercise, most likely first. Each has its test named in the owning task.

1. A served document whose `rules` list holds a rule the library rejects (no `patterns`): the shell must stay on bundled, not drop to the library's bare defaults. (Task 2: `anUndecodableDocumentLeavesTheBundledRules`.)
2. Two quick launches or switches: the first answer arrives after the second `load` began. (Task 2: both stale-answer tests.)
3. A server that answers with a very large or slow body: only the ten-second resource timeout bounds it. (Task 1: `aStalledAnswerEndsAtTheResourceTimeout`.)
4. `{"rules": []}` is accepted, not refused, because the contract is "an object with a `rules` list". (Task 1: `anEmptyRulesListCountsAsADocument`.)
5. A fetch that is cancelled mid-flight (the person switches again) returns nil and never throws out of the task. (Task 1: `aCancelledFetchReturnsNil`.)

---

### Task 1: The address and the fetcher

**Files:**
- Modify: `mobile/ios/Trucebearer/Server/ServerAddress.swift` (next to `healthURL`, line 75)
- Modify: `mobile/ios/Trucebearer/Server/ServerChecker.swift` (make `RefuseRedirects` internal)
- Create: `mobile/ios/Trucebearer/Server/ServedRulesFetcher.swift`
- Modify: `mobile/ios/TrucebearerTests/ServerCheckerTests.swift` (extend `StubURLProtocol`, re-home the suite)
- Create: `mobile/ios/TrucebearerTests/ServedRulesFetcherTests.swift`
- Modify: `mobile/ios/TrucebearerTests/ServerAddressTests.swift` (one test)

**Interfaces:**
- Consumes: `ServerAddress`, `ServerChecker`'s private `RefuseRedirects` task delegate.
- Produces:
  - `ServerAddress.pathConfigurationURL: URL` (`<origin>/native/path-configuration/v1.json`).
  - `protocol ServedRulesFetching: Sendable { func rules(for address: ServerAddress) async -> Data? }`
  - `struct ServedRulesFetcher: ServedRulesFetching { init(session: URLSession = Self.fetchingSession) }`, with `static let fetchingSession: URLSession` configured as in Global Constraints.
  - `StubURLProtocol.Reply`'s `respond` case becomes `respond(status: Int, body: Data = Data())` (one case, not two: a second `respond` case would make the existing `case .respond(let status)` match as a tuple), and a new `.stall` case is added. Existing `.respond(status: 200)` call sites compile unchanged.

- [ ] **Step 1: Failing tests.**
  - In `ServerAddressTests`: `thePathConfigurationURLIsTheVersionOneAddress` asserts `ServerAddress(stored: "https://play.example.org:8443")!.pathConfigurationURL.absoluteString == "https://play.example.org:8443/native/path-configuration/v1.json"`.
  - In `ServedRulesFetcherTests` (a `struct`, with `private func fetcher(timeout: TimeInterval? = nil) -> ServedRulesFetcher` building a session from `StubURLProtocol`; a nil `timeout` leaves the default resource timeout, a value sets `timeoutIntervalForResource`): `theRequestIsAGetOfTheVersionOneAddressWithATenSecondTimeout` (one request, method `GET`, URL `address.pathConfigurationURL`, `timeoutInterval == 10`); `aDocumentWithARulesListReturnsItsBytes` (200 with a one-rule document and a `settings` object; the returned `Data` equals the body); `anEmptyRulesListCountsAsADocument` (`{"rules":[]}` returns its bytes); `aNon200ReturnsNil` with arguments `[204, 404, 500]` (a 204 with a valid body still returns nil); `aRedirectIsNotFollowedAndReturnsNil` (as the checker's test; only one request seen); `aBodyThatIsNotAJSONObjectWithARulesListReturnsNil` with arguments `["not json", "[]", "{}", "{\"rules\": {}}", "{\"rules\": \"x\"}", ""]`; `aTransportFailureReturnsNil` with arguments `[.serverCertificateUntrusted, .timedOut]`; `aStalledAnswerEndsAtTheResourceTimeout` (stub `.stall`, fetcher built with `timeout: 1`, returns nil and takes under 5 seconds); `aCancelledFetchReturnsNil` (start the fetch in a `Task` against `.stall`, cancel it, the task's value is nil).
  - Group `ServerCheckerTests` and `ServedRulesFetcherTests` so they never run in parallel: both use the static `StubURLProtocol`. Put both under one `@Suite(.serialized) enum StubbedNetwork {}` parent (each suite becomes `extension StubbedNetwork { @Suite struct … }`), keeping their test names and bodies.

  Expected after step 2: build error for the missing types, then failures.

- [ ] **Step 2: Run** `TEST TrucebearerTests/StubbedNetwork` and confirm it fails to compile for the missing `pathConfigurationURL` and `ServedRulesFetcher`.

- [ ] **Step 3: Implement.**
  - `ServerAddress.pathConfigurationURL` is `url(path: "/native/path-configuration/v1.json")`.
  - Drop `private` from `RefuseRedirects` in `ServerChecker.swift` and use it from the fetcher; change nothing else there.
  - `ServedRulesFetcher.rules(for:)` mirrors `ServerChecker.answers(_:)`: build the `URLRequest` (GET, `timeoutInterval = 10`), `try await session.data(for:delegate: RefuseRedirects())`, return `nil` in `catch` (a thrown `CancellationError` or `URLError(.cancelled)` included), require `statusCode == 200`, then `JSONSerialization.jsonObject(with:)` into `[String: Any]` whose `"rules"` is `[Any]`; return the original `data` or `nil`. A doc comment says why only a direct 200 with that shape counts and why nothing is cached (`mobile/docs/server.md`, "The served rules").
  - `StubURLProtocol`: give `respond` its `body` (sent with `didLoad`) and add `.stall`; `.stall` receives the request and never calls the client (no response, no finish), and `stopLoading` stays empty so cancellation lets the session finish the task.

- [ ] **Step 4: Run** `TEST TrucebearerTests/StubbedNetwork` and `TEST TrucebearerTests/ServerAddressTests`; all pass. If `aStalledAnswerEndsAtTheResourceTimeout` shows the stub does not honour `timeoutIntervalForResource`, drop only that test (keep `.stall`, which `aCancelledFetchReturnsNil` uses) and say so in the commit body (the unit timeout case then rests on `.timedOut`, and Task 3's UI stall covers the real wait).

- [ ] **Step 5: Run** `swift format lint --strict --recursive mobile/ios`; clean. Commit "Fetch the served rules with a bare, bounded request".

---

### Task 2: NavigationRules

**Files:**
- Create: `mobile/ios/Trucebearer/Shell/NavigationRules.swift`
- Create: `mobile/ios/TrucebearerTests/NavigationRulesLoadTests.swift`
- Modify: `mobile/ios/TrucebearerTests/NavigationRulesTests.swift` (factor the per-row expectation into a shared `static func expect(_ row: Row, in properties: PathProperties)`)

**Interfaces:**
- Consumes: `ServedRulesFetching` and `ServerAddress` (Task 1); `PathConfiguration`, `Hotwire.loadPathConfiguration(from:)` from HotwireNative.
- Produces:
  ```swift
  @MainActor
  final class NavigationRules {
    typealias SetSources = @MainActor ([PathConfiguration.Source]) -> Void
    init(
      bundled: URL, fetcher: ServedRulesFetching,
      setSources: @escaping SetSources = { Hotwire.loadPathConfiguration(from: $0) })
    @discardableResult func load(for address: ServerAddress) -> Task<Void, Never>
  }
  ```
  `load` calls `setSources([.file(bundled)])` synchronously, cancels the previous task, and returns a task that awaits `fetcher.rules(for:)`, returns if `Task.isCancelled` or the answer is nil, and otherwise calls `setSources([.file(bundled), .data(served)])`.

- [ ] **Step 1: Failing tests** in `NavigationRulesLoadTests` (`@MainActor`, with `@Suite(.timeLimit(.minutes(1)))` so a call that never arrives fails instead of hanging the run). Fixtures: `private let bundled = Bundle.main.url(forResource: "path-configuration", withExtension: "json")!`; `private let one = ServerAddress(stored: "http://127.0.0.1:1")!`, `two` likewise on port 2; a private `PathConfiguration()` per test, with `NavigationRules(bundled:fetcher:setSources: { configuration.sources = $0 })`; a `FakeFetcher` actor conforming to `ServedRulesFetching`, scripted per call: `serve(_ data: Data?, for origin: String)` makes every call for that origin answer at once; `hold(for origin: String) -> Gate` queues a gate for that origin (first in, first out: the nth `hold` pairs with the nth held call), and `gate.release(with: Data?)` answers that call; a `Gate` waits on a plain `CheckedContinuation` with no cancellation handler, so only `release` resumes it and a document released after cancellation really reaches the cancelled task (a release made before the call arrives is latched, so order never matters); `calls(for origin: String) -> Int` and `waitForCall(number: Int, for origin: String) async` let a test wait until a call has reached the fetcher, because `load` returns before its task runs. Served documents are `Data(#"…"#.utf8)` constants in the test file, written as raw strings so a pattern such as `^/page/?(\\?.*)?$` is not double-escaped: `sheetsSecondPage` makes `/page` a `modal` and `/games/new` a plain push (it holds the catch-all, the `^/$` `replace_root` rule and one sheet rule for `^/page/?(\\?.*)?$`), and `undecodable` is `{"rules":[{"properties":{}}]}`.
  - `theBundledRulesAreInForceBeforeTheFetcherAnswers`: hold `one`, call `load`, and without releasing assert `/games/new` is `modal` and `/page` has `context == "default"`; then `release(with: nil)` and await the task.
  - `aServedDocumentChangesAPagesPresentation`: after `await load(for: one).value` with `sheetsSecondPage`, `/page` is `modal` and `/games/new` is `default`.
  - `aServedDocumentCanTurnASheetIntoAPush`: the same, asserting the second half only, with its own one-rule document.
  - `aFailedFetchAfterAGoodOneEndsOnTheBundledRules`: serve the document for `one`, load and await; serve nil for `two`, load and await; assert every row of `NavigationRulesTests.table` through the configuration (`properties(for: row.path)`, same expectations as `NavigationRulesTests.rulesDecideTheContext`; factor the expectation check into a shared `static func expect(_ row: Row, in properties: PathProperties)` on `NavigationRulesTests` and use it from both).
  - `aRelaunchAfterAGoodFetchEndsOnTheBundledRulesWhenTheFetchFails`: serve the document, load and await; then build a new `NavigationRules` over the same configuration with a fetcher that answers nil, load and await, assert the table as above.
  - `anUndecodableDocumentLeavesTheBundledRules`: serve `undecodable`, load and await; assert the table as above.
  - `aSlowAnswerForAServerThePersonLeftIsDropped`: `let gate = hold(for: one.origin)`, `load(for: one)`, `waitForCall(number: 1, for: one.origin)`, then `serve(nil, for: two.origin)` and `load(for: two)`, await the second task, `gate.release(with: sheetsSecondPage)`, await the first task; assert the table (bundled) holds.
  - `aSlowAnswerFromAnEarlierLoadOfTheSameServerIsDropped`: hold two gates for `one` in turn; `load(for: one)`, `waitForCall(number: 1, …)`, `load(for: one)` again, `waitForCall(number: 2, …)`; release call 1 with the document and call 2 with nil; await both tasks; assert the table (bundled) holds.
  - `aFetchAndApplyNeverUseTheLibrariesServerSource`: the test's `setSources` closure records every array it is given; after a good load assert no recorded array contains a `.server` source and the last is `[.file(bundled), .data(served)]`. As a secondary check, `Caches/Turbo`'s contents are the same before and after.
  Expected: fails to compile (no `NavigationRules`).

- [ ] **Step 2: Run** `TEST TrucebearerTests/NavigationRulesLoadTests`; confirm the compile failure.

- [ ] **Step 3: Implement `NavigationRules` as the interface block says.** Store the task in a `private var loading: Task<Void, Never>?`. The task body runs on the main actor (created in a `@MainActor` method), so the `Task.isCancelled` check and the `setSources` call have no suspension between them. A short doc comment says what it does and why it never uses the library's `.server` source (`mobile/docs/navigation.md`, "The rules file"). If the compiler wants it, `@preconcurrency import HotwireNative` is the fallback for the default closure.

- [ ] **Step 4: Run** `TEST TrucebearerTests/NavigationRulesLoadTests` and `TEST TrucebearerTests/NavigationRulesTests`; all pass (the pinned table's own tests must still pass through the refactored expectation helper). Then delete the `Task.isCancelled` check once, re-run, and confirm both stale-answer tests go red; put the check back.

- [ ] **Step 5: Format, then commit** "Load served rules after the bundled ones, dropping stale answers".

---

### Task 3: The fixture serves rules, and the failing UI tests

**Files:**
- Modify: `mobile/ios/TrucebearerUITests/FixtureResponder.swift`
- Modify: `mobile/ios/TrucebearerUITests/FixtureServer.swift`
- Create: `mobile/ios/TrucebearerUITests/ShellUITestHelpers.swift` (its own file, so `FirstScreen.swift` and `FixtureResponder.swift` merge cleanly with #232)
- Modify: `mobile/ios/TrucebearerUITests/ServerUITests.swift` (delete the four helpers moved out)
- Create: `mobile/ios/TrucebearerUITests/ServedRulesUITests.swift`

**Interfaces:**
- Consumes: nothing from earlier tasks; these tests exercise the wiring Task 4 adds.
- Produces:
  - `enum RulesAnswer: Sendable { case notFound, document(String), body(String), stall }`; `FixtureServer.rules: RulesAnswer { get set }` (default `.notFound`, so every existing test is unchanged).
  - In the responder: a `GET /native/path-configuration/v1.json` route answers per `rules`: `notFound` → 404; `document(text)` → 200 `application/json`; `body(text)` → 200 `text/html`-typed non-JSON text; `stall` → the connection is kept in locked responder state and never answered, and the log gets `"\(requestLine) -> stalled"`. `FixtureServer.stop()` also cancels stalled connections.
  - `XCTestCase` extension in `ShellUITestHelpers.swift` (moved, same bodies; the moved helpers drop `private` and keep `@MainActor` where they had it, and the new ones that touch `XCUIApplication` are `@MainActor`): `startServer(startTitle:) throws -> FixtureServer` (registers `stop` on teardown), `launch(on origin: String) -> XCUIApplication`, `openServerScreen(_:from:) -> XCUIElement`, `replaceText(in:with:)`. New: `rulesRequests(in server: FixtureServer) -> Int` (count of log lines containing `"GET /native/path-configuration/v1.json HTTP/1.1 -> "`, which the responder logs once per answered or stalled request and which its "sending the answer … failed" line does not match), `waitForRulesRequest(number: Int, on server: FixtureServer, timeout: TimeInterval = 20)` (polls the log until that count is reached, failing the test otherwise), `dismissSheet(_ sheet: XCUIElement, in app: XCUIApplication)` (the drag in `ShellNavigationUITests.testAFormOpensAsASheet` and its `waitForNonExistence(timeout: 15)`, so a later tap never lands under a moving sheet; leave that test unchanged), a file-level `let servedSheetsSecondPage = #"…"#` (a complete document: the catch-all with `pull_to_refresh_enabled: true`, the `^/$` `replace_root` rule, and one sheet rule for `^/page/?(\\?.*)?$`; `/games/new` is not a sheet in it), and `waitForSecondPageToBeASheet(in app: XCUIApplication, server: FixtureServer, deadline: TimeInterval = 20)`: first `waitForFirstScreen` on the "Fixture start" bar; then loop { wait for `server-button`; tap link "Second page"; wait up to `firstScreenTimeout` for either `bars["Second page"].buttons["BackButton"]` (pushed: tap Back and go again) or both the "Second page" and "Fixture start" bars with no such button one second later as well (a sheet: return; the second look keeps a page that is still sliding in from being taken for a sheet) } until the deadline gates a further retry, then `XCTFail`. A pushed page is classified only by its Back button, never by the lack of one, because a page mid-push also lacks it.

- [ ] **Step 1: Failing tests** in `ServedRulesUITests` (`final class`, `setUp` sets `continueAfterFailure = false`, uses the extension's helpers):
  - `testAServedDocumentChangesAPagesPresentation`: server with `rules = .document(servedSheetsSecondPage)`; launch; `waitForFirstScreen` on "Fixture start"; `waitForRulesRequest(number: 1)`; `waitForSecondPageToBeASheet(in:server:)`; assert `app.navigationBars["Fixture start"]` still exists underneath; `dismissSheet`; tap "New game"; assert the "New game" bar has a `BackButton` (pushed, not a sheet).
  - `testASheetFromAServingServerIsAPushOnAServerThatAnswers404`: `first` serves the document, `second` (`startTitle: "Other start"`) keeps `.notFound`; launch on `first`; `waitForSecondPageToBeASheet(in:server:)` (it waits for the first screen itself); `dismissSheet`; `openServerScreen`, `replaceText` with `second.origin`, tap `server-save`; `waitForFirstScreen` on "Other start"; `waitForRulesRequest(number: 1, on: second)`; tap "Second page" and assert its bar has a `BackButton`; go Back, tap "New game", assert its bar has no `BackButton` and "Other start" still exists.
  - Three tests, `testA404EndsOnTheBundledRulesAlsoOnRelaunch`, `testANonJSONBodyEndsOnTheBundledRulesAlsoOnRelaunch` and `testAStalledFetchEndsOnTheBundledRulesAlsoOnRelaunch`, each calling one private helper `assertBundledRulesOnRelaunch(after failure: RulesAnswer)` with `.notFound`, `.body("<html>nope</html>")` and `.stall`. The helper: launch one with the document, `waitForSecondPageToBeASheet(in:server:)` (proves the good fetch happened), `app.terminate()`; set `server.rules` to the failure; `launch(on: server.origin)` again (`app.launch()` on a fresh `XCUIApplication`); `waitForFirstScreen`; `waitForRulesRequest(number: 2)`; tap "Second page" and assert its bar has a `BackButton`; go Back and tap "New game", assert it is a sheet (no `BackButton`, "Fixture start" underneath). For the stall case the helper ends with `app.terminate()`, so the app is not mid-request when the fixture stops.

- [ ] **Step 2: Move the helpers and add the fixture answer first** (so the file compiles), then run `TEST TrucebearerUITests/ServerUITests` and `TEST TrucebearerUITests/ShellNavigationUITests`; they still pass (the move changed no behavior).

- [ ] **Step 3: Run** `TEST TrucebearerUITests/ServedRulesUITests`. Expected: all five FAIL, because the app never fetches: the first test at `waitForRulesRequest`, the other four at the sheet deadline in `waitForSecondPageToBeASheet` (the first launch never sees a sheet). That is the red state; Task 4 turns it green.

- [ ] **Step 4: Format and commit** "Serve the rules from the UI test fixture and test that the shell uses them". The commit body says the five new UI tests are red until the next commit wires the shell; Task 3 and Task 4 go to one implementer so the branch is never left red for longer than that.

---

### Task 4: Wire it into the shell

**Files:**
- Modify: `mobile/ios/Trucebearer/Shell/ShellCoordinator.swift`
- Modify: `mobile/ios/Trucebearer/SceneDelegate.swift`
- Modify: `mobile/ios/Trucebearer/AppDelegate.swift`

**Interfaces:**
- Consumes: `NavigationRules` and `ServedRulesFetcher` (Tasks 1 and 2).
- Produces: `ShellCoordinator.init(window:store:checker:rules:)`; `start()` calls `rules.load(for: store.current)` before it builds the navigator.

- [ ] **Step 1: Implement.**
  - `ShellCoordinator` gets `private let rules: NavigationRules` and the matching init parameter, and the first line of `start()` is `rules.load(for: store.current)` (its returned task is deliberately not awaited; `@discardableResult` covers it). Update its doc comment to say a start loads the rules for the server it builds the navigator for.
  - `SceneDelegate` builds `NavigationRules(bundled: Bundle.main.url(forResource: "path-configuration", withExtension: "json")!, fetcher: ServedRulesFetcher())` and passes it in.
  - `AppDelegate`: delete the bundled-file load, its comment, and the now-unused `import HotwireNative`; keep `styleNavigationBars()`.

- [ ] **Step 2: Run** `TEST TrucebearerUITests/ServedRulesUITests`; all five pass. Then `TEST TrucebearerUITests/ServerUITests`, `TEST TrucebearerUITests/ShellNavigationUITests` and `TEST TrucebearerTests`; all pass. If a UI test is flaky, re-run it three times before changing anything, then fix the test's wait, not the app.

- [ ] **Step 3: Format, then commit** "Fetch the served rules at launch and on every server switch".

---

### Task 5: Documents and changelog

**Files:**
- Modify: `mobile/docs/navigation.md` (opening sentence; "The rules file", the paragraph beginning "`mobile/path-configuration.json` is in Hotwire Native's path-configuration format"; the last sentence of the file)
- Modify: `mobile/docs/server.md` (new section "The served rules" after "The check")
- Modify: `mobile/README.md` (manual check; the "Recording what you found" bullet about `path-configuration.json`)
- Modify: `mobile/CHANGELOG.md` ("Unreleased")

**Interfaces:** none.

- [ ] **Step 1: Write the documents** as the spec's "Documents" section says, as present-tense facts with their reasons, citing no spec number and no history:
  - `navigation.md`: the opening sentence says the bundled rules live in one file both libraries read and a served copy can replace them. The rewritten paragraph states: the bundled file is the first source and the fallback; the current server's served copy, when it has one, replaces it for that server (replace, never merge); the shell fetches at launch and after each switch and never keeps a copy; anything but a direct 200 with a JSON object holding a `rules` list, or a document the library cannot decode, leaves the bundled rules; rules that arrive late apply from the next visit, and the page on screen and the stack keep their presentation, except that the library re-reads the rules for the page on screen when it rebuilds a web view after the web content process is terminated; the tables below describe the bundled rules at an app release, a served copy may differ, and drift is expected and harmless. Delete "and it is the only source of rules: no copy is fetched from the server, so a shell behaves the same against every instance and every web release". The closing sentence says "the sheets here and in the bundled rules file".
  - `server.md`, "The served rules": the request (`GET <origin>/native/path-configuration/v1.json`), bare and bounded like the check (ten seconds in all, no cache, no cookie, a redirect refused), when it runs, what counts as no served copy, that HTTP caching headers are ignored on purpose (one request per launch and per switch, because a stored copy would be keyed by a URL every server shares), and an "On iOS" note: the shell hands the library the bytes as a data source after the bundled file and never uses the library's server source, whose one shared cache file would carry one instance's rules to another.
  - `README.md`: in the simulator walk, add the spec's "Manual check" content without renumbering anything (the iPhone section refers to simulator steps by number): fold the `curl` and the log-line check into the existing steps 1 and 3 and 14 as added sentences (the log shows one request for the rules per launch and per switch to a server that has them), and append one new step 16 for an instance that answers 404 for the address, which behaves the same with no error; change the "Recording what you found" bullet to say a wrong page is fixed in the bundled `path-configuration.json` (and in the web app's served rules, which the web side owns).
  - `CHANGELOG.md`: one bullet under "Added" or "Changed" in "Unreleased": the shell asks the server it is pointed at for its navigation rules at launch and on each server switch, uses them in place of the bundled ones, and keeps the bundled file as the fallback; the issue number is #222.

- [ ] **Step 2: Check.** `grep -n "no copy is fetched\|only source of rules" mobile/docs/*.md mobile/README.md` prints nothing; `grep -nE "#222([^0-9A-Za-z]|$)|222-served" mobile/docs/navigation.md mobile/docs/server.md mobile/README.md` prints nothing (no spec or issue number in system documents; the changelog may cite it). Read the changed paragraphs once for present tense and for lines that now contradict each other.

- [ ] **Step 3: Commit** "Document where the navigation rules come from". The spec and plan are deleted in the finishing step, after the implementation review, in a commit of their own.
