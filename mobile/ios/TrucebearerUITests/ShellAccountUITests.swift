// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The shell against the fixture server: the Account button, and Sign in as a pushed page or a
/// sheet.
final class ShellAccountUITests: XCTestCase {
  /// Waits until the server has logged `count` requests for `path`, so a test that follows a
  /// redirect or a replace does not tap before the page has been fetched.
  @MainActor
  private func waitForRequests(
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
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(app.buttons["Create"].waitForExistence(timeout: pageTimeout))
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
      signIn.buttons["BackButton"].waitForExistence(timeout: pageTimeout),
      "Sign in has no Back button: the start page beneath was replaced, or Sign in is in a sheet")
    return signIn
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
    XCTAssertTrue(account.waitForExistence(timeout: pageTimeout))
    account.buttons["BackButton"].tap()

    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(app.buttons["server-button"].waitForExistence(timeout: controlTimeout))
  }

  @MainActor
  func testAccountButtonOnAPushedPage() throws {
    let (app, server) = try launchAgainstFixture()

    app.links["Second page"].tap()

    let second = app.navigationBars["Second page"]
    XCTAssertTrue(second.waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(second.buttons["account-button"].exists)

    second.buttons["account-button"].tap()

    waitForRequests(to: "/account", count: 1, server: server)
    let account = app.navigationBars["Account"]
    XCTAssertTrue(account.waitForExistence(timeout: pageTimeout))
    account.buttons["BackButton"].tap()

    XCTAssertTrue(app.navigationBars["Second page"].waitForExistence(timeout: pageTimeout))
  }

  @MainActor
  func testTappingAccountOnAccountStaysOnOnePage() throws {
    let (app, server) = try launchAgainstFixture()

    app.navigationBars["Fixture start"].buttons["account-button"].tap()
    waitForRequests(to: "/account", count: 1, server: server)
    let account = app.navigationBars["Account"]
    XCTAssertTrue(account.waitForExistence(timeout: pageTimeout))

    account.buttons["account-button"].tap()

    waitForRequests(to: "/account", count: 2, server: server)
    XCTAssertTrue(account.waitForExistence(timeout: pageTimeout))
    account.buttons["BackButton"].tap()

    // One Back from Account reaches the start page, so no second Account page was stacked.
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
  }

  @MainActor
  func testSignedOutAccountRedirectReplacesInsteadOfPushing() throws {
    let (app, server) = try launchAgainstFixture(signedOut: true)

    app.navigationBars["Fixture start"].buttons["account-button"].tap()

    waitForRequests(to: "/sign-in", count: 1, server: server)
    let signIn = app.navigationBars["Sign in"]
    XCTAssertTrue(signIn.waitForExistence(timeout: pageTimeout))
    signIn.buttons["BackButton"].tap()

    // The redirect replaced the Account visit, so Back skips it and lands on the start page.
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(app.buttons["server-button"].isHittable)
  }

  @MainActor
  func testTappingAccountOnSignInStaysOnOnePage() throws {
    let (app, server) = try launchAgainstFixture(signedOut: true)

    app.navigationBars["Fixture start"].buttons["account-button"].tap()
    waitForRequests(to: "/sign-in", count: 1, server: server)
    let signIn = app.navigationBars["Sign in"]
    XCTAssertTrue(signIn.waitForExistence(timeout: pageTimeout))

    signIn.buttons["account-button"].tap()

    // The second /sign-in request shows the redirect was followed.
    waitForRequests(to: "/sign-in", count: 2, server: server)
    XCTAssertTrue(signIn.waitForExistence(timeout: pageTimeout))
    signIn.buttons["BackButton"].tap()

    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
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
    XCTAssertTrue(app.staticTexts["Start loads: 2"].waitForExistence(timeout: pageTimeout))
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
    XCTAssertTrue(signIn.buttons["BackButton"].waitForExistence(timeout: pageTimeout))
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
  }

  /// The first sheet loads cold: the web view follows the redirect inside the sheet. Once closed,
  /// the next tap is warm and pushes (README, manual check, step 7).
  @MainActor
  func testTheFirstSheetShowsSignInInsideItAndASecondTapPushesIt() throws {
    let (app, _) = try launchAgainstFixture(signedOut: true)

    app.links["New game"].tap()

    let signInSheet = app.navigationBars["Sign in"]
    XCTAssertTrue(signInSheet.waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(signInSheet.buttons["sheet-close-button"].waitForExistence(timeout: pageTimeout))
    XCTAssertFalse(signInSheet.buttons["BackButton"].exists)
    XCTAssertFalse(signInSheet.buttons["account-button"].exists)
    dismissSheet(signInSheet, in: app)

    app.links["New game"].tap()

    let signIn = waitForPushedSignIn(app)
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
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
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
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
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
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
    XCTAssertTrue(second.waitForExistence(timeout: pageTimeout))
    server.signedOut = true

    app.links["New game"].tap()

    let signIn = waitForPushedSignIn(app)
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(second.waitForExistence(timeout: pageTimeout))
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
    XCTAssertTrue(sheet.waitForExistence(timeout: pageTimeout))
    // The start bar beneath the sheet keeps its button, so the check is on the sheet's own bar.
    XCTAssertFalse(sheet.buttons["account-button"].exists)
  }
}
