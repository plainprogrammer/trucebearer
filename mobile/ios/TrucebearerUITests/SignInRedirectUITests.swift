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
  private func launchAgainstFixture(signedOut: Bool = true, codeLandsOn: String? = nil) throws -> (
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
    XCTAssertTrue(button.waitForExistence(timeout: 15), "The Sign in form never showed.")
    button.tap()
    XCTAssertTrue(
      app.navigationBars["Check your email"].waitForExistence(timeout: 15),
      "\"Check your email\" never showed.")
  }

  /// Submits the code form on "Check your email".
  @MainActor
  private func submitCode(_ app: XCUIApplication) {
    let button = app.webViews.buttons["Check code"].firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: 15), "The code form never showed.")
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
    let app = try launchAgainstFixture().app

    app.links["Sign in"].tap()
    submitEmail(app)

    let check = app.navigationBars["Check your email"]
    XCTAssertTrue(check.buttons["BackButton"].exists)
    check.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Sign in"].waitForExistence(timeout: 15))
  }
}
