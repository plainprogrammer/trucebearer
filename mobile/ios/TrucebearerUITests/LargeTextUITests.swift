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
  /// CI runner configured that way, shows none. The first keyboard on a fresh simulator is slow
  /// to appear, so it waits long enough for that; a missing one costs the wait once.
  @MainActor
  private func requireKeyboard(
    _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    let started = Date()
    if app.keyboards.firstMatch.waitForExistence(timeout: 30) {
      print("KEYBOARD after \(String(format: "%.1f", Date().timeIntervalSince(started))) s")
      return
    }
    print("NO KEYBOARD after 30 s. The app's element tree:\n\(app.debugDescription)")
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

  /// Whether the element lies inside the window, inside the scroll view when one is given, and
  /// clear of the keyboard when one is up. The caller reads `window` once, because it does not
  /// change between drags and each read of a frame is a round trip to the app.
  @MainActor
  private func isInView(
    _ element: XCUIElement, in app: XCUIApplication, window: CGRect,
    within scroll: XCUIElement? = nil
  ) -> Bool {
    guard element.exists else { return false }
    let frame = element.frame
    guard window.contains(frame) else { return false }
    if let scroll, !scroll.frame.contains(frame) { return false }
    let keyboard = app.keyboards.firstMatch
    return !(keyboard.exists && frame.intersects(keyboard.frame))
  }

  /// Drags the content up (to scroll down) or down. The drag starts in the left margin, where
  /// no control sits (at most 10 points in: in landscape on a small phone the controls begin at
  /// 20, and a drag that starts on a field or a button does not scroll). It stays inside the
  /// scroll area, above the keyboard when one is up, because a drag that ends over the keyboard
  /// dismisses it. It is slow with a hold at the end, so there is no momentum and frames are
  /// stable when read. `start` and `end` are fractions of that area's height.
  @MainActor
  private func drag(
    _ scroll: XCUIElement, in app: XCUIApplication, from start: CGFloat, to end: CGFloat
  ) {
    let frame = scroll.frame
    var bottom = frame.maxY
    let keyboard = app.keyboards.firstMatch
    if keyboard.exists { bottom = min(bottom, keyboard.frame.minY) }
    let x = frame.minX + min(frame.width * 0.03, 10)
    let origin = app.coordinate(withNormalizedOffset: .zero)
    func point(_ fraction: CGFloat) -> XCUICoordinate {
      origin.withOffset(CGVector(dx: x, dy: frame.minY + (bottom - frame.minY) * fraction))
    }
    point(start).press(
      forDuration: 0.1, thenDragTo: point(end), withVelocity: .slow, thenHoldForDuration: 0.3)
  }

  @MainActor
  private func dragUp(_ scroll: XCUIElement, in app: XCUIApplication) {
    drag(scroll, in: app, from: 0.8, to: 0.2)
  }

  /// Scrolls to the top. With no `restingOffset`, drags down until the anchor stops moving; the
  /// anchor is then the first text in the scroll view. A screen shown as a sheet is dismissed by
  /// a drag down that starts at, or runs past, the top of its content, so it gives the distance
  /// from the top of the scroll view to the anchor when the content is at the top: each drag
  /// then covers no more than the distance scrolled so far, and none is made once the anchor is
  /// back at that distance.
  @MainActor
  private func scrollToTop(
    _ scroll: XCUIElement, in app: XCUIApplication, anchor: XCUIElement? = nil,
    restingOffset: CGFloat? = nil
  ) {
    let first = anchor ?? scroll.staticTexts.firstMatch
    let area = scroll.frame
    var current = first.frame
    guard let restingOffset else {
      for _ in 0..<8 {
        drag(scroll, in: app, from: 0.2, to: 0.8)
        let after = first.frame
        if after == current { return }
        current = after
      }
      return
    }
    for _ in 0..<12 {
      let scrolled = restingOffset - (current.minY - area.minY)
      if scrolled <= 4 { return }
      drag(scroll, in: app, from: 0.2, to: 0.2 + min(scrolled, area.height * 0.5) / area.height)
      let after = first.frame
      if after == current { return }
      current = after
    }
  }

  /// Brings the element into view, and tappable unless `hittable` is false. An element that is
  /// not yet there is looked for from the top, so one above the viewport after a rotation is
  /// found as well as one below it; `fromTop: false` drags further down from where the content
  /// is, for the next control below one that was just reached.
  @MainActor
  private func scrollIntoView(
    _ element: XCUIElement, in scroll: XCUIElement, of app: XCUIApplication,
    anchor: XCUIElement? = nil, restingOffset: CGFloat? = nil, hittable: Bool = true,
    fromTop: Bool = true, file: StaticString = #filePath, line: UInt = #line
  ) {
    let window = app.windows.firstMatch.frame
    func arrived() -> Bool {
      guard isInView(element, in: app, window: window, within: scroll) else { return false }
      return !hittable || element.isHittable
    }
    if !arrived() {
      if fromTop { scrollToTop(scroll, in: app, anchor: anchor, restingOffset: restingOffset) }
      // Stops once a drag moves nothing, so no drag is made at the end of the content, where a
      // sheet would take it as a pull to dismiss.
      let probe = anchor ?? scroll.staticTexts.firstMatch
      func position() -> [CGRect] { [probe.frame, element.exists ? element.frame : .zero] }
      var last = position()
      for _ in 0..<8 where !arrived() {
        dragUp(scroll, in: app)
        let now = position()
        if now == last { break }
        last = now
      }
    }
    let keyboard = app.keyboards.firstMatch
    XCTAssertTrue(
      arrived(),
      """
      \(element) cannot be scrolled into view: element \(element.exists ? "\(element.frame)" : "missing"), \
      hittable \(element.exists && element.isHittable), scroll \(scroll.frame), \
      keyboard \(keyboard.exists ? "\(keyboard.frame)" : "none"), window \(window)
      """,
      file: file, line: line)
  }

  /// Both buttons of the "Can't reach" screen can be scrolled into view.
  @MainActor
  private func checkTheButtons(in app: XCUIApplication) {
    let scroll = app.scrollViews["error-screen-scroll"]
    XCTAssertTrue(scroll.waitForExistence(timeout: controlTimeout))
    scrollIntoView(app.buttons["error-try-again"], in: scroll, of: app)
    scrollIntoView(app.buttons["error-change-server"], in: scroll, of: app)
  }

  /// The message lies inside the window and below the navigation bar, at rest and once the screen
  /// is scrolled to the top, and both buttons can be scrolled into view. Attaches a screenshot so that the
  /// result shows what was checked.
  @MainActor
  private func checkTheCantReachScreen(
    in app: XCUIApplication, origin: String, named name: String
  ) {
    let scroll = app.scrollViews["error-screen-scroll"]
    XCTAssertTrue(scroll.waitForExistence(timeout: controlTimeout))

    let message = app.staticTexts["Can't reach \(origin)."]
    let window = app.windows.firstMatch.frame
    let bar = app.navigationBars.firstMatch
    func checkTheMessageIsClear(_ when: String) {
      let barBottom = bar.exists ? bar.frame.maxY : 0
      XCTAssertTrue(
        window.contains(message.frame),
        "The message \(message.frame) is not inside the window \(window) \(when) in \(name).")
      XCTAssertGreaterThanOrEqual(
        message.frame.minY, barBottom,
        "The message is under the navigation bar \(when) in \(name).")
    }

    // At rest, as the person first sees it, and then once scrolled to the top.
    checkTheMessageIsClear("at rest")
    scrollToTop(scroll, in: app)
    checkTheMessageIsClear("after scrolling to the top")

    checkTheButtons(in: app)

    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "Can't reach, \(name)"
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  /// Portrait, landscape and back: the message is clear of the bar and the buttons can be reached
  /// in each, and after the return the buttons still can.
  @MainActor
  func testTheCantReachScreenIsUsableAtTheLargestTextSize() throws {
    let origin = try unreachableOrigin()
    let app = launchLargeText(origin: origin)
    waitForFirstScreen(app.staticTexts["Can't reach \(origin)."], in: app, server: nil)

    checkTheCantReachScreen(in: app, origin: origin, named: "portrait")

    rotate(to: .landscapeLeft, in: app)
    checkTheCantReachScreen(in: app, origin: origin, named: "landscape")

    rotate(to: .portrait, in: app)
    checkTheButtons(in: app)
  }

  /// Opens the Server screen the way the shared helper does, and checks the keyboard is up.
  @MainActor
  private func openServerScreenWithKeyboard(
    _ app: XCUIApplication, from server: FixtureServer
  ) -> XCUIElement {
    let field = openServerScreen(app, from: server)
    requireKeyboard(app)
    return field
  }

  /// How far the field sits below the top of the Server screen's scroll view while the content
  /// is at the top, measured before anything has scrolled it. It is the resting position the
  /// scrolling helpers return to, so they never drag down at the top of the sheet.
  @MainActor
  private func restingOffset(of field: XCUIElement, in scroll: XCUIElement) -> CGFloat {
    field.frame.minY - scroll.frame.minY
  }

  @MainActor
  private func attachScreenshot(of app: XCUIApplication, named name: String) {
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = name
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  /// The field, "Use the default" and Save are each scrolled into view in turn, the next one by
  /// dragging further down rather than returning to the top, and the keyboard is still up after
  /// each. Then the way back up to the field is scrolled once.
  @MainActor
  private func checkTheServerControls(
    in app: XCUIApplication, scroll: XCUIElement, field: XCUIElement, offset: CGFloat,
    named name: String
  ) {
    scrollToTop(scroll, in: app, anchor: field, restingOffset: offset)
    let keyboard = app.keyboards.firstMatch
    let controls = [field, app.buttons["server-use-default"], app.buttons["server-save"]]
    for control in controls {
      scrollIntoView(
        control, in: scroll, of: app, anchor: field, restingOffset: offset, fromTop: false)
      XCTAssertTrue(
        keyboard.exists, "The keyboard went away while scrolling to \(control) in \(name).")
    }
    attachScreenshot(of: app, named: "Server, \(name), keyboard up, Save in view")
    // Back from the bottom: the way up has to work as well as the way down.
    scrollIntoView(field, in: scroll, of: app, anchor: field, restingOffset: offset)
  }

  /// Saves an address with a path, which the screen turns away, and returns the message that
  /// says so. Saving disables the field, which puts the keyboard away.
  @MainActor
  private func saveAnAddressWithAPath(
    in app: XCUIApplication, scroll: XCUIElement, field: XCUIElement, offset: CGFloat
  ) -> XCUIElement {
    replaceText(in: field, with: "play.example.org/games")
    requireKeyboard(app)
    let save = app.buttons["server-save"]
    scrollIntoView(
      save, in: scroll, of: app, anchor: field, restingOffset: offset, fromTop: false)
    save.tap()

    let message = app.staticTexts["server-message"]
    XCTAssertTrue(message.waitForExistence(timeout: 10))
    XCTAssertEqual(message.label, "Enter only the host name, with nothing after it.")
    _ = app.keyboards.firstMatch.waitForNonExistence(timeout: controlTimeout)
    return message
  }

  /// One launch and one Server screen: the controls can be reached with the keyboard up in
  /// portrait and in landscape, and the message of a refused address can be reached in landscape
  /// and, still shown, back in portrait.
  @MainActor
  func testTheServerScreenIsUsableAtTheLargestTextSize() throws {
    let server = try startServer()
    let app = launchLargeText(origin: server.origin)
    let field = openServerScreenWithKeyboard(app, from: server)
    let scroll = app.scrollViews["server-scroll"]
    XCTAssertTrue(scroll.waitForExistence(timeout: controlTimeout))
    let offset = restingOffset(of: field, in: scroll)

    checkTheServerControls(in: app, scroll: scroll, field: field, offset: offset, named: "portrait")

    rotate(to: .landscapeLeft, in: app)
    requireKeyboard(app)
    checkTheServerControls(
      in: app, scroll: scroll, field: field, offset: offset, named: "landscape")

    let message = saveAnAddressWithAPath(in: app, scroll: scroll, field: field, offset: offset)
    scrollIntoView(
      message, in: scroll, of: app, anchor: field, restingOffset: offset, hittable: false)
    attachScreenshot(of: app, named: "Server, landscape, message")

    rotate(to: .portrait, in: app)
    scrollIntoView(
      message, in: scroll, of: app, anchor: field, restingOffset: offset, hittable: false)
    attachScreenshot(of: app, named: "Server, portrait, message")
  }
}
