// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Network
import os

/// What the fixture answers at `/native/path-configuration/v1.json`.
enum RulesAnswer: Sendable {
  /// A 404, as an instance that serves no rules answers.
  case notFound
  /// A 200 with this text as `application/json`.
  case document(String)
  /// A 200 with this text, which is not JSON, typed `text/html`.
  case body(String)
  /// The request is accepted and never answered, and its connection stays open.
  case stall
}

/// Answers one HTTP/1.1 request per connection from the pages in `Fixtures/`, then closes it.
///
/// `GET /` is the start page, titled with the start title. `/page` and `/games/new` are the
/// pages it links to, `/turbo.js` is the Turbo build every page loads, and `/up` answers with
/// `healthStatus` and no body. `/account` is the Account page, and `/sign-in` the Sign in page;
/// while `signedOut` is true, `/account` answers `303 See Other` to `/sign-in` instead, as the
/// web app does for a visitor who has not signed in. `/native/path-configuration/v1.json` answers
/// as `rules` says. Anything else is a 404.
///
/// It keeps a log of every connection and request, so a test whose first page never appears
/// can say whether the app reached the server at all.
final class FixtureResponder: Sendable {
  var healthStatus: Int {
    get { health.withLock { $0 } }
    set { health.withLock { $0 = newValue } }
  }

  /// The answer to the navigation rules request. A 404 until a test sets it.
  var rules: RulesAnswer {
    get { rulesAnswer.withLock { $0 } }
    set { rulesAnswer.withLock { $0 = newValue } }
  }

  /// Whether `/account` redirects to `/sign-in` instead of answering with the Account page.
  var signedOut: Bool {
    get { signedOutFlag.withLock { $0 } }
    set { signedOutFlag.withLock { $0 = newValue } }
  }

  /// One line per event, each stamped with the seconds since the responder was made.
  var log: [String] { events.withLock { $0 } }

  private let queue: DispatchQueue
  private let health = OSAllocatedUnfairLock(initialState: 200)
  private let rulesAnswer = OSAllocatedUnfairLock<RulesAnswer>(initialState: .notFound)
  /// Connections whose request was accepted and never answered. A connection stays alive only
  /// while something refers to it, so a stalled one is kept here until `cancelStalled()`.
  private let stalled = OSAllocatedUnfairLock<[NWConnection]>(initialState: [])
  private let signedOutFlag = OSAllocatedUnfairLock(initialState: false)
  private let events = OSAllocatedUnfairLock<[String]>(initialState: [])
  private let started = Date()
  private let routes: [String: Route]

  private struct Route: Sendable {
    let type: String
    let body: Data
  }

  init(startTitle: String, queue: DispatchQueue) throws {
    self.queue = queue
    let html = "text/html; charset=utf-8"
    let index = try Self.fixture("index.html")
      .replacingOccurrences(of: "{{title}}", with: startTitle)
    routes = [
      "/": Route(type: html, body: Data(index.utf8)),
      "/page": Route(type: html, body: Data(try Self.fixture("page.html").utf8)),
      "/games/new": Route(type: html, body: Data(try Self.fixture("games-new.html").utf8)),
      "/account": Route(type: html, body: Data(try Self.fixture("account.html").utf8)),
      "/sign-in": Route(type: html, body: Data(try Self.fixture("sign-in.html").utf8)),
      "/turbo.js": Route(
        type: "text/javascript; charset=utf-8", body: Data(try Self.fixture("turbo.js").utf8)),
    ]
  }

  func serve(_ connection: NWConnection) {
    record("connection accepted")
    connection.start(queue: queue)
    receive(on: connection, buffered: Data())
  }

  /// The UI test bundle's synchronized folder copies `Fixtures/` flat into its resources.
  private static func fixture(_ name: String) throws -> String {
    let file = name as NSString
    guard
      let url = Bundle(for: FixtureResponder.self).url(
        forResource: file.deletingPathExtension, withExtension: file.pathExtension),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { throw FixtureServerError.missingFixture(name) }
    return text
  }

  /// Reads until the end of the request head. The fixtures take no request bodies.
  private func receive(on connection: NWConnection, buffered: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) {
      content, _, isComplete, error in
      var data = buffered
      if let content { data.append(content) }
      if data.range(of: Data("\r\n\r\n".utf8)) != nil {
        self.respond(to: data, on: connection)
      } else if isComplete || error != nil || data.count > 65536 {
        self.record(
          "connection closed before a full request (\(error.map { "\($0)" } ?? "no error"))")
        connection.cancel()
      } else {
        self.receive(on: connection, buffered: data)
      }
    }
  }

  private func respond(to request: Data, on connection: NWConnection) {
    let requestLine =
      String(decoding: request, as: UTF8.self)
      .split(separator: "\r\n", maxSplits: 1).first ?? ""
    let parts = requestLine.split(separator: " ")
    let target = parts.count == 3 ? String(parts[1]) : ""
    let path = String(target.split(separator: "?", maxSplits: 1).first ?? "")

    let response: Data
    if parts.count == 3, parts[0] == "GET", path == Self.rulesPath,
      case .stall = rules
    {
      record("\(requestLine) -> stalled")
      stalled.withLock { $0.append(connection) }
      return
    }
    if parts.count != 3 {
      response = Self.response(status: 400)
    } else if parts[0] != "GET" {
      response = Self.response(status: 405)
    } else if path == "/up" {
      response = Self.response(status: healthStatus)
    } else if path == Self.rulesPath {
      response = rulesResponse()
    } else if path == "/account" && signedOut {
      response = Self.response(status: 303, location: "/sign-in")
    } else if let route = routes[path] {
      response = Self.response(status: 200, type: route.type, body: route.body)
    } else {
      response = Self.response(status: 404)
    }

    let status = String(decoding: response.prefix(12).dropFirst(9), as: UTF8.self)
    record("\(requestLine) -> \(status)")
    connection.send(
      content: response,
      completion: .contentProcessed { error in
        if let error { self.record("sending the answer to \(requestLine) failed: \(error)") }
        connection.cancel()
      })
  }

  /// Cancels every connection `rules = .stall` left unanswered.
  func cancelStalled() {
    let connections = stalled.withLock { held in
      defer { held = [] }
      return held
    }
    for connection in connections { connection.cancel() }
  }

  private static let rulesPath = "/native/path-configuration/v1.json"

  private func rulesResponse() -> Data {
    switch rules {
    case .document(let text):
      Self.response(status: 200, type: "application/json", body: Data(text.utf8))
    case .body(let text):
      Self.response(status: 200, type: "text/html; charset=utf-8", body: Data(text.utf8))
    case .notFound, .stall:
      Self.response(status: 404)
    }
  }

  func record(_ event: String) {
    let seconds = String(format: "%.2f", Date().timeIntervalSince(started))
    events.withLock { $0.append("\(seconds)s \(event)") }
  }

  private static func response(
    status: Int, type: String = "text/plain; charset=utf-8", body: Data = Data(),
    location: String? = nil
  ) -> Data {
    let head =
      "HTTP/1.1 \(status) \(reason(status))\r\n"
      + "Content-Type: \(type)\r\n"
      + (location.map { "Location: \($0)\r\n" } ?? "")
      + "Content-Length: \(body.count)\r\n"
      + "Cache-Control: no-store\r\n"
      + "Connection: close\r\n\r\n"
    return Data(head.utf8) + body
  }

  private static func reason(_ status: Int) -> String {
    switch status {
    case 200: "OK"
    case 303: "See Other"
    case 400: "Bad Request"
    case 404: "Not Found"
    case 405: "Method Not Allowed"
    case 500: "Internal Server Error"
    case 503: "Service Unavailable"
    default: "Status"
    }
  }
}
