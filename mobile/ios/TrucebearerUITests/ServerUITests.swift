// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The Server screen, and the screen shown when the server cannot be reached.
final class ServerUITests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  /// Starts a fixture server that this test stops on teardown.
  private func startServer(startTitle: String = "Fixture start") throws -> FixtureServer {
    let server = try FixtureServer(startTitle: startTitle)
    addTeardownBlock { server.stop() }
    return server
  }

  @MainActor
  private func launch(on origin: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-ServerOrigin", origin]
    app.launch()
    return app
  }

  /// Launches on a server that has stopped, so the start page cannot load.
  @MainActor
  private func launchOnUnreachableServer() throws -> (XCUIApplication, String) {
    let server = try FixtureServer()
    let origin = server.origin
    server.stop()
    let app = launch(on: origin)
    waitForFirstScreen(app.staticTexts["Can't reach \(origin)."], in: app, server: nil)
    return (app, origin)
  }

  /// Waits for the start page the app launched on, opens the Server screen from it, and
  /// returns its field.
  @MainActor
  private func openServerScreen(_ app: XCUIApplication, from server: FixtureServer) -> XCUIElement {
    waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)
    app.buttons["server-button"].tap()
    let field = app.textFields["server-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    return field
  }

  /// Empties the field with its clear button, then types the text. The clear button is the
  /// field's only button and the system words its label, so it is found by position, not by
  /// the English "Clear text", and the test passes on a simulator set to another language.
  @MainActor
  private func replaceText(in field: XCUIElement, with text: String) {
    field.tap()
    field.buttons.firstMatch.tap()
    field.typeText(text)
  }

  @MainActor
  func testAnUnreachableServerOffersAChange() throws {
    let (app, _) = try launchOnUnreachableServer()

    XCTAssertTrue(app.buttons["error-try-again"].exists)
    XCTAssertEqual(app.buttons["error-try-again"].label, "Try again")
    XCTAssertTrue(app.buttons["error-change-server"].exists)
    XCTAssertEqual(app.buttons["error-change-server"].label, "Change server")
  }

  @MainActor
  func testCancellingTheChangeKeepsTheErrorScreen() throws {
    let (app, _) = try launchOnUnreachableServer()

    app.buttons["error-change-server"].tap()
    let cancel = app.navigationBars["Server"].buttons["Cancel"]
    XCTAssertTrue(cancel.waitForExistence(timeout: 5))
    cancel.tap()

    XCTAssertTrue(app.navigationBars["Server"].waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["error-try-again"].exists)
  }

  @MainActor
  func testChangingTheServerFromTheErrorScreenLoadsItsStartPage() throws {
    let (app, _) = try launchOnUnreachableServer()
    let other = try startServer(startTitle: "Other start")

    app.buttons["error-change-server"].tap()
    let field = app.textFields["server-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    replaceText(in: field, with: other.origin)
    app.buttons["server-save"].tap()

    // The new server's start page is the first page this launch loads.
    let bar = app.navigationBars["Other start"]
    waitForFirstScreen(bar, in: app, server: other)
    XCTAssertTrue(bar.buttons["server-button"].exists)
    XCTAssertFalse(app.buttons["error-try-again"].exists)
  }

  @MainActor
  func testChangingTheServerLoadsItsStartPage() throws {
    let first = try startServer()
    let second = try startServer(startTitle: "Other start")
    let app = launch(on: first.origin)

    let field = openServerScreen(app, from: first)
    XCTAssertEqual(field.value as? String, first.origin)
    replaceText(in: field, with: second.origin)
    app.buttons["server-save"].tap()

    // Switching builds a new navigator, so this is its first page.
    let other = app.navigationBars["Other start"]
    waitForFirstScreen(other, in: app, server: second)
    XCTAssertTrue(other.buttons["server-button"].exists)
    XCTAssertFalse(app.navigationBars["Server"].exists)
    XCTAssertFalse(app.textFields["server-field"].exists)
  }

  @MainActor
  func testAServerThatDoesNotAnswerIsNotSaved() throws {
    let first = try startServer()
    let second = try startServer(startTitle: "Other start")
    second.healthStatus = 404
    let app = launch(on: first.origin)

    let field = openServerScreen(app, from: first)
    replaceText(in: field, with: second.origin)
    app.buttons["server-save"].tap()

    let message = app.staticTexts["server-message"]
    XCTAssertTrue(message.waitForExistence(timeout: 15))
    XCTAssertEqual(message.label, "No server answered at that address.")

    app.navigationBars["Server"].buttons["Cancel"].tap()

    XCTAssertTrue(app.navigationBars["Server"].waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)
    XCTAssertFalse(app.navigationBars["Other start"].exists)
  }

  @MainActor
  func testUseTheDefaultFillsTheField() throws {
    let server = try startServer()
    let app = launch(on: server.origin)

    let field = openServerScreen(app, from: server)
    app.buttons["server-use-default"].tap()

    XCTAssertEqual(field.value as? String, "play.trucebearer.app")
  }
}
