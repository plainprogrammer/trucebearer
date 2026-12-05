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
  private func requireKeyboard(
    _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    if app.keyboards.firstMatch.waitForExistence(timeout: 5) { return }
    XCTFail(
      "No software keyboard. In the Simulator, turn off I/O > Keyboard > Connect Hardware Keyboard.",
      file: file, line: line)
  }

  /// Starts a fixture server and stops it at once, so that nothing answers at the origin it
  /// returns and a page loaded from there fails with "Can't reach".
  private func unreachableOrigin() throws -> String {
    let server = try FixtureServer()
    let origin = server.origin
    server.stop()
    return origin
  }

  /// Launches in portrait at the largest accessibility text size. Each test that turns the device
  /// registers the reset first, so that no orientation leaks into the next test.
  @MainActor
  private func launchLargeText(origin: String) -> XCUIApplication {
    addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-ServerOrigin", origin,
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ]
    app.launch()
    return app
  }

  /// Turns the device and waits until the window has the new shape, so that no frame is read
  /// from the old layout.
  @MainActor
  private func rotate(
    to orientation: UIDeviceOrientation, in app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    XCUIDevice.shared.orientation = orientation
    let window = app.windows.firstMatch
    let deadline = Date().addingTimeInterval(10)
    while Date() < deadline {
      let frame = window.frame
      if (frame.width > frame.height) == orientation.isLandscape { return }
      Thread.sleep(forTimeInterval: 0.2)
    }
    XCTFail(
      "The window never turned to \(orientation.isLandscape ? "landscape" : "portrait").",
      file: file, line: line)
  }

  /// Whether a tap on the element would land on it: it is hittable, lies inside the window, and
  /// is not under the keyboard when one is up.
  @MainActor
  private func isTappable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    guard element.exists, element.isHittable,
      app.windows.firstMatch.frame.contains(element.frame)
    else { return false }
    let keyboard = app.keyboards.firstMatch
    if keyboard.exists && element.frame.intersects(keyboard.frame) { return false }
    return true
  }

  /// Drags the content up (to scroll down) or down. The drag starts in the left margin, where
  /// no control sits, stays inside the scroll area so it never starts on the keyboard, and is slow
  /// with a hold at the end, so there is no momentum and frames are stable when read.
  @MainActor
  private func drag(_ scroll: XCUIElement, from start: CGFloat, to end: CGFloat) {
    scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: start))
      .press(
        forDuration: 0.1,
        thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: end)),
        withVelocity: .slow, thenHoldForDuration: 0.3)
  }

  @MainActor
  private func dragUp(_ scroll: XCUIElement) { drag(scroll, from: 0.8, to: 0.2) }

  @MainActor
  private func dragDown(_ scroll: XCUIElement) { drag(scroll, from: 0.2, to: 0.8) }

  /// Scrolls to the top: drags down until the first text in the scroll view stops moving.
  @MainActor
  private func scrollToTop(_ scroll: XCUIElement) {
    let first = scroll.staticTexts.firstMatch
    for _ in 0..<8 {
      let before = first.frame
      dragDown(scroll)
      if first.frame == before { return }
    }
  }

  /// Scrolls from the top until the element is tappable, so an element above the viewport after a
  /// rotation is found as well as one below it.
  @MainActor
  private func scrollIntoView(
    _ element: XCUIElement, in scroll: XCUIElement, of app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    scrollToTop(scroll)
    for _ in 0..<8 where !isTappable(element, in: app) { dragUp(scroll) }
    XCTAssertTrue(
      isTappable(element, in: app), "\(element) cannot be scrolled into view", file: file,
      line: line)
  }

  /// Both buttons of the "Can't reach" screen can be scrolled into view.
  @MainActor
  private func checkTheButtons(in app: XCUIApplication) {
    let scroll = app.scrollViews["error-screen-scroll"]
    XCTAssertTrue(scroll.waitForExistence(timeout: 5))
    scrollIntoView(app.buttons["error-try-again"], in: scroll, of: app)
    scrollIntoView(app.buttons["error-change-server"], in: scroll, of: app)
  }

  /// The message lies inside the window and below the navigation bar once the screen is scrolled
  /// to the top, and both buttons can be scrolled into view. Attaches a screenshot so that the
  /// result shows what was checked.
  @MainActor
  private func checkTheCantReachScreen(
    in app: XCUIApplication, origin: String, named name: String
  ) {
    let scroll = app.scrollViews["error-screen-scroll"]
    XCTAssertTrue(scroll.waitForExistence(timeout: 5))
    scrollToTop(scroll)

    let message = app.staticTexts["Can't reach \(origin)."]
    let window = app.windows.firstMatch.frame
    let bar = app.navigationBars.firstMatch
    let barBottom = bar.exists ? bar.frame.maxY : 0
    XCTAssertTrue(
      window.contains(message.frame),
      "The message \(message.frame) is not inside the window \(window) in \(name).")
    XCTAssertGreaterThanOrEqual(
      message.frame.minY, barBottom, "The message is under the navigation bar in \(name).")

    checkTheButtons(in: app)

    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "Can't reach, \(name)"
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  @MainActor
  func testTheCantReachScreenIsUsableAtTheLargestTextSize() throws {
    let origin = try unreachableOrigin()
    let app = launchLargeText(origin: origin)
    waitForFirstScreen(app.staticTexts["Can't reach \(origin)."], in: app, server: nil)

    checkTheCantReachScreen(in: app, origin: origin, named: "portrait")

    rotate(to: .landscapeLeft, in: app)
    checkTheCantReachScreen(in: app, origin: origin, named: "landscape")
  }

  @MainActor
  func testTheCantReachScreenStaysUsableAfterRotatingBack() throws {
    let origin = try unreachableOrigin()
    let app = launchLargeText(origin: origin)
    waitForFirstScreen(app.staticTexts["Can't reach \(origin)."], in: app, server: nil)
    checkTheButtons(in: app)

    rotate(to: .landscapeLeft, in: app)
    checkTheButtons(in: app)

    rotate(to: .portrait, in: app)
    checkTheButtons(in: app)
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
    XCTAssertTrue(app.textFields["server-field"].waitForExistence(timeout: 5))

    requireKeyboard(app)
  }
}
