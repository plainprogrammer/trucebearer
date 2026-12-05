// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

protocol ServedRulesFetching: Sendable {
  /// The server's navigation rules document, exactly as served, or nil when it gave none.
  func rules(for address: ServerAddress) async -> Data?
}

/// Asks a server for its navigation rules. Only a direct 200 whose body, at most 512 KiB, is a JSON
/// object with a `rules` list counts: a redirect means the server is not the one asked for, and any other
/// answer is not a rules document, so the shell keeps the bundled rules. Nothing is cached, so a
/// document never outlives the launch that fetched it (mobile/docs/server.md, "The served rules").
struct ServedRulesFetcher: ServedRulesFetching {
  /// A private session, so an answer never comes from a cache and no cookie goes with the
  /// request. The resource timeout bounds the whole fetch, because the request's own timeout
  /// only limits the wait between bytes and a server that trickles them would never finish.
  static let fetchingSession: URLSession = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    configuration.urlCache = nil
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.timeoutIntervalForResource = 10
    return URLSession(configuration: configuration)
  }()

  /// The most bytes a rules document may hold. A real document is a few kilobytes, so a larger
  /// body is not one, and refusing it keeps the library from parsing it on the main thread.
  private static let sizeCap = 512 * 1024

  private let session: URLSession

  init(session: URLSession = Self.fetchingSession) {
    self.session = session
  }

  func rules(for address: ServerAddress) async -> Data? {
    var request = URLRequest(url: address.pathConfigurationURL)
    request.httpMethod = "GET"
    request.timeoutInterval = 10
    do {
      let (data, response) = try await session.data(for: request, delegate: RefuseRedirects())
      guard (response as? HTTPURLResponse)?.statusCode == 200,
        data.count <= Self.sizeCap,
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        object["rules"] is [Any]
      else { return nil }
      return data
    } catch {
      return nil
    }
  }
}
