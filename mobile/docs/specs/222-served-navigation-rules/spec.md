# Spec: Fetch the navigation rules the app serves (#222)

Status: draft for approval. This is a working document: the pull request that ships the feature folds its lasting rules into `mobile/docs/navigation.md` and `mobile/docs/server.md` and deletes this folder.

## What and why

The iOS shell asks the server it is pointed at for that server's navigation rules and uses them in place of the bundled `mobile/path-configuration.json`. A sheet rule then changes with a web release instead of an app release, and an instance describes its own release's pages. The bundled file stays: it is the first source and the fallback. An instance from before web Issue #216 answers 404 and the shell is exactly as well off as today.

The served document is Hotwire Native's path-configuration JSON: `GET <origin>/native/path-configuration/v1.json`, no cookie, session, header or particular user agent, `Cache-Control: public, max-age=300` and a weak `ETag` (`web/docs/behavior/native-shells.md`; `docs/architecture.md`, "The boundary between the app and the native shells", the Navigation rules bullet). It is a complete document that carries the catch-all and start-page rules too, so the library replaces its rules with it; nothing is merged.

## Goals

- The shell fetches the document for the current server at launch and again on every server switch, and applies it to that server's pages only.
- A served copy from one instance never applies to another.
- A failed fetch (404, any status but 200, a body that is not a JSON object with a `rules` list, a timeout, a transport failure, a refused redirect) always ends on the bundled rules, including on a relaunch after an earlier good fetch.
- The fetch never blocks a launch and never shows an error.
- Tests: switching from a serving instance to a 404 instance ends on bundled rules; 404, non-JSON and timeout each end on bundled rules, also on a relaunch after a good fetch; a served document changes a page's presentation. `NavigationRulesTests.table` keeps pinning the bundled file, unchanged, through its existing `loadedConfiguration()`.

## Non-goals and anti-goals

- No Android work. The Android shell does not exist yet; when it does, it reads the same address (Issue #222). Nothing in `docs/android.md` changes here.
- No web change, no change to `docs/architecture.md` or `docs/repository-layout.md` (Issue #221 covers those).
- No refetch while the process lives, on foregrounding, on "Try again", or on a timer. A launch and a server switch are the only triggers (the Issue's wording). A server that was down at launch keeps the bundled rules until the next launch or switch.
- No persistence of the served copy. A copy kept from an earlier launch is exactly what must never apply: anti-goal.
- No change to the bundled file, to the table that pins it, or to any rule.
- No new dependency, no bridge component, no test-only code in the app (`mobile/AGENTS.md`).

## What the library does (Hotwire Native 1.3.1, the pinned release, read from the checkout)

- `PathConfigurationLoader` caches a downloaded `.server(url)` document in `Library/Caches/Turbo/<url.lastPathComponent>`, written only after the body decodes. Every instance's address ends in `v1.json`, so all instances share one file. The loader reads that file before it fetches and keeps it when a fetch fails, so instance A's rules would apply to instance B's launch, and to every later launch whose fetch fails. This is the leak the Issue names.
- `Hotwire.config.pathConfiguration` is one shared `PathConfiguration`. Every `Navigator` and `Session` holds that object, not a copy, and reads it when a visit is proposed. Its `sources` property can be set again at any time; setting it reloads. `.file` and `.data` sources load synchronously, in the order listed, on the main thread, and each load replaces the rules (`rules = config.rules`, followed by the library's own three historical-location rules). A `.data` source whose body does not decode (not a JSON object, no `rules` array, a rule without `patterns` or `properties`) is logged and skipped, which leaves what the earlier source loaded. So "the sources are fixed at construction" is not literally true of 1.3.1, but the object is shared across servers, and nothing in it is per origin.
- A document `{"rules": []}` decodes. It would leave only the library's three historical-location rules: every page pushes with the default properties and `/` loses `replace_root`. The Issue's contract is "a JSON object with a `rules` list", the web app serves a complete document, and the person chose the server, so the shell accepts it and does not second-guess a served document beyond that.

## Approach

The shell fetches the document itself and hands the library the bytes as a `.data` source after the bundled `.file`. The library never touches the network or the disk for rules.

```
rules.load(for: address)                                  // called by the coordinator's start()
    cancel the previous load
    sources = [.file(bundled)]                            // synchronous: bundled in force at once
    return a Task:
        data = await fetcher.rules(for: address)          // nil unless a good document
        if cancelled or data == nil: return
        sources = [.file(bundled), .data(data)]           // synchronous replace
```

Parts, each small and in the style of the existing server code:

1. **`ServedRulesFetching`** (protocol, `Sendable`) and **`ServedRulesFetcher`**: `func rules(for address: ServerAddress) async -> Data?`. It follows `ServerChecker` (`ios/Trucebearer/Server/ServerChecker.swift`): the session is injected, defaulting to a private ephemeral one with no cache and no cookie storage, `reloadIgnoringLocalCacheData`, `GET`, a redirect refused (a server that sends the app elsewhere is not the server asked for), only a direct 200 counts. A body counts only if it parses as a JSON object whose `rules` is an array. It returns the body bytes, or `nil` for everything else. `ServerAddress` gains a `pathConfigurationURL` next to `healthURL`.
2. **`NavigationRules`** (`@MainActor`, in `Shell/`): owns the bundled file's URL, a `PathConfiguration`, the fetcher and the one in-flight load task. `load(for:)` is the sequence above and returns the task (`@discardableResult`) so a test can await it. It sets sources through an injected main-actor closure that defaults to `Hotwire.loadPathConfiguration(from:)`, the static function the app already calls, so the shared global is never read from Swift 6 code; a unit test passes a closure over a private `PathConfiguration` and reads its rules back, so tests never touch the global. It is the only code that sets `sources`, and the only code that looks up the bundled file, so the sequencing and the stale-answer rule live in one testable place and the coordinator only calls it.
3. **`ShellCoordinator`** takes a `NavigationRules` and calls `rules.load(for: store.current)` at the top of `start()`, before the navigator is built. `start()` is the one place a navigator is built, at launch and after each switch, so the fetch follows both. `SceneDelegate` builds the real one. **`AppDelegate`'s load of the bundled file is removed**: `start()` now loads it before any navigator exists, so a second load would be dead code; its comment about the library taking the global at construction moves to `NavigationRules`, and its now-unused `import HotwireNative` goes with it.

**A stale answer is dropped by cancellation, not by comparing origins.** Each `load` cancels the task before it, and the task checks `Task.isCancelled` after its `await` and before it sets `sources`; both run on the main actor with no suspension between the check and the set. A slow answer from the server the person has left, or from an earlier `start()` of the same server, therefore never applies, and the bundled reset of the newer load is never overwritten by an older answer. Cancelling also ends the old request.

### Settled questions

**(a) Rules that land while a page is on screen.** They apply from the next visit proposal on. The library reads a path's properties when a visit is proposed and puts them in the `VisitProposal`; `context` and `pull_to_refresh_enabled` are read from that proposal only, and nothing in the library sets itself as the `PathConfiguration` delegate (`pathConfigurationDidUpdate` has no listener). So a rules change triggers no navigation, and the page the person is on, and every page already on the stack, keep the presentation they were given. One exception, and it stays: when the web content process is terminated, `Navigator.recreateWebView` re-reads the rules for the page on screen and replaces it with a fresh visit of the same location, so a page pushed under the bundled rules can be re-presented under the served ones. It is a replace visit of the same URL after a crash the person already sees, so no code handles it; `navigation.md` states it. At launch the start page is proposed before the answer arrives; its rule is in both documents.

**(b) HTTP caching is ignored on purpose.** The shell makes one request per launch and one per switch, uncached, with no `If-None-Match`. It does not use the `max-age=300` or the `ETag`, because both exist to let a shared cache and a revalidating client save work, and honoring either needs a stored copy (on disk, or in `URLCache`) whose key is a URL a shell shares across servers. The body is a few kilobytes and a launch is rare, so a deploy reaches a shell at its next launch or switch, and no copy of any instance's rules ever lives on the phone.

**(c) The timeout is ten seconds, as for `ServerChecker`.** Same shape: the request's `timeoutInterval` is 10 and the session's `timeoutIntervalForResource` is 10, which bounds the whole fetch so a server that trickles bytes cannot hold it open. A fetch that runs out of time is no served copy. Nothing waits on it, so the length only decides how long the bundled rules stay the only rules.

### Rejected alternatives

- **Library `.server(url)` with a per-origin cache directory.** The cache directory is a private constant of the loader, so a per-origin copy would mean clearing `Caches/Turbo` ourselves on every switch and every failed fetch, racing the loader's own async write; it also keeps a stale copy across launches, which must not happen.
- **Merging served rules over the bundled ones.** The served document is complete by contract and the library replaces; a merge would keep a rule the web release has removed, and an instance could never turn a sheet back into a push.
- **A fresh `PathConfiguration` per server.** `Navigator` reads `Hotwire.config.pathConfiguration` when it is built, so a new object would have to replace the global anyway, and a navigator already built would keep the old one; setting `sources` on the shared object needs neither.

## Behavior, as rules for `navigation.md` and `server.md`

- The bundled file is the first source and the fallback. The served copy, when the current server has one, replaces it for that server.
- The shell fetches at launch and after each switch, never blocks on it, never shows an error for it.
- Anything but a direct 200 with a JSON object holding a `rules` list is no served copy. So is a document the library cannot decode.
- No served copy is kept: not across a switch, not across a launch.
- Rules that arrive late apply to the next visit; the pages already shown keep their presentation (and the one exception above).
- Pages the served rules do not name push, as before.
- The tables in `navigation.md` and the bundled file describe the rules at an app release; a served copy may differ, and drift is expected and harmless.

## Test plan (test first)

Unit tests (Swift Testing, `ios/TrucebearerTests/`):

- `StubURLProtocol` (in `ServerCheckerTests.swift`) gains a reply with a body (`.respond(status:body:)`; the existing case keeps an empty one) and a stalled reply that never finishes. It keeps its static state, so the suites that use it must not run in parallel: the new fetcher suite and `ServerCheckerTests` sit under one serialized parent suite, which is how the existing `.serialized` guarantee is kept. Whether a stalled `URLProtocol` honours a short `timeoutIntervalForResource` is the first thing the fetcher test checks, before it is relied on; if it does not, the stalled stub case is dropped and the unit timeout case rests on `.fail(.timedOut)` and the UI stall.
- `ServedRulesFetcherTests`, with an injected session: the request is a GET of `<origin>/native/path-configuration/v1.json` with a ten-second timeout; a 200 with a valid document returns the bytes; 404, 500 and 204 return nil; a redirect is not followed and returns nil; a non-JSON body, a JSON array, an object with no `rules` and an object whose `rules` is not a list return nil; `.timedOut` and an untrusted certificate return nil; a stalled response, with a session whose resource timeout is short, returns nil.
- `NavigationRulesLoadTests`, with a private `PathConfiguration` and a fake fetcher (a small actor the test scripts per origin, answering at a moment the test chooses; it latches a release, so releasing an answer before the task has reached the fetcher still works, since `load` returns before its task runs):
  - `load` puts the bundled rules in force before the fetcher answers (the table's rows hold at once);
  - a served document that makes a bundled push a sheet changes `properties(for:)` after the task finishes, and one that makes a sheet a push does the opposite;
  - serving, then a second `load` for a server whose fetch fails, ends on the bundled table row for row;
  - a document the library cannot decode (a rule with no `patterns`) leaves the bundled rules;
  - a slow answer for the first load, released after a second `load` has begun, is dropped, and so is one released after a second `load` for the same server;
  - a failed fetch right after an earlier good one, on a new `NavigationRules` over the same private configuration (a relaunch), ends on bundled;
  - after a good fetch and apply, nothing exists under `Caches/Turbo` that did not exist before (the guard against the library's cache creeping back).

No `ShellCoordinator` unit test is added: its `start()` builds a real navigator and web views, and the sequencing worth testing is in `NavigationRules`. The coordinator's one call is covered by the UI tests.

UI tests (XCUITest, `ios/TrucebearerUITests/`, one new file), against the fixture server. `FixtureResponder` gains one answer, `/native/path-configuration/v1.json`, that a test sets to one of: 404 (the default, so every existing test is unchanged), a document, a non-JSON body, or a stall (the connection is accepted and never answered). That is a small addition to `FixtureResponder` and `FixtureServer`, and no new fixture pages.

- **Served rules change a page's presentation.** One launch against a document that makes `/page` a sheet (the bundled file pushes it) and `/games/new` a push (the bundled file opens it as a sheet): "Second page" opens as a sheet and "New game" pushes.
- **A served copy never applies to another instance.** Launch on a serving fixture and see `/page` open as a sheet; switch, through the Server screen, to a second fixture that answers 404 for the rules; "Second page" pushes and "New game" is a sheet again (bundled in force).
- **404, non-JSON and a stall each end on bundled rules, also on relaunch.** For each: launch one against the serving document and see `/page` as a sheet (so the good fetch is proven to have happened); terminate the app; relaunch against the same fixture origin with the answer changed to the failure; "Second page" pushes and "New game" is a sheet. A stalled relaunch needs no ten-second wait: a copy kept from launch one would be in force from the first moment, so the assertion holds while the request is still out, and the test ends by terminating the app.

**The race, and how the tests handle it.** The fixture logs a request before its answer is sent, and the app applies the rules on the main actor a moment after the answer arrives, so a test that taps "Second page" the instant it sees the log line could find the bundled rules. The "a served document wins" assertions therefore poll: tap "Second page"; if it pushed (a Back button appears) go Back and try again, until a 20-second deadline; the sheet outcome is the pass, and running out of time is the failure. The "bundled wins" assertions need no polling for the stale-copy claim, because bundled is in force from the first moment, but they would pass before the failure ever happened, so each first waits until the fixture log shows the rules request (answered, for 404 and non-JSON; received, for the stall) and only then asserts.

**The stall holds its connection.** `FixtureResponder` keeps a connection alive only through its pending `receive` and `send` closures, so a stalled answer that merely returns would let the connection close, and the app would see a transport error, not a wait. The responder keeps stalled connections in locked state and cancels them on `stop()`.

**The switch test.** It needs `launch(on:)`, `openServerScreen` and `replaceText`, which are private to `ServerUITests`; they move into an `XCTestCase` extension in the existing helpers file, a small edit that behaves the same for `ServerUITests`. The test dismisses the `/page` sheet (drag down, as `ShellNavigationUITests` does) before it taps `server-button`.

## Documents

- `navigation.md`: the opening sentence ("they live in one file both platform libraries read") says the bundled rules do, and a served copy can replace them. In "The rules file", the paragraph on where the rules come from is rewritten (bundled = first source and fallback, served = preferred, replace rather than merge, no copy kept, a failed fetch means bundled, late rules apply to the next visit with the web-process-recreation exception, and a sentence that the tables describe the bundled snapshot and a served copy may differ). "no copy is fetched from the server" is gone. The rest of the file belongs to other Issues and is left alone, except the closing sentence that says a changed sheet list is a `mobile` pull request, which gets "the bundled" before "rules file" so it stays true.
- `server.md`: a short section, "The served rules", after "The check" (same fetch style, ten seconds, no cookie, no cache, when it happens, what counts as no copy), because it is the second request the shell makes to a server it does not control.
- `README.md`: the manual check gains the steps below, and the "Recording what you found" bullet about fixing a wrong sheet in `path-configuration.json` says it is the bundled file. Nothing else in the file changes.
- `CHANGELOG.md`: one line under "Unreleased".

Manual check, added to the simulator walk: with the local web server (it serves the rules, web Issue #216) running, `curl -s http://localhost:3000/native/path-configuration/v1.json` answers the document, and the server's log shows one `GET /native/path-configuration/v1.json` for each launch and each switch to it; "Create a game" opens as a sheet. Pointed at an instance that answers 404 for that address, the app behaves the same, because the bundled rules are in force, and no error shows. A walk that does not find the fetch in the log is recorded as a failure.

## Constraints and conventions

- Swift 6 language mode; the fetcher is `Sendable`, `NavigationRules` and the coordinator are `@MainActor`. The app only calls the static `Hotwire.loadPathConfiguration(from:)` and never reads `Hotwire.config`; if the build still wants it, `@preconcurrency import HotwireNative` is the fallback.
- Every `.swift` file carries the MPL notice; `swift format` clean; present-tense docs that never cite this spec's number.
- A comment in the code points at `mobile/docs/navigation.md` or `server.md`, or gives the reason itself.
- Edits to shared files stay small and local: `ShellCoordinator` (one line plus the constructor), `FixtureResponder`/`FixtureServer` (one answer), `navigation.md` and `README.md` (the paragraphs named above).

## Left to the builder

- Exact names of the types and methods above.
- How the shared stub and `ServerCheckerTests` are placed under one serialized parent suite.
- How the fixture's stalled answer is torn down on `stop()` (the connection is cancelled with the listener).
