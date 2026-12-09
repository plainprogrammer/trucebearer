// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// A complete rules document that opens `/page` as a sheet. `/games/new`, which the bundled
/// rules open as a sheet, is not one in it, so a test can tell the served rules from the
/// bundled ones by either page.
let servedSheetsSecondPage = #"""
  {
    "settings": {},
    "rules": [
      {
        "patterns": [".*"],
        "properties": { "context": "default", "pull_to_refresh_enabled": true }
      },
      {
        "patterns": ["^/$"],
        "properties": { "presentation": "replace_root" }
      },
      {
        "patterns": ["^/page/?(\\?.*)?$"],
        "properties": { "context": "modal", "pull_to_refresh_enabled": false }
      }
    ]
  }
  """#

extension XCTestCase {
  /// Starts a fixture server that this test stops on teardown.
  func startServer(startTitle: String = "Fixture start") throws -> FixtureServer {
    let server = try FixtureServer(startTitle: startTitle)
    addTeardownBlock { server.stop() }
    // Teardown blocks run last-in first-out, so this one reads the log before the server stops.
    // A failure the test runner raises itself, such as a UI query that times out, carries no
    // message of ours, so the log is printed for it here.
    // Teardown runs on the test's own thread, after the test has ended, so reading it is safe.
    nonisolated(unsafe) let test = self
    addTeardownBlock {
      guard (test.testRun?.totalFailureCount ?? 0) > 0 else { return }
      print(
        "The fixture server at \(server.origin) saw:\n"
          + server.log.map { "  \($0)" }.joined(separator: "\n"))
    }
    return server
  }

  @MainActor
  func launch(on origin: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-ServerOrigin", origin]
    app.launch()
    return app
  }

  /// Waits for the start page the app launched on, opens the Server screen from it, and
  /// returns its field.
  @MainActor
  func openServerScreen(_ app: XCUIApplication, from server: FixtureServer) -> XCUIElement {
    waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)
    app.buttons["server-button"].tap()
    let field = app.textFields["server-field"]
    XCTAssertTrue(field.waitForExistence(timeout: controlTimeout))
    return field
  }

  /// Empties the field with its clear button, then types the text. The clear button is the
  /// field's only button and the system words its label, so it is found by position, not by
  /// the English "Clear text", and the test passes on a simulator set to another language.
  @MainActor
  func replaceText(in field: XCUIElement, with text: String) {
    field.tap()
    field.buttons.firstMatch.tap()
    field.typeText(text)
  }

  /// How many times the app has asked the server for its navigation rules. The responder logs
  /// the request once, when it answers or stalls it.
  func rulesRequests(in server: FixtureServer) -> Int {
    server.log.filter {
      $0.contains("GET /native/path-configuration/v1.json HTTP/1.1 -> ")
    }.count
  }

  /// Waits until the server has seen the rules request this many times.
  func waitForRulesRequest(
    number: Int, on server: FixtureServer, timeout: TimeInterval = 20,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let end = Date().addingTimeInterval(timeout)
    while rulesRequests(in: server) < number {
      if Date() >= end {
        XCTFail(
          "The rules request number \(number) never reached \(server.origin). Its log:\n"
            + server.log.map { "  \($0)" }.joined(separator: "\n"),
          file: file, line: line)
        return
      }
      Thread.sleep(forTimeInterval: 0.2)
    }
  }

  /// How many times the server has been asked for the start page. The arrow is the answer's
  /// mark in the log, so the line that says an answer failed to send is not counted.
  func startPageLoads(_ server: FixtureServer) -> Int {
    server.log.filter { $0.contains("GET / HTTP/1.1 -> ") }.count
  }

  /// Waits until the server has logged `count` requests for `path`, so a test that follows a
  /// redirect or a replace does not tap before the page has been fetched.
  @MainActor
  func waitForRequests(
    to path: String, count: Int, server: FixtureServer,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let deadline = Date().addingTimeInterval(pageTimeout)
    func seen() -> Int { server.log.filter { $0.contains("GET \(path) HTTP/1.1") }.count }
    while seen() < count && Date() < deadline {
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    XCTAssertGreaterThanOrEqual(
      seen(), count, "the server never logged \(count) requests for \(path): \(server.log)",
      file: file, line: line)
  }

  /// How many times the server has answered `GET path`, whatever the status.
  func requestCount(to path: String, in server: FixtureServer) -> Int {
    server.log.filter { $0.contains("GET \(path) HTTP/1.1 -> ") }.count
  }

  /// Closes the sheet with its Close control and waits until the sheet is gone, so a later tap
  /// never lands under a moving sheet. Every test that dismisses a sheet uses this and never
  /// drags: the control is found by identifier, never by the system's word for it.
  @MainActor
  func dismissSheet(
    _ sheet: XCUIElement, in app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let close = sheet.buttons["sheet-close-button"]
    guard close.waitForExistence(timeout: controlTimeout) else {
      XCTFail("The sheet \(sheet) has no Close control.", file: file, line: line)
      return
    }
    close.tap()
    XCTAssertTrue(
      sheet.waitForNonExistence(timeout: pageTimeout),
      "The sheet \(sheet) was still there after its Close control was tapped.",
      file: file, line: line)
  }

  /// Drags the sheet by its bar to the bottom of the screen, the way a person dismisses it,
  /// and waits until it is gone.
  ///
  /// A drag synthesized by the test runner can end before the sheet's pan recognizer has begun,
  /// which leaves the sheet exactly where it was, so repeating it is safe. This is the only
  /// test helper that exercises the gesture, so it keeps the retry; every other dismissal taps
  /// the Close control (`dismissSheet`).
  @MainActor
  func swipeSheetDown(
    _ sheet: XCUIElement, in app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let attempts = 3
    for attempt in 1...attempts {
      let grip = sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
      grip.press(forDuration: 0.1, thenDragTo: bottom)
      if sheet.waitForNonExistence(
        timeout: attempt == attempts ? pageTimeout : controlTimeout)
      {
        return
      }
    }
    XCTFail("The sheet \(sheet) was still there after \(attempts) drags.", file: file, line: line)
  }

  /// How a page that was just opened sits on the navigation: pushed onto the start page's
  /// stack, or as a sheet over it.
  enum PagePresentation: Sendable {
    case pushed, sheet, neither
  }

  /// Waits for `page`'s bar and says how the page was presented, once that is settled.
  ///
  /// A page is called pushed only when its Back button shows, never because the button is
  /// missing, since a page that is still being pushed has none yet and can show both bars. A
  /// sheet is two bars on screen and no Back button, seen twice a second apart, so a page
  /// still sliding in is not taken for one. `.neither` means neither outcome showed within
  /// the timeout.
  @MainActor
  func settledPresentation(
    of page: XCUIElement, over start: XCUIElement, timeout: TimeInterval = pageTimeout
  ) -> PagePresentation {
    let back = page.buttons["BackButton"]
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
      if back.exists { return .pushed }
      if page.exists && start.exists {
        Thread.sleep(forTimeInterval: 1)
        if !back.exists && page.exists && start.exists { return .sheet }
      } else {
        Thread.sleep(forTimeInterval: 0.25)
      }
    }
    return .neither
  }

  /// Taps "Second page" on the start page until it opens as a sheet, which only happens once
  /// the served rules have been applied. Rules that land after the first tap leave that page
  /// pushed, so a pushed page goes Back and the tap is tried again until the deadline.
  @MainActor
  func waitForSecondPageToBeASheet(
    in app: XCUIApplication, server: FixtureServer, deadline: TimeInterval = 20,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    waitForFirstScreen(
      app.navigationBars["Fixture start"], in: app, server: server, file: file, line: line)
    let second = app.navigationBars["Second page"]
    let start = app.navigationBars["Fixture start"]
    let end = Date().addingTimeInterval(deadline)

    while true {
      XCTAssertTrue(
        app.buttons["server-button"].waitForExistence(timeout: pageTimeout), file: file, line: line)
      app.links["Second page"].tap()

      switch settledPresentation(of: second, over: start) {
      case .sheet:
        return
      case .pushed:
        if Date() >= end {
          XCTFail(
            "\"Second page\" still pushed after \(Int(deadline)) s: the served rules never applied."
              + " The fixture server's log:\n"
              + server.log.map { "  \($0)" }.joined(separator: "\n"),
            file: file, line: line)
          return
        }
        second.buttons["BackButton"].tap()
        XCTAssertTrue(
          start.waitForExistence(timeout: firstScreenTimeout), file: file, line: line)
      case .neither:
        XCTFail("\"Second page\" neither pushed nor opened as a sheet.", file: file, line: line)
        return
      }
    }
  }
}

extension XCTestCase {
  /// Starts a fixture server for this test, launches the app pointed at it, and waits for the
  /// start page. With `signedOut`, the server sends `/account` and `/games/new` to `/sign-in`, as
  /// the web app does for a visitor who has not signed in.
  @MainActor
  func launchAgainstFixture(signedOut: Bool = false, arguments: [String] = []) throws -> (
    app: XCUIApplication, server: FixtureServer
  ) {
    continueAfterFailure = false
    let server = try FixtureServer()
    server.signedOut = signedOut
    addTeardownBlock { server.stop() }

    let app = XCUIApplication()
    app.launchArguments = ["-ServerOrigin", server.origin] + arguments
    app.launch()
    waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)
    return (app, server)
  }
}
