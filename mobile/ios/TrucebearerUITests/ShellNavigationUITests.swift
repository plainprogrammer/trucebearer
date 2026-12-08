// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The shell against the fixture server: the start page, a pushed page and a sheet.
final class ShellNavigationUITests: XCTestCase {
  @MainActor
  func testLaunchShowsTheStartPage() throws {
    let app = try launchAgainstFixture().app

    let start = app.navigationBars["Fixture start"]
    XCTAssertTrue(start.buttons["server-button"].exists)
    XCTAssertEqual(start.buttons["server-button"].label, "Server")
  }

  @MainActor
  func testALinkPushesAndBackReturns() throws {
    let app = try launchAgainstFixture().app

    app.links["Second page"].tap()

    let second = app.navigationBars["Second page"]
    XCTAssertTrue(second.waitForExistence(timeout: pageTimeout))
    let back = second.buttons["BackButton"]
    XCTAssertTrue(back.exists)
    XCTAssertFalse(app.buttons["server-button"].exists)

    back.tap()

    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(app.buttons["server-button"].waitForExistence(timeout: controlTimeout))
  }

  @MainActor
  func testAFormOpensAsASheet() throws {
    let app = try launchAgainstFixture().app

    app.links["New game"].tap()

    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))
    // A pushed page would carry a Back button; a sheet starts a navigation stack of its own,
    // and the start page stays underneath it.
    XCTAssertFalse(sheet.buttons["BackButton"].exists)
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)

    dismissSheet(sheet, in: app)
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }

  /// One of the two tests that dismiss a sheet by swiping it down, so the gesture stays covered;
  /// the other is `testASignedOutAccountTapAfterASwipedSheetStillReplaces`.
  @MainActor
  func testASheetCanBeSwipedDown() throws {
    let app = try launchAgainstFixture().app

    app.links["New game"].tap()

    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))

    swipeSheetDown(sheet, in: app)

    XCTAssertTrue(app.navigationBars["Fixture start"].exists)
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }

  /// Every page of a sheet carries the Close control, the first one and a step the sheet pushes
  /// inside itself. A step also has the sheet's Back, on the leading side. The control is found
  /// by identifier, never by the system's word for it.
  @MainActor
  func testEverySheetShowsACloseControl() throws {
    let app = try launchAgainstFixture().app

    app.links["New game"].tap()

    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(sheet.buttons["sheet-close-button"].exists)
    XCTAssertFalse(sheet.buttons["BackButton"].exists)

    app.links["Next step"].tap()

    // The step keeps the title of the page, so the bar is found again by the same name once the
    // push has settled, and its Back button shows.
    XCTAssertTrue(sheet.buttons["BackButton"].waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(sheet.buttons["sheet-close-button"].exists)
  }

  /// From a later step the control closes the whole sheet, not one step.
  @MainActor
  func testTheCloseControlClosesTheWholeSheetFromALaterStep() throws {
    let app = try launchAgainstFixture().app

    app.links["New game"].tap()
    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))
    app.links["Next step"].tap()
    XCTAssertTrue(sheet.buttons["BackButton"].waitForExistence(timeout: pageTimeout))

    dismissSheet(sheet, in: app)

    XCTAssertFalse(sheet.exists)
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }

  /// The page beneath a sheet stays on screen while the sheet closes, so closing asks the
  /// server for nothing.
  @MainActor
  func testClosingASheetMakesNoRequestForTheStartPage() throws {
    let (app, server) = try launchAgainstFixture()
    XCTAssertEqual(startPageLoads(server), 1)

    app.links["New game"].tap()
    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))
    dismissSheet(sheet, in: app)
    // The start page's button exists beneath the sheet all along, so existence settles nothing:
    // wait until the sheet's bar is gone and the button can be tapped, then give a late refetch
    // time to show in the log before counting.
    let settled = NSPredicate { _, _ in !sheet.exists && app.buttons["server-button"].isHittable }
    let deadline = Date().addingTimeInterval(controlTimeout)
    while !settled.evaluate(with: nil) && Date() < deadline {
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    XCTAssertTrue(settled.evaluate(with: nil))
    RunLoop.current.run(until: Date().addingTimeInterval(1))

    XCTAssertEqual(startPageLoads(server), 1, "the log: \(server.log)")
  }

  /// A form in a sheet that ends on another page closes the sheet and pushes that page over the
  /// page the sheet opened from. Back then shows that page as the server serves it now, once,
  /// not the copy Turbo stored when the sheet's form sent the person on.
  @MainActor
  func testBackAfterASheetFinishedElsewhereShowsTheCurrentStartPage() throws {
    let (app, server) = try launchAgainstFixture()
    XCTAssertTrue(app.staticTexts["Start loads: 1"].waitForExistence(timeout: pageTimeout))

    app.links["New game"].tap()
    XCTAssertTrue(app.navigationBars["New game"].waitForExistence(timeout: pageTimeout))
    let create = app.buttons["Create"]
    XCTAssertTrue(create.waitForExistence(timeout: pageTimeout))
    create.tap()

    let host = app.navigationBars["Host page"]
    XCTAssertTrue(host.waitForExistence(timeout: pageTimeout), "the log: \(server.log)")
    XCTAssertTrue(host.buttons["BackButton"].waitForExistence(timeout: pageTimeout))
    host.buttons["BackButton"].tap()

    XCTAssertTrue(
      app.staticTexts["Start loads: 2"].waitForExistence(timeout: pageTimeout),
      "Back showed the stale start page. The log: \(server.log)")
    XCTAssertEqual(startPageLoads(server), 2, "the log: \(server.log)")

    // A push and Back with no sheet opened between asks for nothing.
    app.links["Second page"].tap()
    let second = app.navigationBars["Second page"]
    XCTAssertTrue(second.waitForExistence(timeout: pageTimeout))
    second.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(app.buttons["server-button"].waitForExistence(timeout: controlTimeout))
    RunLoop.current.run(until: Date().addingTimeInterval(1))

    XCTAssertTrue(app.staticTexts["Start loads: 2"].exists)
    XCTAssertEqual(startPageLoads(server), 2, "the log: \(server.log)")
  }

  /// On an iPhone in landscape the system presents a sheet full screen, where no swipe down
  /// dismisses it, so the control is the only way out.
  @MainActor
  func testTheCloseControlIsReachableInLandscape() throws {
    addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
    let app = try launchAgainstFixture().app
    XCUIDevice.shared.orientation = .landscapeLeft

    app.links["New game"].tap()
    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))

    assertCloseControlIsReachable(in: sheet, of: app)
    dismissSheet(sheet, in: app)
  }

  @MainActor
  func testTheCloseControlIsReachableAtTheLargestTextSize() throws {
    let app = try launchAgainstFixture(
      arguments: [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
      ]
    ).app

    app.links["New game"].tap()
    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))

    assertCloseControlIsReachable(in: sheet, of: app)
    dismissSheet(sheet, in: app)
  }

  /// The control exists, can be tapped and lies inside the window, so nothing pushes it out of
  /// reach.
  @MainActor
  private func assertCloseControlIsReachable(
    in sheet: XCUIElement, of app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let close = sheet.buttons["sheet-close-button"]
    XCTAssertTrue(close.waitForExistence(timeout: controlTimeout), file: file, line: line)
    XCTAssertTrue(close.isHittable, file: file, line: line)
    let window = app.windows.firstMatch.frame
    XCTAssertTrue(
      window.contains(close.frame),
      "The control's frame \(close.frame) is not inside the window \(window).",
      file: file, line: line)
  }
}
