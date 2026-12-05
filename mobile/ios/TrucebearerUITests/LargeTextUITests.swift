// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The native screens at large text sizes.
final class LargeTextUITests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  /// Fails, with the fix, when the Server screen shows no software keyboard. The large-text
  /// tests on that screen need it, and a Simulator with a hardware keyboard connected, or a
  /// CI runner configured that way, shows none.
  @MainActor
  private func requireKeyboard(_ app: XCUIApplication) {
    if app.keyboards.firstMatch.waitForExistence(timeout: 5) { return }
    XCTFail(
      "No software keyboard. In the Simulator, turn off I/O > Keyboard > Connect Hardware Keyboard."
    )
  }

  @MainActor
  func testTheServerScreenShowsTheSoftwareKeyboard() throws {
    let server = try FixtureServer()
    addTeardownBlock { server.stop() }
    let app = XCUIApplication()
    app.launchArguments = ["-ServerOrigin", server.origin]
    app.launch()

    waitForFirstScreen(app.navigationBars["Fixture start"], in: app, server: server)
    app.buttons["server-button"].tap()

    requireKeyboard(app)
  }
}
