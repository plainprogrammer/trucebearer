// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The navigation rules the server serves: they apply to that server only, and a fetch that
/// fails leaves the bundled rules (mobile/docs/navigation.md, "The rules file"). The bundled
/// rules push "Second page" and open "New game" as a sheet. `servedSheetsSecondPage` does the
/// opposite for both.
final class ServedRulesUITests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  @MainActor
  func testAServedDocumentChangesAPagesPresentation() throws {
    let server = try startServer()
    server.rules = .document(servedSheetsSecondPage)
    let app = launch(on: server.origin)
    let start = app.navigationBars["Fixture start"]

    waitForFirstScreen(start, in: app, server: server)
    waitForRulesRequest(number: 1, on: server)
    waitForSecondPageToBeASheet(in: app, server: server)
    XCTAssertTrue(start.exists)
    // A sheet a served rule opens has the Close control too.
    XCTAssertTrue(app.navigationBars["Second page"].buttons["sheet-close-button"].exists)
    dismissSheet(app.navigationBars["Second page"], in: app)

    app.links["New game"].tap()
    XCTAssertEqual(
      settledPresentation(of: app.navigationBars["New game"], over: start), .pushed)
  }

  @MainActor
  func testASheetFromAServingServerIsAPushOnAServerThatAnswers404() throws {
    let first = try startServer()
    first.rules = .document(servedSheetsSecondPage)
    let second = try startServer(startTitle: "Other start")
    let app = launch(on: first.origin)

    waitForSecondPageToBeASheet(in: app, server: first)
    dismissSheet(app.navigationBars["Second page"], in: app)

    let field = openServerScreen(app, from: first)
    replaceText(in: field, with: second.origin)
    app.buttons["server-save"].tap()
    let other = app.navigationBars["Other start"]
    waitForFirstScreen(other, in: app, server: second)
    waitForRulesRequest(number: 1, on: second)

    assertBundledPresentations(in: app, start: other)
  }

  @MainActor
  func testA404EndsOnTheBundledRulesAlsoOnRelaunch() throws {
    try assertBundledRulesOnRelaunch(after: .notFound)
  }

  @MainActor
  func testANonJSONBodyEndsOnTheBundledRulesAlsoOnRelaunch() throws {
    try assertBundledRulesOnRelaunch(after: .body("<html>nope</html>"))
  }

  @MainActor
  func testAStalledFetchEndsOnTheBundledRulesAlsoOnRelaunch() throws {
    try assertBundledRulesOnRelaunch(after: .stall)
  }

  /// Launches on a server that serves the document, proves the shell used it, quits, and
  /// launches again on the same server, which now fails the rules request. A copy kept from
  /// the first launch would be in force from the first moment of the second.
  @MainActor
  private func assertBundledRulesOnRelaunch(after failure: RulesAnswer) throws {
    let server = try startServer()
    server.rules = .document(servedSheetsSecondPage)
    let firstLaunch = launch(on: server.origin)
    waitForSecondPageToBeASheet(in: firstLaunch, server: server)
    firstLaunch.terminate()
    // Only a request the second launch makes counts, not one the first launch made.
    let before = rulesRequests(in: server)

    server.rules = failure
    let app = launch(on: server.origin)
    let start = app.navigationBars["Fixture start"]
    waitForFirstScreen(start, in: app, server: server)
    waitForRulesRequest(number: before + 1, on: server)

    assertBundledPresentations(in: app, start: start)

    // A stalled request stays out until the fixture stops, so the app ends first.
    app.terminate()
  }

  /// Under the bundled rules "Second page" is pushed and "New game" is a sheet. Starts and
  /// ends on the start page, which `start` is the bar of.
  @MainActor
  private func assertBundledPresentations(in app: XCUIApplication, start: XCUIElement) {
    app.links["Second page"].tap()
    let secondPage = app.navigationBars["Second page"]
    XCTAssertEqual(settledPresentation(of: secondPage, over: start), .pushed)
    secondPage.buttons["BackButton"].tap()
    XCTAssertTrue(start.waitForExistence(timeout: firstScreenTimeout))

    app.links["New game"].tap()
    XCTAssertEqual(settledPresentation(of: app.navigationBars["New game"], over: start), .sheet)
  }
}
