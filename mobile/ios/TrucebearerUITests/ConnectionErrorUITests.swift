// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The "Can't reach" screen over a page that failed after the app had loaded one, and what it
/// does once the server answers again (mobile/docs/server.md, "The 'Can't reach' screen"). The
/// fixture server drops one path's connection, which is how that page looks to the app when the
/// server cannot be reached.
final class ConnectionErrorUITests: XCTestCase {
  /// Loads the start page, then follows `link` to `path`, which the server drops, and waits for
  /// the screen.
  @MainActor
  private func showScreen(following link: String, to path: String) throws -> (
    XCUIApplication, FixtureServer
  ) {
    let (app, server) = try launchAgainstFixture()
    server.droppedPath = path
    app.links[link].tap()
    XCTAssertTrue(app.buttons["error-try-again"].waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(
      app.staticTexts["Can't reach \(server.origin)."].exists, "The screen names the server")
    return (app, server)
  }

  @MainActor
  func testTryAgainLoadsAPushedPageOnceTheServerAnswers() throws {
    let (app, server) = try showScreen(following: "Second page", to: "/page")

    server.droppedPath = nil
    app.buttons["error-try-again"].tap()

    XCTAssertTrue(app.navigationBars["Second page"].waitForExistence(timeout: pageTimeout))
    XCTAssertFalse(app.buttons["error-try-again"].exists)
  }

  @MainActor
  func testTryAgainLoadsASheetOnceTheServerAnswers() throws {
    let (app, server) = try showScreen(following: "New game", to: "/games/new")

    server.droppedPath = nil
    app.buttons["error-try-again"].tap()

    XCTAssertTrue(app.navigationBars["New game"].waitForExistence(timeout: pageTimeout))
    XCTAssertFalse(app.buttons["error-try-again"].exists)
  }

  /// Going to another page and back makes the app show the failed page again, and the server
  /// answers this time, so the page loads without anyone tapping "Try again".
  @MainActor
  func testAPageThatLoadsBehindTheScreenRemovesIt() throws {
    let (app, server) = try showScreen(following: "Second page", to: "/page")

    server.droppedPath = nil
    app.buttons["account-button"].tap()
    let account = app.navigationBars["Account"]
    XCTAssertTrue(account.waitForExistence(timeout: pageTimeout))
    account.buttons["BackButton"].tap()

    XCTAssertTrue(app.navigationBars["Second page"].waitForExistence(timeout: pageTimeout))
    XCTAssertFalse(app.buttons["error-try-again"].exists)
  }
}
