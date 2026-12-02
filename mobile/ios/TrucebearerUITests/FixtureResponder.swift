// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Network
import os

/// Answers one HTTP/1.1 request per connection from the pages in `Fixtures/`, then closes it.
///
/// `GET /` is the start page, titled with the start title. `/page` and `/games/new` are the
/// pages it links to, `/turbo.js` is the Turbo build every page loads, and `/up` answers with
/// `healthStatus` and no body. Anything else is a 404.
final class FixtureResponder: Sendable {
  var healthStatus: Int {
    get { health.withLock { $0 } }
    set { health.withLock { $0 = newValue } }
  }

  private let queue: DispatchQueue
  private let health = OSAllocatedUnfairLock(initialState: 200)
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
      "/turbo.js": Route(
        type: "text/javascript; charset=utf-8", body: Data(try Self.fixture("turbo.js").utf8)),
    ]
  }

  func serve(_ connection: NWConnection) {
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
    if parts.count != 3 {
      response = Self.response(status: 400)
    } else if parts[0] != "GET" {
      response = Self.response(status: 405)
    } else if path == "/up" {
      response = Self.response(status: healthStatus)
    } else if let route = routes[path] {
      response = Self.response(status: 200, type: route.type, body: route.body)
    } else {
      response = Self.response(status: 404)
    }

    connection.send(
      content: response,
      completion: .contentProcessed { _ in connection.cancel() })
  }

  private static func response(
    status: Int, type: String = "text/plain; charset=utf-8", body: Data = Data()
  ) -> Data {
    let head =
      "HTTP/1.1 \(status) \(reason(status))\r\n"
      + "Content-Type: \(type)\r\n"
      + "Content-Length: \(body.count)\r\n"
      + "Cache-Control: no-store\r\n"
      + "Connection: close\r\n\r\n"
    return Data(head.utf8) + body
  }

  private static func reason(_ status: Int) -> String {
    switch status {
    case 200: "OK"
    case 400: "Bad Request"
    case 404: "Not Found"
    case 405: "Method Not Allowed"
    case 500: "Internal Server Error"
    case 503: "Service Unavailable"
    default: "Status"
    }
  }
}
