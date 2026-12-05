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

    waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)
    waitForRulesRequest(number: 1, on: server)
    waitForSecondPageToBeASheet(in: app, server: server)
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)
    dismissSheet(app.navigationBars["Second page"], in: app)

    app.links["New game"].tap()
    let newGame = app.navigationBars["New game"]
    XCTAssertTrue(newGame.waitForExistence(timeout: 15))
    XCTAssertTrue(newGame.buttons["BackButton"].exists)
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
    waitForFirstScreen(app.navigationBars["Other start"], in: app, server: second)
    waitForRulesRequest(number: 1, on: second)

    app.links["Second page"].tap()
    let secondPage = app.navigationBars["Second page"]
    XCTAssertTrue(secondPage.waitForExistence(timeout: 15))
    XCTAssertTrue(secondPage.buttons["BackButton"].exists)
    secondPage.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Other start"].waitForExistence(timeout: 15))

    app.links["New game"].tap()
    let newGame = app.navigationBars["New game"]
    XCTAssertTrue(newGame.waitForExistence(timeout: 15))
    XCTAssertFalse(newGame.buttons["BackButton"].exists)
    XCTAssertTrue(app.navigationBars["Other start"].exists)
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

    server.rules = failure
    let app = launch(on: server.origin)
    waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)
    waitForRulesRequest(number: 2, on: server)

    app.links["Second page"].tap()
    let secondPage = app.navigationBars["Second page"]
    XCTAssertTrue(secondPage.waitForExistence(timeout: 15))
    XCTAssertTrue(secondPage.buttons["BackButton"].exists)
    secondPage.buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["Fixture start"].waitForExistence(timeout: 15))

    app.links["New game"].tap()
    let newGame = app.navigationBars["New game"]
    XCTAssertTrue(newGame.waitForExistence(timeout: 15))
    XCTAssertFalse(newGame.buttons["BackButton"].exists)
    XCTAssertTrue(app.navigationBars["Fixture start"].exists)

    // A stalled request stays out until the fixture stops, so the app ends first.
    app.terminate()
  }
}
