// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The shell against the fixture server: the start page, a pushed page, a sheet and the Account
/// button.
final class ShellNavigationUITests: XCTestCase {
  /// Starts a fixture server for this test, launches the app pointed at it, and waits for the
  /// start page. With `signedOut`, the server sends `/account` to `/sign-in`, as the web app
  /// does for a visitor who has not signed in.
  @MainActor
  private func launchAgainstFixture(signedOut: Bool = false) throws -> (
    app: XCUIApplication, server: FixtureServer
  ) {
    continueAfterFailure = false
    let server = try FixtureServer()
    server.signedOut = signedOut
    addTeardownBlock { server.stop() }

    let app = XCUIApplication()
    app.launchArguments = ["-ServerOrigin", server.origin]
    app.launch()
    waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)
    return (app, server)
  }

  /// Waits until the server has logged `count` requests for `path`, so a test that follows a
  /// redirect or a replace does not tap before the page has been fetched.
  @MainActor
  private func waitForRequests(
    to path: String, count: Int, server: FixtureServer,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let deadline = Date().addingTimeInterval(15)
    func seen() -> Int { server.log.filter { $0.contains("GET \(path) HTTP/1.1") }.count }
    while seen() < count && Date() < deadline {
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    XCTAssertGreaterThanOrEqual(
      seen(), count, "the server never logged \(count) requests for \(path): \(server.log)",
      file: file, line: line)
  }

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
    let app = try launchAgainstFixture().app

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

  @MainActor
  func testStartPageCarriesTheAccountAndServerButtons() throws {
    let app = try launchAgainstFixture().app

    let start = app.navigationBars["Fixture start"]
    let account = start.buttons["account-button"]
    let server = start.buttons["server-button"]
    XCTAssertTrue(account.exists)
    XCTAssertEqual(account.label, "Account")
    XCTAssertTrue(server.exists)
    // Server leads and Account trails.
    XCTAssertGreaterThan(account.frame.midX, server.frame.midX)
  }

  @MainActor
  func testAccountButtonOpensAccountAndBackReturns() throws {
    let (app, server) = try launchAgainstFixture()

    app.navigationBars["Fixture start"].buttons["account-button"].tap()

    waitForRequests(to: "/account", count: 1, server: server)
    let account = app.navigationBars["Account"]
    XCTAssertTrue(account.waitForExistence(timeout: 15))
    account.buttons["BackButton"].tap()

    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["server-button"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testAccountButtonOnAPushedPage() throws {
    let (app, server) = try launchAgainstFixture()

    app.links["Second page"].tap()

    let second = app.navigationBars["Second page"]
    XCTAssertTrue(second.waitForExistence(timeout: 15))
    XCTAssertTrue(second.buttons["account-button"].exists)

    second.buttons["account-button"].tap()

    waitForRequests(to: "/account", count: 1, server: server)
    let account = app.navigationBars["Account"]
    XCTAssertTrue(account.waitForExistence(timeout: 15))
    account.buttons["BackButton"].tap()

    XCTAssertTrue(app.navigationBars["Second page"].waitForExistence(timeout: 15))
  }

  @MainActor
  func testTappingAccountOnAccountStaysOnOnePage() throws {
    let (app, server) = try launchAgainstFixture()

    app.navigationBars["Fixture start"].buttons["account-button"].tap()
    waitForRequests(to: "/account", count: 1, server: server)
    let account = app.navigationBars["Account"]
    XCTAssertTrue(account.waitForExistence(timeout: 15))

    account.buttons["account-button"].tap()

    waitForRequests(to: "/account", count: 2, server: server)
    XCTAssertTrue(account.waitForExistence(timeout: 15))
    account.buttons["BackButton"].tap()

    // One Back from Account reaches the start page, so no second Account page was stacked.
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
  }

  @MainActor
  func testSignedOutAccountRedirectReplacesInsteadOfPushing() throws {
    let (app, server) = try launchAgainstFixture(signedOut: true)

    app.navigationBars["Fixture start"].buttons["account-button"].tap()

    waitForRequests(to: "/sign-in", count: 1, server: server)
    let signIn = app.navigationBars["Sign in"]
    XCTAssertTrue(signIn.waitForExistence(timeout: 15))
    signIn.buttons["BackButton"].tap()

    // The redirect replaced the Account visit, so Back skips it and lands on the start page.
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }

  @MainActor
  func testTappingAccountOnSignInStaysOnOnePage() throws {
    let (app, server) = try launchAgainstFixture(signedOut: true)

    app.navigationBars["Fixture start"].buttons["account-button"].tap()
    waitForRequests(to: "/sign-in", count: 1, server: server)
    let signIn = app.navigationBars["Sign in"]
    XCTAssertTrue(signIn.waitForExistence(timeout: 15))

    signIn.buttons["account-button"].tap()

    // The second /sign-in request shows the redirect was followed.
    waitForRequests(to: "/sign-in", count: 2, server: server)
    XCTAssertTrue(signIn.waitForExistence(timeout: 15))
    signIn.buttons["BackButton"].tap()

    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
  }

  /// A guard, not a driver of the button: it passes before the button exists and must keep
  /// passing, because a sheet gets no Account button (it would open Account inside the sheet).
  /// It covers a sheet's first load; a later load is walked by hand (README, manual check).
  @MainActor
  func testASheetHasNoAccountButton() throws {
    let app = try launchAgainstFixture().app

    app.links["New game"].tap()

    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))
    // The start bar beneath the sheet keeps its button, so the check is on the sheet's own bar.
    XCTAssertFalse(sheet.buttons["account-button"].exists)
  }

  /// Every page of a sheet carries the Close control, the first one and a step the sheet pushes
  /// inside itself. A step also has the sheet's Back, on the leading side. The control is found
  /// by identifier, never by the system's word for it.
  @MainActor
  func testEverySheetShowsACloseControl() throws {
    let app = try launchAgainstFixture().app

    app.links["New game"].tap()

    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))
    XCTAssertTrue(sheet.buttons["sheet-close-button"].exists)
    XCTAssertFalse(sheet.buttons["BackButton"].exists)

    app.links["Next step"].tap()

    // The step keeps the title of the page, so the bar is found again by the same name once the
    // push has settled, and its Back button shows.
    XCTAssertTrue(sheet.buttons["BackButton"].waitForExistence(timeout: 15))
    XCTAssertTrue(sheet.buttons["sheet-close-button"].exists)
  }
}
