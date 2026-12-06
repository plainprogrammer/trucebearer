// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The shell against the fixture server: the start page, a pushed page, a sheet and the Account
/// button.
final class ShellNavigationUITests: XCTestCase {
  /// Starts a fixture server for this test, launches the app pointed at it, and waits for the
  /// start page. With `signedOut`, the server sends `/account` and `/games/new` to `/sign-in`, as
  /// the web app does for a visitor who has not signed in.
  @MainActor
  private func launchAgainstFixture(signedOut: Bool = false, arguments: [String] = []) throws -> (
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

  /// How many times the server has been asked for the start page. The arrow is the answer's
  /// mark in the log, so the line that says an answer failed to send is not counted.
  private func startPageLoads(_ server: FixtureServer) -> Int {
    server.log.filter { $0.contains("GET / HTTP/1.1 -> ") }.count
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

  /// How a warm-up sheet is closed.
  private enum Close { case control, swipe }

  /// Opens "New game" and closes it again, so the sheet's web view has loaded a page and the next
  /// sheet loads through Turbo instead of a cold boot. The "New game" bar is waited for because
  /// the title is set when the cold boot finishes; the "Create" button alone is in the HTML
  /// before that.
  @MainActor
  private func warmTheSheet(_ app: XCUIApplication, closing close: Close) {
    app.links["New game"].tap()
    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["Create"].waitForExistence(timeout: 15))
    switch close {
    case .control: dismissSheet(sheet, in: app)
    case .swipe: swipeSheetDown(sheet, in: app)
    }
  }

  /// The "Sign in" bar, once it has a Back button. A Sign in bar with Close and no Back is the
  /// sheet that is still sliding away, so tests wait for Back, never for a request count.
  @MainActor
  private func waitForPushedSignIn(_ app: XCUIApplication) -> XCUIElement {
    let signIn = app.navigationBars["Sign in"]
    XCTAssertTrue(
      signIn.buttons["BackButton"].waitForExistence(timeout: 15),
      "Sign in has no Back button: the start page beneath was replaced, or Sign in is in a sheet")
    return signIn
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
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))

    swipeSheetDown(sheet, in: app)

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

  /// A sheet whose web view has loaded a page follows a redirect through Turbo, and the library
  /// would replace the page beneath. The shell pushes Sign in instead, so Back returns to it.
  @MainActor
  func testAWarmSheetThatRedirectsToSignInPushesIt() throws {
    let (app, server) = try launchAgainstFixture()
    warmTheSheet(app, closing: .control)
    server.signedOut = true

    app.links["New game"].tap()

    let signIn = waitForPushedSignIn(app)
    XCTAssertTrue(signIn.buttons["account-button"].exists)
    XCTAssertFalse(signIn.buttons["sheet-close-button"].exists)
    XCTAssertEqual(startPageLoads(server), 1)
    signIn.buttons["BackButton"].tap()

    // The start page was flagged when the sheet opened, so Back loads it fresh.
    XCTAssertTrue(app.staticTexts["Start loads: 2"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.navigationBars["Fixture start"].buttons["server-button"].isHittable)
    XCTAssertEqual(startPageLoads(server), 2, "the log: \(server.log)")
  }

  /// On the pushed Sign in, the Account button's redirect matches the page it is on, so the
  /// library pops back to that one page.
  @MainActor
  func testAccountOnAPushedSignInLeavesOneSignInPage() throws {
    let (app, server) = try launchAgainstFixture()
    warmTheSheet(app, closing: .control)
    server.signedOut = true
    app.links["New game"].tap()
    let signIn = waitForPushedSignIn(app)

    signIn.buttons["account-button"].tap()

    // The sheet's fetch, the push's fetch and the Account redirect make three requests.
    waitForRequests(to: "/sign-in", count: 3, server: server)
    XCTAssertTrue(signIn.buttons["BackButton"].waitForExistence(timeout: 15))
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
  }

  /// The first sheet loads cold: the web view follows the redirect inside the sheet. Once closed,
  /// the next tap is warm and pushes (README, manual check, step 7).
  @MainActor
  func testTheFirstSheetShowsSignInInsideItAndASecondTapPushesIt() throws {
    let (app, _) = try launchAgainstFixture(signedOut: true)

    app.links["New game"].tap()

    let signInSheet = app.navigationBars["Sign in"]
    XCTAssertTrue(signInSheet.waitForExistence(timeout: 15))
    XCTAssertTrue(signInSheet.buttons["sheet-close-button"].waitForExistence(timeout: 15))
    XCTAssertFalse(signInSheet.buttons["BackButton"].exists)
    XCTAssertFalse(signInSheet.buttons["account-button"].exists)
    dismissSheet(signInSheet, in: app)

    app.links["New game"].tap()

    let signIn = waitForPushedSignIn(app)
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }

  /// A sheet closed by hand leaves the shell's record of it set until the next proposal. The
  /// Account button's own redirect is preceded by its proposal, so it still replaces: one Sign in
  /// page, one Back to the start page.
  @MainActor
  func testASignedOutAccountTapAfterAClosedSheetStillReplaces() throws {
    let (app, server) = try launchAgainstFixture()
    warmTheSheet(app, closing: .control)
    server.signedOut = true

    app.navigationBars["Fixture start"].buttons["account-button"].tap()

    let signIn = waitForPushedSignIn(app)
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }

  /// The same, with the sheet swiped away, which no code in the shell sees.
  @MainActor
  func testASignedOutAccountTapAfterASwipedSheetStillReplaces() throws {
    let (app, server) = try launchAgainstFixture()
    warmTheSheet(app, closing: .swipe)
    server.signedOut = true

    app.navigationBars["Fixture start"].buttons["account-button"].tap()

    let signIn = waitForPushedSignIn(app)
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }

  /// The page a warm sheet redirects away from need not be the start page: Back returns to
  /// whichever page the sheet opened over.
  @MainActor
  func testAWarmSheetOverAPushedPageReturnsToThatPage() throws {
    let (app, server) = try launchAgainstFixture()
    warmTheSheet(app, closing: .control)
    app.links["Second page"].tap()
    let second = app.navigationBars["Second page"]
    XCTAssertTrue(second.waitForExistence(timeout: 15))
    server.signedOut = true

    app.links["New game"].tap()

    let signIn = waitForPushedSignIn(app)
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(second.waitForExistence(timeout: 15))
    XCTAssertTrue(second.buttons["BackButton"].exists)
  }

  /// A guard, not a driver of the button: it passes before the button exists and must keep
  /// passing, because a sheet gets no Account button (it would open Account inside the sheet).
  /// It covers a sheet's first load; a later load that redirects to Sign in pushes it instead
  /// (`testAWarmSheetThatRedirectsToSignInPushesIt`).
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

  /// From a later step the control closes the whole sheet, not one step.
  @MainActor
  func testTheCloseControlClosesTheWholeSheetFromALaterStep() throws {
    let app = try launchAgainstFixture().app

    app.links["New game"].tap()
    let sheet = app.navigationBars["New game"]
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))
    app.links["Next step"].tap()
    XCTAssertTrue(sheet.buttons["BackButton"].waitForExistence(timeout: 15))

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
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))
    dismissSheet(sheet, in: app)
    // The start page's button exists beneath the sheet all along, so existence settles nothing:
    // wait until the sheet's bar is gone and the button can be tapped, then give a late refetch
    // time to show in the log before counting.
    let settled = NSPredicate { _, _ in !sheet.exists && app.buttons["server-button"].isHittable }
    let deadline = Date().addingTimeInterval(5)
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
    XCTAssertTrue(app.staticTexts["Start loads: 1"].waitForExistence(timeout: 15))

    app.links["New game"].tap()
    XCTAssertTrue(app.navigationBars["New game"].waitForExistence(timeout: 15))
    let create = app.buttons["Create"]
    XCTAssertTrue(create.waitForExistence(timeout: 15))
    create.tap()

    let host = app.navigationBars["Host page"]
    XCTAssertTrue(host.waitForExistence(timeout: 15), "the log: \(server.log)")
    XCTAssertTrue(host.buttons["BackButton"].waitForExistence(timeout: 15))
    host.buttons["BackButton"].tap()

    XCTAssertTrue(
      app.staticTexts["Start loads: 2"].waitForExistence(timeout: 15),
      "Back showed the stale start page. The log: \(server.log)")
    XCTAssertEqual(startPageLoads(server), 2, "the log: \(server.log)")

    // A push and Back with no sheet opened between asks for nothing.
    app.links["Second page"].tap()
    let second = app.navigationBars["Second page"]
    XCTAssertTrue(second.waitForExistence(timeout: 15))
    second.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.buttons["server-button"].waitForExistence(timeout: 5))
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
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))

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
    XCTAssertTrue(sheet.waitForExistence(timeout: 15))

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
    XCTAssertTrue(close.waitForExistence(timeout: 5), file: file, line: line)
    XCTAssertTrue(close.isHittable, file: file, line: line)
    let window = app.windows.firstMatch.frame
    XCTAssertTrue(
      window.contains(close.frame),
      "The control's frame \(close.frame) is not inside the window \(window).",
      file: file, line: line)
  }
}
