// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The shell against the fixture server: the start page, a pushed page and a sheet.
final class ShellNavigationUITests: XCTestCase {
  /// Starts a fixture server for this test and launches the app pointed at it.
  @MainActor
  private func launchAgainstFixture() throws -> XCUIApplication {
    continueAfterFailure = false
    let server = try FixtureServer()
    addTeardownBlock { server.stop() }

    let app = XCUIApplication()
    app.launchArguments = ["-ServerOrigin", server.origin]
    app.launch()
    return app
  }

  @MainActor
  func testLaunchShowsTheStartPage() throws {
    let app = try launchAgainstFixture()

    let start = app.navigationBars["Fixture start"]
    XCTAssertTrue(start.waitForExistence(timeout: 15))
    XCTAssertTrue(start.buttons["server-button"].exists)
    XCTAssertEqual(start.buttons["server-button"].label, "Server")
  }

  @MainActor
  func testALinkPushesAndBackReturns() throws {
    let app = try launchAgainstFixture()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))

    app.links["Second page"].tap()

    let second = app.navigationBars["Second page"]
    XCTAssertTrue(second.waitForExistence(timeout: 15))
    let back = second.buttons["BackButton"]
    XCTAssertTrue(back.exists)
    XCTAssertFalse(app.buttons["server-button"].exists)

    back.tap()

    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["server-button"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testAFormOpensAsASheet() throws {
    let app = try launchAgainstFixture()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))

    app.links["New game"].tap()

    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))
    // A pushed page would carry a Back button; a sheet starts a navigation stack of its own,
    // and the start page stays underneath it.
    XCTAssertFalse(sheet.buttons["BackButton"].exists)
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)

    // Drag the sheet by its bar to the bottom of the screen, the way a person dismisses it.
    let grip = sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
    grip.press(forDuration: 0.1, thenDragTo: bottom)

    XCTAssertTrue(sheet.waitForNonExistence(timeout: 15))
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }
}
