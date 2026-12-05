// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import Trucebearer

/// Pins what counts as a served rules document (mobile/docs/server.md, "The served rules").
extension StubbedNetwork {
  @Suite struct ServedRulesFetcherTests {
    private let address = ServerAddress(stored: "https://play.example.org")!

    private let document = Data(
      #"{"settings":{},"rules":[{"patterns":["^/page$"],"properties":{"context":"modal"}}]}"#
        .utf8)

    private func fetcher(timeout: TimeInterval? = nil) -> ServedRulesFetcher {
      let configuration = URLSessionConfiguration.ephemeral
      configuration.protocolClasses = [StubURLProtocol.self]
      if let timeout { configuration.timeoutIntervalForResource = timeout }
      return ServedRulesFetcher(session: URLSession(configuration: configuration))
    }

    @Test func theDefaultSessionKeepsNothingAndIsBoundedByTheResourceTimeout() {
      let configuration = ServedRulesFetcher.fetchingSession.configuration
      #expect(configuration.urlCache == nil)
      #expect(configuration.httpCookieStorage == nil)
      #expect(configuration.httpShouldSetCookies == false)
      #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
      #expect(configuration.timeoutIntervalForResource == 10)
    }

    @Test func theRequestIsAGetOfTheVersionOneAddressWithATenSecondTimeout() async {
      StubURLProtocol.reset([address.pathConfigurationURL: .respond(status: 200, body: document)])
      _ = await fetcher().rules(for: address)
      let requests = StubURLProtocol.requests
      #expect(requests.count == 1)
      #expect(requests.first?.httpMethod == "GET")
      #expect(requests.first?.url == address.pathConfigurationURL)
      #expect(requests.first?.timeoutInterval == 10)
    }

    @Test func aDocumentWithARulesListReturnsItsBytes() async {
      StubURLProtocol.reset([address.pathConfigurationURL: .respond(status: 200, body: document)])
      #expect(await fetcher().rules(for: address) == document)
    }

    @Test func anEmptyRulesListCountsAsADocument() async {
      let empty = Data(#"{"rules":[]}"#.utf8)
      StubURLProtocol.reset([address.pathConfigurationURL: .respond(status: 200, body: empty)])
      #expect(await fetcher().rules(for: address) == empty)
    }

    @Test(arguments: [204, 404, 500])
    func aNon200ReturnsNil(_ status: Int) async {
      StubURLProtocol.reset([
        address.pathConfigurationURL: .respond(status: status, body: document)
      ])
      #expect(await fetcher().rules(for: address) == nil)
    }

    @Test func aRedirectIsNotFollowedAndReturnsNil() async {
      let target = URL(string: "https://elsewhere.example.net/rules.json")!
      StubURLProtocol.reset([
        address.pathConfigurationURL: .redirect(status: 302, to: target),
        target: .respond(status: 200, body: document),
      ])
      #expect(await fetcher().rules(for: address) == nil)
      #expect(StubURLProtocol.requests.map(\.url) == [address.pathConfigurationURL])
    }

    @Test(arguments: ["not json", "[]", "{}", "{\"rules\": {}}", "{\"rules\": \"x\"}", ""])
    func aBodyThatIsNotAJSONObjectWithARulesListReturnsNil(_ body: String) async {
      StubURLProtocol.reset([
        address.pathConfigurationURL: .respond(status: 200, body: Data(body.utf8))
      ])
      #expect(await fetcher().rules(for: address) == nil)
    }

    @Test func aBodyJustUnderTheSizeCapIsADocument() async {
      let padding = String(repeating: "x", count: 512 * 1024 - 64)
      let body = Data(#"{"rules":[],"padding":"\#(padding)"}"#.utf8)
      #expect(body.count <= 512 * 1024)
      StubURLProtocol.reset([address.pathConfigurationURL: .respond(status: 200, body: body)])
      #expect(await fetcher().rules(for: address) == body)
    }

    @Test func aBodyOverTheSizeCapReturnsNil() async {
      let padding = String(repeating: "x", count: 512 * 1024)
      let body = Data(#"{"rules":[],"padding":"\#(padding)"}"#.utf8)
      #expect(body.count > 512 * 1024)
      StubURLProtocol.reset([address.pathConfigurationURL: .respond(status: 200, body: body)])
      #expect(await fetcher().rules(for: address) == nil)
    }

    @Test(arguments: [URLError.Code.serverCertificateUntrusted, .timedOut])
    func aTransportFailureReturnsNil(_ code: URLError.Code) async {
      StubURLProtocol.reset([address.pathConfigurationURL: .fail(code)])
      #expect(await fetcher().rules(for: address) == nil)
    }

    @Test func aStalledAnswerEndsAtTheResourceTimeout() async {
      StubURLProtocol.reset([address.pathConfigurationURL: .stall])
      let start = ContinuousClock.now
      #expect(await fetcher(timeout: 1).rules(for: address) == nil)
      #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test func aCancelledFetchReturnsNil() async {
      StubURLProtocol.reset([address.pathConfigurationURL: .stall])
      let fetcher = fetcher()
      let address = address
      let task = Task { await fetcher.rules(for: address) }
      while StubURLProtocol.requests.isEmpty { await Task.yield() }
      task.cancel()
      #expect(await task.value == nil)
    }
  }
}
