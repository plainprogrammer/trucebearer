// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import XCTest
import os

/// How long the first screen after launch, or after a server switch, may take to appear.
///
/// On a developer's Mac the first fixture page appears 1 to 2 seconds after the app goes
/// idle, and a failed first load in under 5. On the shared CI runner the first fixture page
/// took about 12 to 22 seconds to appear. 45 seconds leaves room for that while still failing
/// well before the job's own limit. Later waits in a test keep their shorter timeouts,
/// because by then the web view is warm.
let firstScreenTimeout: TimeInterval = 45

extension XCTestCase {
  /// Waits for the first screen after launch or after a server switch, which rebuilds the
  /// navigation and its web view from nothing. When it never appears, the failure says what is
  /// on screen instead, what the fixture server saw, and whether the server still answers the
  /// test runner itself, and attaches the app's whole element tree.
  @MainActor
  func waitForFirstScreen(
    _ element: XCUIElement, in app: XCUIApplication, server: FixtureServer?,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let started = Date()
    if element.waitForExistence(timeout: firstScreenTimeout) {
      print(
        "FIRST SCREEN after \(String(format: "%.1f", Date().timeIntervalSince(started))) s: \(element)"
      )
      return
    }

    let summary = describeFirstScreenFailure(of: element, in: app, server: server)
    print(summary)

    let tree = XCTAttachment(string: app.debugDescription)
    tree.name = "App element tree"
    tree.lifetime = .keepAlways
    add(tree)

    XCTFail(summary, file: file, line: line)
  }

  @MainActor
  private func describeFirstScreenFailure(
    of element: XCUIElement, in app: XCUIApplication, server: FixtureServer?
  ) -> String {
    let cantReach = app.staticTexts.matching(
      NSPredicate(format: "label BEGINSWITH %@", "Can't reach"))
    let libraryError = app.staticTexts["Error loading page"]
    let bars = app.navigationBars.allElementsBoundByIndex.map { "\"\($0.identifier)\"" }

    var lines = [
      "FIRST SCREEN MISSING after \(Int(firstScreenTimeout)) s: \(element)",
      "  app state: \(app.state.rawValue) (4 is running in the foreground)",
      "  navigation bars: \(bars.isEmpty ? "none" : bars.joined(separator: ", "))",
      "  \"Can't reach\" screen: "
        + (cantReach.firstMatch.exists ? "shown, \"\(cantReach.firstMatch.label)\"" : "not shown"),
      "  library's error view: "
        + (libraryError.exists ? "shown, \(libraryErrorDetail(app))" : "not shown"),
      "  web views: \(app.webViews.count)",
    ]
    if let server {
      let log = server.log
      lines.append("  fixture server \(server.origin) saw \(log.count) event(s):")
      lines += log.map { "    \($0)" }
      lines.append("  the runner's own GET /up: \(probe(server.origin))")
    }
    return lines.joined(separator: "\n")
  }

  /// The library's error view shows the error's description under its heading.
  @MainActor
  private func libraryErrorDetail(_ app: XCUIApplication) -> String {
    let labels = app.staticTexts.allElementsBoundByIndex.map(\.label)
    guard let index = labels.firstIndex(of: "Error loading page"), index + 1 < labels.count
    else { return "with no description" }
    return "\"\(labels[index + 1])\""
  }

  /// Asks the fixture server for `/up` from the test runner's own process, which tells a
  /// server that does not answer anyone from one that only the app cannot reach.
  private func probe(_ origin: String) -> String {
    guard let url = URL(string: origin + "/up") else { return "not a URL" }
    let outcome = OSAllocatedUnfairLock(initialState: "no response")
    let done = DispatchSemaphore(value: 0)
    var request = URLRequest(url: url)
    request.timeoutInterval = 5
    URLSession(configuration: .ephemeral).dataTask(with: request) { _, response, error in
      if let status = (response as? HTTPURLResponse)?.statusCode {
        outcome.withLock { $0 = "answered \(status)" }
      } else {
        outcome.withLock { $0 = "failed: \(error.map { "\($0)" } ?? "no response")" }
      }
      done.signal()
    }.resume()
    return done.wait(timeout: .now() + 6) == .success
      ? outcome.withLock { $0 } : "no reply within 6 s"
  }
}
