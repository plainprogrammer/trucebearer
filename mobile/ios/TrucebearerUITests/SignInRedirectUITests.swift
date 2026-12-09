// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Where the stack ends after a sign-in form's redirect: no Sign in or "Check your email" page
/// stays beneath the destination (mobile/docs/navigation.md, "Sheets"). The fixture server
/// answers the typed code with a redirect to `codeLandsOn`, as the web app lands the person on a
/// stored return path or on the offer to add a passkey.
final class SignInRedirectUITests: XCTestCase {
  /// Launches the app against a fresh fixture server and waits for the start page.
  @MainActor
  private func launchSignInFixture(signedOut: Bool = true, codeLandsOn: String? = nil) throws -> (
    app: XCUIApplication, server: FixtureServer
  ) {
    continueAfterFailure = false
    let server = try startServer()
    server.signedOut = signedOut
    if let codeLandsOn { server.codeLandsOn = codeLandsOn }
    let app = launch(on: server.origin)
    waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)
    return (app, server)
  }

  /// Submits the email form on the Sign in page and waits for "Check your email". The fields
  /// are found under the web views, so the bar's Back button, labelled "Sign in", is never
  /// matched.
  @MainActor
  private func submitEmail(_ app: XCUIApplication) {
    let button = app.webViews.buttons["Email me a link"].firstMatch
    XCTAssertTrue(
      button.waitForExistence(timeout: pageTimeout), "The Sign in form never showed.")
    button.tap()
    XCTAssertTrue(
      app.navigationBars["Check your email"].waitForExistence(timeout: pageTimeout),
      "\"Check your email\" never showed.")
  }

  /// Submits the code form on "Check your email".
  @MainActor
  private func submitCode(_ app: XCUIApplication) {
    let button = app.webViews.buttons["Check code"].firstMatch
    XCTAssertTrue(
      button.waitForExistence(timeout: pageTimeout), "The code form never showed.")
    button.tap()
  }

  @MainActor
  private func submitSignInForms(_ app: XCUIApplication) {
    submitEmail(app)
    submitCode(app)
  }

  /// Taps the start page's "Sign in" link, which pushes Sign in, and signs in by the forms.
  @MainActor
  private func signInThroughTheLink(_ app: XCUIApplication) {
    app.links["Sign in"].tap()
    submitSignInForms(app)
  }

  @MainActor
  func testSignInsOwnStepsKeepBack() throws {
    let app = try launchSignInFixture().app

    app.links["Sign in"].tap()
    submitEmail(app)

    let check = app.navigationBars["Check your email"]
    XCTAssertTrue(check.buttons["BackButton"].exists)
    check.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Sign in"].waitForExistence(timeout: pageTimeout))
  }

  // MARK: The offer to add a passkey (a sheet destination)

  /// The bar of the sheet on top, found by its Close control.
  @MainActor
  private func sheetBar(_ app: XCUIApplication) -> XCUIElement {
    app.navigationBars.containing(.button, identifier: "sheet-close-button").firstMatch
  }

  /// Signs in by the start page's link and waits for the offer sheet over the start page, with
  /// the request counts taken before the code is submitted.
  @MainActor
  private func signInToTheOffer(_ app: XCUIApplication, _ server: FixtureServer) -> (
    signIn: Int, account: Int
  ) {
    app.links["Sign in"].tap()
    submitEmail(app)
    let baseline = (
      signIn: requestCount(to: "/sign-in", in: server),
      account: requestCount(to: "/account", in: server)
    )
    submitCode(app)
    // The start page's load is the reset's: the positive signal that comes before any negative.
    waitForRequests(to: "/", count: 2, server: server)
    XCTAssertTrue(
      app.staticTexts["Add a passkey"].waitForExistence(timeout: pageTimeout),
      "The offer never showed. The log: \(server.log)")
    return baseline
  }

  @MainActor
  func testTheOfferOpensAsASheetOverTheStartPage() throws {
    let (app, server) = try launchSignInFixture()

    let baseline = signInToTheOffer(app, server)

    let sheet = sheetBar(app)
    XCTAssertTrue(sheet.exists)
    XCTAssertFalse(sheet.buttons["BackButton"].exists)
    XCTAssertFalse(sheet.buttons["account-button"].exists)
    XCTAssertEqual(requestCount(to: "/sign-in", in: server), baseline.signIn, "\(server.log)")
    XCTAssertEqual(requestCount(to: "/account", in: server), baseline.account, "\(server.log)")
  }

  @MainActor
  func testClosingTheOfferLeavesTheStartPage() throws {
    let (app, server) = try launchSignInFixture()
    _ = signInToTheOffer(app, server)

    dismissSheet(sheetBar(app), in: app)

    let start = app.navigationBars["Fixture start"]
    XCTAssertTrue(start.waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(start.buttons["server-button"].isHittable)
    XCTAssertFalse(start.buttons["BackButton"].exists)
  }

  @MainActor
  func testNotNowOnTheOfferLeavesTheStartPage() throws {
    let (app, server) = try launchSignInFixture()
    _ = signInToTheOffer(app, server)

    app.links["Not now"].tap()

    let start = app.navigationBars["Fixture start"]
    XCTAssertTrue(start.waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(sheetBar(app).waitForNonExistence(timeout: pageTimeout))
    XCTAssertTrue(start.buttons["server-button"].isHittable)
    XCTAssertFalse(start.buttons["BackButton"].exists)
  }

  @MainActor
  func testAddingAPasskeyPushesAccountOverTheStartPage() throws {
    let (app, server) = try launchSignInFixture()
    _ = signInToTheOffer(app, server)

    app.buttons["Add a passkey"].tap()

    let account = app.navigationBars["Account"]
    XCTAssertTrue(account.waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(account.buttons["BackButton"].exists)
    XCTAssertTrue(account.buttons["account-button"].exists)
    XCTAssertTrue(sheetBar(app).waitForNonExistence(timeout: pageTimeout))
    let loads = startPageLoads(server)
    account.buttons["BackButton"].tap()

    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: pageTimeout))
    waitForRequests(to: "/", count: loads + 1, server: server)
  }

  // MARK: Account (a destination that pushes)

  /// Signs in by the start page's link, with the request counts taken before the code is
  /// submitted, and returns them.
  @MainActor
  private func signInToAccount(_ app: XCUIApplication, _ server: FixtureServer) -> (
    signIn: Int, check: Int
  ) {
    app.links["Sign in"].tap()
    submitEmail(app)
    let baseline = (
      signIn: requestCount(to: "/sign-in", in: server),
      check: requestCount(to: "/sign-in/check", in: server)
    )
    submitCode(app)
    return baseline
  }

  /// Checks that Account replaced the sign-in pages and that Back shows the start page, loaded
  /// again, with no sign-in or Account page left behind.
  @MainActor
  private func assertAccountReplacedSignIn(
    _ app: XCUIApplication, _ server: FixtureServer, baseline: (signIn: Int, check: Int)
  ) {
    let account = app.navigationBars["Account"]
    XCTAssertTrue(account.waitForExistence(timeout: pageTimeout), "\(server.log)")
    XCTAssertTrue(account.buttons["account-button"].exists)
    // The Back button is named for the page beneath: the start page, not "Check your email".
    XCTAssertEqual(account.buttons["BackButton"].label, "Fixture start")
    XCTAssertFalse(app.navigationBars["Sign in"].exists)
    XCTAssertFalse(app.navigationBars["Check your email"].exists)
    XCTAssertEqual(requestCount(to: "/sign-in", in: server), baseline.signIn, "\(server.log)")
    XCTAssertEqual(
      requestCount(to: "/sign-in/check", in: server), baseline.check, "\(server.log)")
    let loads = startPageLoads(server)

    account.buttons["BackButton"].tap()

    let start = app.navigationBars["Fixture start"]
    XCTAssertTrue(start.waitForExistence(timeout: pageTimeout))
    waitForRequests(to: "/", count: loads + 1, server: server)
    XCTAssertTrue(start.buttons["server-button"].isHittable)
    XCTAssertFalse(start.buttons["BackButton"].exists)
    XCTAssertFalse(app.navigationBars["Sign in"].exists)
    XCTAssertFalse(app.navigationBars["Check your email"].exists)
    XCTAssertFalse(app.navigationBars["Account"].exists)
  }

  @MainActor
  func testAccountReplacesCheckYourEmail() throws {
    let (app, server) = try launchSignInFixture(codeLandsOn: "/account")

    let baseline = signInToAccount(app, server)

    assertAccountReplacedSignIn(app, server, baseline: baseline)
  }

  // MARK: Create a game (a destination that opens as a sheet)

  @MainActor
  func testCreateAGameOpensAsASheetOverTheStartPageWhenSignInWasPushedByAWarmSheet() throws {
    let (app, server) = try launchSignInFixture(signedOut: false, codeLandsOn: "/games/new")

    // Warm the sheet's web view, so signing in is a redirect Turbo follows.
    app.links["New game"].tap()
    XCTAssertTrue(app.navigationBars["New game"].waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(app.buttons["Create"].waitForExistence(timeout: pageTimeout))
    dismissSheet(sheetBar(app), in: app)
    server.signedOut = true

    app.links["New game"].tap()
    let signIn = app.navigationBars["Sign in"]
    XCTAssertTrue(
      signIn.buttons["BackButton"].waitForExistence(timeout: pageTimeout),
      "Sign in was not pushed. The log: \(server.log)")
    submitSignInForms(app)

    // The sheet's earlier content also had a "Create" button; the start bar and Close beneath
    // are what show this is the sheet over the start page.
    XCTAssertTrue(
      app.buttons["Create"].waitForExistence(timeout: pageTimeout),
      "The Create a game form never showed. The log: \(server.log)")
    let sheet = sheetBar(app)
    XCTAssertTrue(sheet.exists)
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)
    dismissSheet(sheet, in: app)

    let start = app.navigationBars["Fixture start"]
    XCTAssertTrue(start.buttons["server-button"].isHittable)
    XCTAssertFalse(start.buttons["BackButton"].exists)
  }

  // MARK: Sign in inside the sheet (cold)

  @MainActor
  func testAColdSheetSignInLandingOnAccountReplacesCheck() throws {
    let (app, server) = try launchSignInFixture(codeLandsOn: "/account")

    app.links["New game"].tap()
    XCTAssertTrue(sheetBar(app).waitForExistence(timeout: pageTimeout))
    submitEmail(app)
    let baseline = (
      signIn: requestCount(to: "/sign-in", in: server),
      check: requestCount(to: "/sign-in/check", in: server)
    )
    submitCode(app)

    assertAccountReplacedSignIn(app, server, baseline: baseline)
  }

  @MainActor
  func testAColdSheetSignInStillOpensTheSheetOverTheStartPage() throws {
    let (app, server) = try launchSignInFixture(codeLandsOn: "/games/new")

    app.links["New game"].tap()
    XCTAssertTrue(sheetBar(app).waitForExistence(timeout: pageTimeout))
    submitSignInForms(app)

    XCTAssertTrue(
      app.buttons["Create"].waitForExistence(timeout: pageTimeout), "The log: \(server.log)")
    let sheet = sheetBar(app)
    XCTAssertTrue(sheet.exists)
    dismissSheet(sheet, in: app)
    let start = app.navigationBars["Fixture start"]
    XCTAssertTrue(start.buttons["server-button"].isHittable)
    XCTAssertFalse(start.buttons["BackButton"].exists)
  }

  // MARK: A sheet's bar title

  /// The title the sheet on top shows in its bar.
  @MainActor
  private func sheetTitle(_ app: XCUIApplication) -> String {
    sheetBar(app).identifier
  }

  @MainActor
  func testAColdSheetsTitleFollowsTheFormAfterSigningIn() throws {
    let (app, server) = try launchSignInFixture(codeLandsOn: "/games/new")

    app.links["New game"].tap()
    // The sheet's bar exists before its page has loaded, so wait for the title.
    XCTAssertTrue(
      app.navigationBars["Sign in"].buttons["sheet-close-button"].waitForExistence(
        timeout: pageTimeout),
      "Sign in never showed inside the sheet. The log: \(server.log)")
    submitSignInForms(app)

    XCTAssertTrue(
      app.buttons["Create"].waitForExistence(timeout: pageTimeout), "The log: \(server.log)")
    XCTAssertTrue(
      app.navigationBars["New game"].waitForExistence(timeout: pageTimeout),
      "The sheet's bar reads \"\(sheetTitle(app))\". The log: \(server.log)")
    XCTAssertEqual(sheetTitle(app), "New game")
  }

  @MainActor
  func testAWarmSheetsTitleFollowsTheFormAfterSigningIn() throws {
    let (app, server) = try launchSignInFixture(signedOut: false, codeLandsOn: "/games/new")

    app.links["New game"].tap()
    XCTAssertTrue(app.navigationBars["New game"].waitForExistence(timeout: pageTimeout))
    XCTAssertTrue(app.buttons["Create"].waitForExistence(timeout: pageTimeout))
    dismissSheet(sheetBar(app), in: app)
    server.signedOut = true

    app.links["New game"].tap()
    XCTAssertTrue(
      app.navigationBars["Sign in"].buttons["BackButton"].waitForExistence(timeout: pageTimeout),
      "Sign in was not pushed. The log: \(server.log)")
    submitSignInForms(app)

    XCTAssertTrue(
      app.buttons["Create"].waitForExistence(timeout: pageTimeout), "The log: \(server.log)")
    XCTAssertTrue(
      app.navigationBars["New game"].waitForExistence(timeout: pageTimeout),
      "The sheet's bar reads \"\(sheetTitle(app))\". The log: \(server.log)")
    XCTAssertEqual(sheetTitle(app), "New game")
  }

  // MARK: The start page

  @MainActor
  func testTheStartPageAsTheLandingIsNotLoadedAgain() throws {
    let (app, server) = try launchSignInFixture(codeLandsOn: "/")

    signInThroughTheLink(app)

    let start = app.navigationBars["Fixture start"]
    XCTAssertTrue(start.waitForExistence(timeout: pageTimeout))
    XCTAssertFalse(start.buttons["BackButton"].exists)
    // The launch's load, the form's redirect and the start page's own reset: what the unchanged
    // app makes. This guards the outcome (no Back, no extra load); the unit tests pin that the
    // rule itself leaves the start page alone.
    let expected = 3
    waitForRequests(to: "/", count: expected, server: server)
    Thread.sleep(forTimeInterval: 1)
    XCTAssertEqual(startPageLoads(server), expected, "\(server.log)")
  }
}
