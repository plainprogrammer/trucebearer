// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

final class LaunchUITests: XCTestCase {
  @MainActor
  func testTheAppLaunches() {
    let app = XCUIApplication()
    app.launchArguments = ["-ServerOrigin", "http://127.0.0.1:59999"]
    app.launch()

    XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
  }
}
