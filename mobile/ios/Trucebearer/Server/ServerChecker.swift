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
  private let session: URLSession

  init(session: URLSession = .shared) {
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
