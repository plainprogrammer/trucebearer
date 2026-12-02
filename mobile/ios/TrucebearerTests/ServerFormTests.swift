// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import Trucebearer

/// Answers with a fixed result and records every address it is asked about.
final class FakeChecker: ServerChecking, @unchecked Sendable {
  private let lock = NSLock()
  private let result: Bool
  private var seen: [ServerAddress] = []

  init(answers result: Bool) {
    self.result = result
  }

  var asked: [ServerAddress] { lock.withLock { seen } }

  func answers(_ address: ServerAddress) async -> Bool {
    lock.withLock { seen.append(address) }
    return result
  }
}

/// Pins Save and its messages (mobile/docs/server.md, "The Server screen").
@MainActor
struct ServerFormTests {
  private let suite = "ServerFormTests-\(UUID().uuidString)"
  private let defaults: UserDefaults
  private let store: ServerStore
  private let previous = ServerAddress(stored: "https://old.example.org")!

  init() {
    defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    store = ServerStore(defaults: defaults)
    store.save(previous)
  }

  /// What the suite holds on disk. Read from the persistent domain because other suites change
  /// the process's argument domain, which would shadow the key in `string(forKey:)`.
  private var savedOrigin: String? {
    defaults.persistentDomain(forName: suite)?[ServerStore.key] as? String
  }

  @Test func theTextsComeFromTheCurrentAndTheDefaultServer() {
    let form = ServerForm(store: store, checker: FakeChecker(answers: true))
    #expect(form.currentText == "old.example.org")
    #expect(form.defaultText == "play.trucebearer.app")
  }

  @Test func anAddressTheCheckerAcceptsSucceedsWithoutSaving() async {
    let checker = FakeChecker(answers: true)
    let form = ServerForm(store: store, checker: checker)

    let result = await form.submit("play.example.org")

    let expected = ServerAddress(stored: "https://play.example.org")!
    #expect(result == .success(expected))
    #expect(checker.asked == [expected])
    #expect(store.current == previous)
    #expect(savedOrigin == previous.origin)
  }

  @Test func anAddressTheCheckerRefusesFailsWithoutSaving() async {
    let checker = FakeChecker(answers: false)
    let form = ServerForm(store: store, checker: checker)

    let result = await form.submit("play.example.org")

    #expect(result == .failure(.noAnswer))
    #expect(checker.asked.count == 1)
    #expect(store.current == previous)
    #expect(savedOrigin == previous.origin)
  }

  @Test(arguments: [
    ("", ServerAddressError.empty),
    ("not an address", .notAnAddress),
    ("play.example.org/games", .hasMoreThanHost),
    ("http://play.example.org", .insecure),
  ])
  func anAddressErrorComesBackWithoutAskingTheChecker(_ text: String, _ error: ServerAddressError)
    async
  {
    let checker = FakeChecker(answers: true)
    let form = ServerForm(store: store, checker: checker)

    let result = await form.submit(text)

    #expect(result == .failure(.address(error)))
    #expect(checker.asked.isEmpty)
    #expect(store.current == previous)
    #expect(savedOrigin == previous.origin)
  }

  @Test(arguments: [
    (ServerFormError.address(.empty), "Enter a host name, such as play.example.org."),
    (.address(.notAnAddress), "Enter a host name, such as play.example.org."),
    (.address(.hasMoreThanHost), "Enter only the host name, with nothing after it."),
    (.address(.insecure), "Use https, unless the server is on your own network."),
    (.noAnswer, "No server answered at that address."),
  ])
  func eachErrorHasItsMessage(_ error: ServerFormError, _ message: String) {
    let form = ServerForm(store: store, checker: FakeChecker(answers: true))
    #expect(form.message(for: error) == message)
  }
}
