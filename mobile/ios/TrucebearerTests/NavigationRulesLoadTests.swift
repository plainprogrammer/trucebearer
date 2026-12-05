// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative
import Testing

@testable import Trucebearer

private let bundled = Bundle.main.url(forResource: "path-configuration", withExtension: "json")!
private let one = ServerAddress(stored: "http://127.0.0.1:1")!
private let two = ServerAddress(stored: "http://127.0.0.1:2")!

/// A served document that opens `/page` as a sheet and pushes `/games/new`. It keeps the
/// catch-all and the root rule, as every real document does.
private let sheetsSecondPage = Data(
  #"""
  {"settings":{},"rules":[
    {"patterns":[".*"],"properties":{"context":"default"}},
    {"patterns":["^/$"],"properties":{"context":"default","presentation":"replace_root"}},
    {"patterns":["^/page/?(\\?.*)?$"],"properties":{"context":"modal"}}
  ]}
  """#.utf8)

/// Pushes `/games/new`, which the bundled rules open as a sheet.
private let pushesNewGame = Data(
  #"""
  {"settings":{},"rules":[
    {"patterns":[".*"],"properties":{"context":"default"}}
  ]}
  """#.utf8)

/// A rule with no `patterns`, which the library refuses to decode.
private let undecodable = Data(#"{"rules":[{"properties":{}}]}"#.utf8)

/// Answers `ServedRulesFetching` calls from a script the test sets up, and counts them.
private actor FakeFetcher: ServedRulesFetching {
  /// Answers one held call, whenever the test releases it. A release made before the call
  /// arrives is kept, so the order never matters. It waits on a plain continuation with no
  /// cancellation handler, so a document released after cancellation still reaches the
  /// cancelled task.
  final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var answer: Data??
    private var waiter: CheckedContinuation<Data?, Never>?

    func release(with data: Data?) {
      let waiter = lock.withLock { () -> CheckedContinuation<Data?, Never>? in
        if let waiter = self.waiter {
          self.waiter = nil
          return waiter
        }
        answer = .some(data)
        return nil
      }
      waiter?.resume(returning: data)
    }

    func wait() async -> Data? {
      await withCheckedContinuation { continuation in
        let ready = lock.withLock { () -> Data?? in
          if let answer { return answer }
          waiter = continuation
          return nil
        }
        if let ready { continuation.resume(returning: ready) }
      }
    }
  }

  private var served: [String: Data?] = [:]
  private var gates: [String: [Gate]] = [:]
  private var called: [String: Int] = [:]

  /// Every call for `origin` answers at once with `data`.
  func serve(_ data: Data?, for origin: String) {
    served[origin] = .some(data)
  }

  /// Queues a gate: the nth `hold` for an origin pairs with that origin's nth held call.
  func hold(for origin: String) -> Gate {
    let gate = Gate()
    gates[origin, default: []].append(gate)
    return gate
  }

  func calls(for origin: String) -> Int { called[origin, default: 0] }

  func waitForCall(number: Int, for origin: String) async {
    while calls(for: origin) < number { await Task.yield() }
  }

  func rules(for address: ServerAddress) async -> Data? {
    called[address.origin, default: 0] += 1
    if let gate = gates[address.origin]?.first {
      gates[address.origin]?.removeFirst()
      return await gate.wait()
    }
    return served[address.origin] ?? nil
  }
}

/// Pins how served rules replace and fall back to the bundled ones
/// (mobile/docs/navigation.md, "The rules file").
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct NavigationRulesLoadTests {
  private let configuration = PathConfiguration()
  private let fetcher = FakeFetcher()

  private func rules(
    fetcher: ServedRulesFetching? = nil,
    record: (@MainActor ([PathConfiguration.Source]) -> Void)? = nil
  ) -> NavigationRules {
    let configuration = configuration
    return NavigationRules(
      bundled: bundled, fetcher: fetcher ?? self.fetcher,
      setSources: {
        configuration.sources = $0
        record?($0)
      })
  }

  private func expectBundledTable() {
    for row in NavigationRulesTests.table {
      NavigationRulesTests.expect(row, in: configuration.properties(for: row.path))
    }
  }

  @Test func theBundledRulesAreInForceBeforeTheFetcherAnswers() async {
    let gate = await fetcher.hold(for: one.origin)
    let task = rules().load(for: one)
    #expect(configuration.properties(for: "/games/new")["context"] as? String == "modal")
    #expect(configuration.properties(for: "/page")["context"] as? String == "default")
    gate.release(with: nil)
    await task.value
  }

  @Test func aServedDocumentChangesAPagesPresentation() async {
    await fetcher.serve(sheetsSecondPage, for: one.origin)
    await rules().load(for: one).value
    #expect(configuration.properties(for: "/page")["context"] as? String == "modal")
    #expect(configuration.properties(for: "/games/new")["context"] as? String == "default")
  }

  @Test func aServedDocumentCanTurnASheetIntoAPush() async {
    await fetcher.serve(pushesNewGame, for: one.origin)
    await rules().load(for: one).value
    #expect(configuration.properties(for: "/games/new")["context"] as? String == "default")
    #expect(configuration.properties(for: "/games/new")["presentation"] == nil)
  }

  @Test func aFailedFetchAfterAGoodOneEndsOnTheBundledRules() async {
    let navigationRules = rules()
    await fetcher.serve(sheetsSecondPage, for: one.origin)
    await navigationRules.load(for: one).value
    await fetcher.serve(nil, for: two.origin)
    await navigationRules.load(for: two).value
    expectBundledTable()
  }

  @Test func aRelaunchAfterAGoodFetchEndsOnTheBundledRulesWhenTheFetchFails() async {
    await fetcher.serve(sheetsSecondPage, for: one.origin)
    await rules().load(for: one).value
    let relaunched = FakeFetcher()
    await relaunched.serve(nil, for: one.origin)
    await rules(fetcher: relaunched).load(for: one).value
    expectBundledTable()
  }

  @Test func anUndecodableDocumentLeavesTheBundledRules() async {
    await fetcher.serve(undecodable, for: one.origin)
    await rules().load(for: one).value
    expectBundledTable()
  }

  @Test func aSlowAnswerForAServerThePersonLeftIsDropped() async {
    let navigationRules = rules()
    let gate = await fetcher.hold(for: one.origin)
    let first = navigationRules.load(for: one)
    await fetcher.waitForCall(number: 1, for: one.origin)
    await fetcher.serve(nil, for: two.origin)
    let second = navigationRules.load(for: two)
    await second.value
    gate.release(with: sheetsSecondPage)
    await first.value
    expectBundledTable()
  }

  @Test func aSlowAnswerFromAnEarlierLoadOfTheSameServerIsDropped() async {
    let navigationRules = rules()
    let early = await fetcher.hold(for: one.origin)
    let late = await fetcher.hold(for: one.origin)
    let first = navigationRules.load(for: one)
    await fetcher.waitForCall(number: 1, for: one.origin)
    let second = navigationRules.load(for: one)
    await fetcher.waitForCall(number: 2, for: one.origin)
    early.release(with: sheetsSecondPage)
    late.release(with: nil)
    await first.value
    await second.value
    expectBundledTable()
  }

  @Test func aFetchAndApplyNeverUseTheLibrariesServerSource() async throws {
    let turbo = try #require(
      FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    ).appendingPathComponent("Turbo")
    let before = try? FileManager.default.contentsOfDirectory(atPath: turbo.path).sorted()
    var recorded: [[PathConfiguration.Source]] = []
    await fetcher.serve(sheetsSecondPage, for: one.origin)
    await rules(record: { recorded.append($0) }).load(for: one).value
    #expect(!recorded.isEmpty)
    for sources in recorded {
      for source in sources {
        if case .server = source { Issue.record("a .server source was used") }
      }
    }
    #expect(recorded.last == [.file(bundled), .data(sheetsSecondPage)])
    let after = try? FileManager.default.contentsOfDirectory(atPath: turbo.path).sorted()
    #expect(before == after)
  }
}
