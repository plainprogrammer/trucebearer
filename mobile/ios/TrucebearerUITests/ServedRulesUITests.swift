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

  /// The rules one server serves never follow the person to another server. "New game" is a
  /// push under the served document and a sheet under the bundled rules, and "Second page" the
  /// other way round. The first server is checked with "New game" and the second with "Second
  /// page", so both are pushes: a push reuses the web view the start page is already in, where a
  /// sheet starts a web view of its own. On CI the first sheet after a server switch took about
  /// 30 s to load, and a query made while it loaded was the one that never answered, in three of
  /// the failures this test had. A sheet's presentation under the served rules is proven by
  /// `testAServedDocumentChangesAPagesPresentation`, its reset to a push after a switch by
  /// `NavigationRulesLoadTests.aFailedFetchAfterAGoodOneEndsOnTheBundledRules`, and both pages'
  /// bundled presentations by the relaunch tests.
  @MainActor
  func testServedRulesDoNotFollowThePersonToAServerThatAnswers404() throws {
    let first = try startServer()
    first.rules = .document(servedSheetsSecondPage)
    let second = try startServer(startTitle: "Other start")
    let app = launch(on: first.origin)

    waitForNewGameToBePushed(in: app, server: first)

    let field = openServerScreen(app, from: first)
    replaceText(in: field, with: second.origin)
    app.buttons["server-save"].tap()
    let other = app.navigationBars["Other start"]
    waitForFirstScreen(other, in: app, server: second)
    waitForRulesRequest(number: 1, on: second)

    app.links["Second page"].tap()
    XCTAssertEqual(
      settledPresentation(of: app.navigationBars["Second page"], over: other), .pushed,
      "\"Second page\" is a sheet, so the first server's rules were still in force. The second"
        + " fixture server's log:\n" + second.log.map { "  \($0)" }.joined(separator: "\n"))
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

  /// Taps "New game" on the start page until it is pushed, which only happens once the served
  /// rules have been applied. Rules that land after the first tap leave it a sheet, so that
  /// sheet is dismissed and the tap is tried again until the deadline. Ends on the start page.
  @MainActor
  private func waitForNewGameToBePushed(
    in app: XCUIApplication, server: FixtureServer, deadline: TimeInterval = 20,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let start = app.navigationBars["Fixture start"]
    let newGame = app.navigationBars["New game"]
    waitForFirstScreen(start, in: app, server: server, file: file, line: line)
    waitForRulesRequest(number: 1, on: server, file: file, line: line)
    let end = Date().addingTimeInterval(deadline)

    while true {
      XCTAssertTrue(
        app.buttons["server-button"].waitForExistence(timeout: 15), file: file, line: line)
      app.links["New game"].tap()
      switch settledPresentation(of: newGame, over: start) {
      case .pushed:
        newGame.buttons["BackButton"].tap()
        XCTAssertTrue(
          start.waitForExistence(timeout: firstScreenTimeout), file: file, line: line)
        return
      case .sheet:
        if Date() >= end {
          XCTFail(
            "\"New game\" still a sheet after \(Int(deadline)) s: the served rules never applied."
              + " The fixture server's log:\n"
              + server.log.map { "  \($0)" }.joined(separator: "\n"),
            file: file, line: line)
          return
        }
        dismissSheet(newGame, in: app, file: file, line: line)
      case .neither:
        XCTFail("\"New game\" neither pushed nor opened as a sheet.", file: file, line: line)
        return
      }
    }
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
