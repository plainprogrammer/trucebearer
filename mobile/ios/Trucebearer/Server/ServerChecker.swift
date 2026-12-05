// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

protocol ServerChecking: Sendable {
  func answers(_ address: ServerAddress) async -> Bool
}

/// Asks a server's health route whether it answers. Only a direct 200 counts: a redirect is
/// not followed, because a server that sends the app elsewhere is not the server asked for.
struct ServerChecker: ServerChecking {
  /// A private session, so an answer never comes from a cache and no cookie goes with the
  /// question. The resource timeout bounds the whole check, because the request's own timeout
  /// only limits the wait between bytes and a server that trickles them would hold Save.
  private static let checkingSession: URLSession = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    configuration.urlCache = nil
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.timeoutIntervalForResource = 10
    return URLSession(configuration: configuration)
  }()

  /// Internal so a test can read the settings the default session carries.
  let session: URLSession

  init(session: URLSession = Self.checkingSession) {
    self.session = session
  }

  func answers(_ address: ServerAddress) async -> Bool {
    var request = URLRequest(url: address.healthURL)
    request.httpMethod = "GET"
    request.timeoutInterval = 10
    do {
      let (_, response) = try await session.data(for: request, delegate: RefuseRedirects())
      return (response as? HTTPURLResponse)?.statusCode == 200
    } catch {
      return false
    }
  }
}

private final class RefuseRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}
