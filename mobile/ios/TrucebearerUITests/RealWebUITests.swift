// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest
import os

/// A few walks through the real web app's screens, which the fixture suites cannot make: what the
/// real pages are called, what they hold, and what the rules the web app serves do with them. They
/// run only against a web app that is already running, at the origin in `TRUCEBEARER_WEB_ORIGIN`:
/// `bin/ci real-web` runs them, and a scheduled workflow runs that (mobile/README.md, "Checking").
/// Without the variable the suite skips itself, so a plain `bin/ci` and Xcode need no Rails server.
///
/// The walks go through the screens a signed-out visitor sees on an empty database. They never
/// sign in, create a game or join one, and every test is a launch of its own.
final class RealWebUITests: XCTestCase {
  private var origin = ""

  /// The server did not answer the test runner's own `GET /up`, so no test body runs and the
  /// failure names the server instead of a screen that never showed.
  private struct ServerDown: Error, CustomStringConvertible {
    let description: String
  }

  override func setUpWithError() throws {
    continueAfterFailure = false
    let configured = ProcessInfo.processInfo.environment["TRUCEBEARER_WEB_ORIGIN"] ?? ""
    try XCTSkipUnless(
      !configured.isEmpty, "TRUCEBEARER_WEB_ORIGIN is not set: bin/ci real-web sets it.")
    origin = configured
    let answer = healthAnswer(of: origin)
    guard answer == "answered 200" else {
      throw ServerDown(description: "No web app answers at \(origin)/up: \(answer)")
    }
  }

  /// Asks the server for `/up` from the test runner's own process, with the shape of the check
  /// the shell makes: fresh and bare, so a server that has gone away is not taken for one that
  /// answers.
  private func healthAnswer(of origin: String) -> String {
    guard let url = URL(string: origin + "/up") else { return "not a URL" }
    let outcome = OSAllocatedUnfairLock(initialState: "no response")
    let done = DispatchSemaphore(value: 0)
    var request = URLRequest(url: url)
    request.timeoutInterval = 5
    URLSession(configuration: .ephemeral).dataTask(with: request) { _, response, error in
      if let status = (response as? HTTPURLResponse)?.statusCode {
        outcome.withLock { $0 = "answered \(status)" }
      } else {
        outcome.withLock { $0 = "failed: \(error.map { "\($0)" } ?? "no response")" }
      }
      done.signal()
    }.resume()
    return done.wait(timeout: .now() + 6) == .success
      ? outcome.withLock { $0 } : "no reply within 6 s"
  }

  /// Launches the app on the real web app and waits for the start page's bar, which the page's
  /// title ("Trucebearer") sets.
  @MainActor
  private func launchOnTheStartPage() -> XCUIApplication {
    let app = launch(on: origin)
    waitForFirstScreen(app.navigationBars["Trucebearer"], in: app, server: nil)
    return app
  }

  /// The bar of the sheet on top, found by its Close control and never by its title.
  @MainActor
  private func sheetBar(_ app: XCUIApplication) -> XCUIElement {
    app.navigationBars.containing(.button, identifier: "sheet-close-button").firstMatch
  }

  @MainActor
  func testTheStartPageHasNoHeaderOfItsOwn() throws {
    let app = launchOnTheStartPage()
    let bar = app.navigationBars["Trucebearer"]
    XCTAssertTrue(bar.buttons["server-button"].exists, "The start page's bar has no Server button.")
    XCTAssertTrue(
      bar.buttons["account-button"].exists, "The start page's bar has no Account button.")

    let join = app.webViews.links["Join a game"]
    let host = app.webViews.links["Sign in to host a game"]
    XCTAssertTrue(join.waitForExistence(timeout: pageTimeout), "No \"Join a game\" link.")
    XCTAssertTrue(
      host.waitForExistence(timeout: pageTimeout), "No \"Sign in to host a game\" link.")
    // The web app draws its own header, with these two links, on a page a browser loads. A shell
    // gets none, because the native bar stands in for it. Asserted only after the page's own
    // links have shown, so a page that has not loaded does not pass for one without a header.
    XCTAssertFalse(
      app.webViews.links["Trucebearer"].exists, "The web app drew its header in the shell.")
    XCTAssertFalse(
      app.webViews.links["Sign in"].exists, "The web app drew its header's Sign in link.")
  }

  @MainActor
  func testJoinAGamePushesAndBackReturns() throws {
    let app = launchOnTheStartPage()

    let link = app.webViews.links["Join a game"]
    XCTAssertTrue(link.waitForExistence(timeout: pageTimeout), "No \"Join a game\" link.")
    link.tap()

    let join = app.navigationBars["Join a game"]
    XCTAssertTrue(join.waitForExistence(timeout: pageTimeout), "\"Join a game\" never showed.")
    XCTAssertTrue(
      join.buttons["BackButton"].waitForExistence(timeout: pageTimeout),
      "\"Join a game\" did not push: it has no Back button.")
    join.buttons["BackButton"].tap()
    XCTAssertTrue(
      app.buttons["server-button"].waitForExistence(timeout: pageTimeout),
      "Back did not return to the start page.")
  }

  /// The first sheet of a fresh launch: the web app redirects a signed-out visitor from Create a
  /// game to Sign in, and the sheet shows that page, with Close and no Back. A later tap would
  /// push Sign in instead (mobile/docs/navigation.md, "Sheets"). The page's content is checked,
  /// not the sheet's bar title.
  @MainActor
  func testTheFirstSheetShowsSignInWithClose() throws {
    let app = launchOnTheStartPage()

    let link = app.webViews.links["Sign in to host a game"]
    XCTAssertTrue(
      link.waitForExistence(timeout: pageTimeout), "No \"Sign in to host a game\" link.")
    link.tap()

    XCTAssertTrue(
      app.buttons["sheet-close-button"].waitForExistence(timeout: pageTimeout),
      "No sheet opened: its Close control never showed.")
    XCTAssertTrue(
      app.webViews.buttons["Email me a link"].waitForExistence(timeout: pageTimeout),
      "The sheet does not show the Sign in page.")
    XCTAssertFalse(
      app.buttons["BackButton"].exists, "Sign in is pushed, not shown in a sheet: it has a Back.")

    dismissSheet(sheetBar(app), in: app)
    XCTAssertTrue(
      app.buttons["server-button"].waitForExistence(timeout: pageTimeout),
      "Close did not show the start page.")
  }

  @MainActor
  func testSignInReachesCheckYourEmail() throws {
    let app = launchOnTheStartPage()

    app.navigationBars["Trucebearer"].buttons["account-button"].tap()
    let signIn = app.navigationBars["Sign in"]
    XCTAssertTrue(
      signIn.buttons["BackButton"].waitForExistence(timeout: pageTimeout),
      "The Account button did not push Sign in.")

    // An address made for this run, so a rerun against a server that is still up never meets the
    // web app's limit of five emails per address in fifteen minutes.
    let email = "real-web-\(UUID().uuidString.lowercased())@example.com"
    let field = app.webViews.textFields["Email address"]
    XCTAssertTrue(field.waitForExistence(timeout: pageTimeout), "No email field on Sign in.")
    field.tap()
    // The first software keyboard on a loaded runner is slow, and text typed before it is up can
    // lose characters. Where the Mac's hardware keyboard is connected none shows, so this wait
    // only ends the sooner on a runner, and the value is checked either way.
    _ = app.keyboards.firstMatch.waitForExistence(timeout: controlTimeout)
    field.typeText(email)
    XCTAssertEqual(
      field.value as? String, email, "The email field did not take the address as typed.")
    // The software keyboard is up here, and the button under the field is still tapped: the
    // runner scrolls the page until the button can be hit.
    let send = app.webViews.buttons["Email me a link"]
    XCTAssertTrue(send.waitForExistence(timeout: pageTimeout), "No \"Email me a link\" button.")
    send.tap()

    let check = app.navigationBars["Check your email"]
    XCTAssertTrue(
      check.waitForExistence(timeout: pageTimeout), "\"Check your email\" never showed.")
    XCTAssertTrue(
      app.webViews.textFields["Code from the email"].waitForExistence(timeout: pageTimeout),
      "\"Check your email\" has no field for the code.")

    check.buttons["BackButton"].tap()
    XCTAssertTrue(
      signIn.waitForExistence(timeout: pageTimeout), "Back did not return to Sign in.")
    signIn.buttons["BackButton"].tap()
    XCTAssertTrue(
      app.buttons["server-button"].waitForExistence(timeout: pageTimeout),
      "Back did not return to the start page.")
  }
}
