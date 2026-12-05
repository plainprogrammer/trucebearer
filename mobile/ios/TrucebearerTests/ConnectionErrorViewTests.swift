// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import UIKit

@testable import Trucebearer

/// Pins the layout of the screen shown when the server cannot be reached (mobile/docs/server.md,
/// "Large text and screen readers").
@MainActor
struct ConnectionErrorViewTests {
  private let longAddress = "http://[2001:db8:85a3::8a2e:370:7334]:3000"

  /// Shows the screen over a page in a window on the app's scene, at the given text size. The
  /// hosting view controller's safe-area insets are asymmetric, so a layout that centers on the
  /// frame instead of the safe area fails.
  private func host(
    size: CGSize, safeArea: UIEdgeInsets, category: UIContentSizeCategory, displayText: String
  ) throws -> (UIWindow, UIViewController, ConnectionErrorView) {
    let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(frame: CGRect(origin: .zero, size: size))
    window.windowScene = scene
    window.traitOverrides.preferredContentSizeCategory = category
    let page = UIViewController()
    page.additionalSafeAreaInsets = safeArea
    window.rootViewController = page
    window.isHidden = false
    let screen = ConnectionErrorView(
      displayText: displayText, onTryAgain: {}, onChangeServer: {})
    screen.cover(page.view)
    window.layoutIfNeeded()
    return (window, page, screen)
  }

  @Test func aStackThatFitsIsCenteredInTheSafeArea() throws {
    let (window, _, screen) = try host(
      size: CGSize(width: 375, height: 667),
      safeArea: UIEdgeInsets(top: 100, left: 30, bottom: 20, right: 10),
      category: .large, displayText: "play.example.org")
    defer { window.isHidden = true }

    let stack = screen.convert(screen.stack.frame, from: screen.stack.superview)
    let safe = screen.safeAreaLayoutGuide.layoutFrame
    #expect(abs(stack.midY - safe.midY) < 0.5)
    #expect(stack.minX >= safe.minX)
    #expect(stack.maxX <= safe.maxX)
    #expect(screen.scrollView.contentSize.height <= screen.scrollView.bounds.height)
  }

  @Test func aTallStackStartsAtTheTop() throws {
    let (window, _, screen) = try host(
      size: CGSize(width: 667, height: 375), safeArea: .zero,
      category: .accessibilityExtraExtraExtraLarge, displayText: longAddress)
    defer { window.isHidden = true }

    // A window on the app's scene adds the device's own insets, so the height to compare with is
    // the scroll view's, not the window's.
    let scroll = screen.scrollView
    #expect(scroll.contentSize.height > scroll.bounds.height)
    let stack = scroll.convert(screen.stack.frame, from: screen.stack.superview)
    #expect(abs(stack.minY - 24) < 0.5)
  }

  @Test func aLongAddressWrapsInsideTheMargins() throws {
    let (window, _, screen) = try host(
      size: CGSize(width: 375, height: 667), safeArea: .zero,
      category: .accessibilityExtraExtraExtraLarge, displayText: longAddress)
    defer { window.isHidden = true }

    let message = screen.convert(screen.message.frame, from: screen.message.superview)
    let safe = screen.safeAreaLayoutGuide.layoutFrame
    #expect(message.minX >= safe.minX)
    #expect(message.maxX <= safe.maxX)
    #expect(screen.scrollView.contentSize.width == screen.scrollView.bounds.width)
  }
}
