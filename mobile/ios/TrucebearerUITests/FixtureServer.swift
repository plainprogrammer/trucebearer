// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Network
import os

enum FixtureServerError: Error {
  case missingFixture(String)
  case listenerFailed(String)
}

/// A small HTTP/1.1 server on 127.0.0.1 that serves the pages in `Fixtures/`.
///
/// It runs in the UI test runner's process. The app under test runs on the same simulator,
/// so it reaches this server through the loopback address it shares with the runner.
/// Every response closes its connection, which keeps the server free of keep-alive state.
final class FixtureServer: Sendable {
  let origin: String

  /// The status `/up` answers with.
  var healthStatus: Int {
    get { responder.healthStatus }
    set { responder.healthStatus = newValue }
  }

  /// What the server answers at `/native/path-configuration/v1.json`.
  var rules: RulesAnswer {
    get { responder.rules }
    set { responder.rules = newValue }
  }

  /// Whether `/account` redirects to `/sign-in` (`FixtureResponder`).
  var signedOut: Bool {
    get { responder.signedOut }
    set { responder.signedOut = newValue }
  }

  /// Where `POST /sign-in/code` redirects (`FixtureResponder`).
  var codeLandsOn: String {
    get { responder.codeLandsOn }
    set { responder.codeLandsOn = newValue }
  }

  /// A path whose `GET` the server drops with no answer (`FixtureResponder`).
  var droppedPath: String? {
    get { responder.droppedPath }
    set { responder.droppedPath = newValue }
  }

  /// What the server has seen so far (`FixtureResponder.log`).
  var log: [String] { responder.log }

  private let listener: NWListener
  private let responder: FixtureResponder

  /// Returns once the listener is ready on a free port, or throws.
  init(startTitle: String = "Fixture start") throws {
    // The test waits for the listener on the main thread, so the queue runs at the same QoS.
    let queue = DispatchQueue(label: "FixtureServer", qos: .userInteractive)
    let responder = try FixtureResponder(startTitle: startTitle, queue: queue)

    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let listener = try NWListener(using: parameters)

    let ready = DispatchSemaphore(value: 0)
    let outcome = OSAllocatedUnfairLock<Result<Void, FixtureServerError>?>(initialState: nil)
    listener.stateUpdateHandler = { state in
      // Every change is logged, so a listener that fails after it was ready shows up too.
      responder.record("listener \(state)")
      switch state {
      case .ready:
        outcome.withLock { $0 = $0 ?? .success(()) }
        ready.signal()
      case .failed(let error):
        outcome.withLock { $0 = $0 ?? .failure(.listenerFailed("\(error)")) }
        ready.signal()
      default:
        break
      }
    }
    listener.newConnectionHandler = { connection in responder.serve(connection) }
    listener.start(queue: queue)

    let result = ready.wait(timeout: .now() + 10) == .success ? outcome.withLock { $0 } : nil
    guard case .success = result, let port = listener.port?.rawValue, port != 0 else {
      listener.cancel()
      if case .failure(let error) = result { throw error }
      throw FixtureServerError.listenerFailed("the listener was not ready within 10 seconds")
    }

    self.listener = listener
    self.responder = responder
    origin = "http://127.0.0.1:\(port)"
  }

  deinit {
    listener.cancel()
  }

  func stop() {
    listener.cancel()
    responder.cancelStalled()
  }
}
