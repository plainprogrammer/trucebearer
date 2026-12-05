// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import Trucebearer

/// Answers requests from a closure the running test sets; records every request it sees.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
  enum Reply {
    case respond(status: Int, body: Data = Data())
    case redirect(status: Int, to: URL)
    case fail(URLError.Code)
    /// Receives the request and never answers, so only a timeout or a cancellation ends it.
    case stall
  }

  private static let lock = NSLock()
  nonisolated(unsafe) private static var replies: [URL: Reply] = [:]
  nonisolated(unsafe) private static var seen: [URLRequest] = []

  static func reset(_ replies: [URL: Reply]) {
    lock.withLock {
      self.replies = replies
      seen = []
    }
  }

  static var requests: [URLRequest] { lock.withLock { seen } }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    guard let url = request.url else { return }
    let reply = Self.lock.withLock { () -> Reply? in
      Self.seen.append(request)
      return Self.replies[url]
    }
    func response(_ status: Int, headers: [String: String] = [:]) -> HTTPURLResponse {
      HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
    }
    switch reply {
    case .respond(let status, let body):
      client?.urlProtocol(self, didReceive: response(status), cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: body)
      client?.urlProtocolDidFinishLoading(self)
    case .stall:
      break
    case .redirect(let status, let target):
      client?.urlProtocol(
        self, wasRedirectedTo: URLRequest(url: target),
        redirectResponse: response(status, headers: ["Location": target.absoluteString]))
      // When the client refuses the redirect, the 302 itself is the response and must finish
      // loading; without this the request would sit until its timeout and fail for that reason.
      client?.urlProtocol(
        self, didReceive: response(status, headers: ["Location": target.absoluteString]),
        cacheStoragePolicy: .notAllowed)
      client?.urlProtocolDidFinishLoading(self)
    case .fail(let code):
      client?.urlProtocol(self, didFailWithError: URLError(code))
    case nil:
      client?.urlProtocol(self, didReceive: response(404), cacheStoragePolicy: .notAllowed)
      client?.urlProtocolDidFinishLoading(self)
    }
  }
}

/// Groups every suite that uses the static `StubURLProtocol`, so none of them runs in parallel
/// with another. The time limit applies to every test in them, so a broken stub or cancellation
/// fails instead of hanging the run.
@Suite(.serialized, .timeLimit(.minutes(1))) enum StubbedNetwork {}

/// Pins what counts as a server answering (mobile/docs/server.md, "The check").
extension StubbedNetwork {
  @Suite struct ServerCheckerTests {
    private let address = ServerAddress(stored: "https://play.example.org")!

    private func checker() -> ServerChecker {
      let configuration = URLSessionConfiguration.ephemeral
      configuration.protocolClasses = [StubURLProtocol.self]
      return ServerChecker(session: URLSession(configuration: configuration))
    }

    @Test func a200FromTheHealthRouteAnswers() async {
      StubURLProtocol.reset([address.healthURL: .respond(status: 200)])
      #expect(await checker().answers(address))
    }

    @Test(arguments: [204, 404, 500])
    func aNon200StatusDoesNotAnswer(_ status: Int) async {
      StubURLProtocol.reset([address.healthURL: .respond(status: status)])
      #expect(await checker().answers(address) == false)
    }

    @Test func aRedirectIsNotFollowedAndDoesNotAnswer() async {
      let target = URL(string: "https://elsewhere.example.net/up")!
      StubURLProtocol.reset([
        address.healthURL: .redirect(status: 302, to: target),
        target: .respond(status: 200),
      ])
      #expect(await checker().answers(address) == false)
      #expect(StubURLProtocol.requests.map(\.url) == [address.healthURL])
    }

    @Test(arguments: [URLError.Code.serverCertificateUntrusted, .timedOut])
    func aTransportFailureDoesNotAnswer(_ code: URLError.Code) async {
      StubURLProtocol.reset([address.healthURL: .fail(code)])
      #expect(await checker().answers(address) == false)
    }

    @Test func theRequestIsAGetOfTheHealthURLWithATenSecondTimeout() async {
      StubURLProtocol.reset([address.healthURL: .respond(status: 200)])
      _ = await checker().answers(address)
      let requests = StubURLProtocol.requests
      #expect(requests.count == 1)
      #expect(requests.first?.httpMethod == "GET")
      #expect(requests.first?.url == address.healthURL)
      #expect(requests.first?.timeoutInterval == 10)
    }
  }
}

/// Pins the session the check runs in (mobile/docs/server.md, "The check", "Fresh, bare and
/// bounded"): no cache, no cookies, and ten seconds for the whole check.
struct ServerCheckerSessionTests {
  private let configuration = ServerChecker().session.configuration

  @Test func theSessionHasNoCacheAndNoCookieStorage() {
    #expect(configuration.urlCache == nil)
    #expect(configuration.httpCookieStorage == nil)
  }

  @Test func theSessionNeverAnswersFromACache() {
    #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
  }

  @Test func theSessionSendsAndKeepsNoCookies() {
    #expect(configuration.httpShouldSetCookies == false)
  }

  @Test func theWholeCheckIsBoundedByTenSeconds() {
    #expect(configuration.timeoutIntervalForResource == 10)
  }
}
