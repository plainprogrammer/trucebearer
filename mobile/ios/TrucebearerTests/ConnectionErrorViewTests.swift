// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import Testing
import UIKit

@testable import Trucebearer

/// Records the notifications a screen posts in place of VoiceOver's.
@MainActor
final class AnnouncementSpy {
  private(set) var calls: [(notification: UIAccessibility.Notification, argument: Any?)] = []
  /// The frame of the announced view at the moment of each post.
  private(set) var frames: [CGRect] = []
  /// What `probe` answered at the moment of each post.
  private(set) var probed: [Bool] = []
  private let probe: @MainActor () -> Bool

  init(probe: @escaping @MainActor () -> Bool = { true }) {
    self.probe = probe
  }

  func record(_ notification: UIAccessibility.Notification, _ argument: Any?) {
    calls.append((notification, argument))
    frames.append((argument as? UIView)?.frame ?? .null)
    probed.append(probe())
  }
}

/// A page that notes when UIKit has finished showing it, which is when a push from it animates.
@MainActor
final class AppearanceProbe: UIViewController {
  private(set) var hasAppeared = false

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    hasAppeared = true
  }
}

/// Pins the layout and the announcement of the screen shown when the server cannot be reached
/// (mobile/docs/server.md, "Large text and screen readers"). Serialized so that this suite's
/// tests, which wait for a transition, do not run in turn with one another on the same scene.
@MainActor
@Suite(.serialized)
struct ConnectionErrorViewTests {
  private let longAddress = "http://[2001:db8:85a3::8a2e:370:7334]:3000"

  /// Shows the screen over a page in a window on the app's scene, at the given text size. The
  /// hosting view controller's safe-area insets are asymmetric, so a layout that centers on the
  /// frame instead of the safe area fails.
  private func host(
    size: CGSize, safeArea: UIEdgeInsets, category: UIContentSizeCategory, displayText: String,
    announce: @escaping ConnectionErrorView.Announce = { _, _ in }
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
      displayText: displayText, onTryAgain: {}, onChangeServer: {}, announce: announce)
    screen.cover(page)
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

  // MARK: Announcement

  private func scene() throws -> UIWindowScene {
    try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
  }

  /// One turn of the main run loop, so UIKit can finish what it queued.
  private func turn() async {
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async { continuation.resume() }
    }
  }

  /// Waits, a turn at a time, until the condition holds or five seconds pass.
  private func wait(until condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(5)
    while !condition() && Date() < deadline {
      try? await Task.sleep(for: .milliseconds(20))
    }
  }

  private func screen(
    _ spy: AnnouncementSpy, displayText: String = "play.example.org"
  ) -> ConnectionErrorView {
    ConnectionErrorView(
      displayText: displayText, onTryAgain: {}, onChangeServer: {},
      announce: { spy.record($0, $1) })
  }

  /// A window whose root is a navigation controller showing a page, and a second page not yet
  /// pushed.
  private func navigation() async throws -> (UIWindow, UINavigationController, UIViewController) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
    window.windowScene = try scene()
    let root = AppearanceProbe()
    let navigation = UINavigationController(rootViewController: root)
    window.rootViewController = navigation
    window.isHidden = false
    // A push is animated only once the navigation controller has finished appearing.
    await wait { root.hasAppeared }
    try #require(root.hasAppeared)
    return (window, navigation, UIViewController())
  }

  @Test func aSettledPageGetsOneScreenChangedWithTheMessage() throws {
    let spy = AnnouncementSpy()
    let (window, _, screen) = try host(
      size: CGSize(width: 375, height: 667), safeArea: .zero, category: .large,
      displayText: "play.example.org", announce: { spy.record($0, $1) })
    defer { window.isHidden = true }

    #expect(screen.message.text == "Can't reach play.example.org.")
    #expect(spy.calls.count == 1)
    #expect(spy.calls.first?.notification == .screenChanged)
    #expect(spy.calls.first?.argument as AnyObject? === screen.message)
    // VoiceOver focuses the message where it is, so the screen is laid out before the post.
    #expect(spy.frames.first.map { $0.width > 0 && $0.height > 0 } == true)
  }

  @Test func aScreenReplacingAnotherAnnouncesAgain() throws {
    let spy = AnnouncementSpy()
    let (window, page, first) = try host(
      size: CGSize(width: 375, height: 667), safeArea: .zero, category: .large,
      displayText: "play.example.org", announce: { spy.record($0, $1) })
    defer { window.isHidden = true }

    let second = screen(spy)
    second.cover(page)

    #expect(spy.calls.count == 2)
    #expect(spy.calls.last?.argument as AnyObject? === second.message)
    #expect(!page.view.subviews.contains(first))
  }

  @Test func thePageContentIsHiddenFromVoiceOver() {
    // This checks the flag only. What VoiceOver does with it is a manual check.
    #expect(screen(AnnouncementSpy()).accessibilityViewIsModal)
  }

  @Test func aPageNotYetInAWindowAnnouncesWhenItGetsOne() throws {
    let spy = AnnouncementSpy()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
    window.windowScene = try scene()
    defer { window.isHidden = true }
    let page = UIViewController()
    page.loadViewIfNeeded()
    screen(spy).cover(page)
    #expect(spy.calls.isEmpty)

    window.rootViewController = page
    window.isHidden = false

    #expect(spy.calls.count == 1)
  }

  @Test func aPageMidPushAnnouncesAfterTheTransition() async throws {
    let (window, navigation, page) = try await navigation()
    defer { window.isHidden = true }
    // UIKit takes the page being left out of the window when the transition completes, before it
    // runs the completion handlers, so a post made earlier finds it still there.
    let root = try #require(navigation.viewControllers.first)
    let spy = AnnouncementSpy(probe: { root.viewIfLoaded?.window == nil })

    navigation.pushViewController(page, animated: true)
    await wait { page.view.window != nil && page.transitionCoordinator != nil }
    // The real case: the page's view is already in the window while the push still animates.
    try #require(page.view.window != nil)
    try #require(page.transitionCoordinator != nil)
    screen(spy).cover(page)
    #expect(spy.calls.isEmpty)

    await wait { !spy.calls.isEmpty }
    #expect(spy.calls.count == 1)
    #expect(spy.probed == [true], "The post was made before the transition had completed.")
  }

  @Test func aScreenRemovedBeforeItsPostIsDueAnnouncesNothing() async throws {
    let spy = AnnouncementSpy()
    let (window, navigation, page) = try await navigation()
    defer { window.isHidden = true }

    navigation.pushViewController(page, animated: true)
    await wait { page.view.window != nil && page.transitionCoordinator != nil }
    // The real case: the page's view is already in the window while the push still animates.
    try #require(page.view.window != nil)
    try #require(page.transitionCoordinator != nil)
    let covering = screen(spy)
    covering.cover(page)
    covering.removeFromSuperview()

    await wait { page.transitionCoordinator == nil }
    await turn()
    #expect(spy.calls.isEmpty)
  }

  @Test func aScreenThatLeavesAndReentersTheWindowAnnouncesOnce() throws {
    let spy = AnnouncementSpy()
    let (window, page, _) = try host(
      size: CGSize(width: 375, height: 667), safeArea: .zero, category: .large,
      displayText: "play.example.org", announce: { spy.record($0, $1) })
    defer { window.isHidden = true }
    #expect(spy.calls.count == 1)

    window.rootViewController = UIViewController()
    window.rootViewController = page

    #expect(spy.calls.count == 1)
  }

  // MARK: A reload that succeeds

  /// The three kinds of page the shell shows.
  private func pagesTheShellShows() -> [HotwireWebViewController] {
    let url = URL(string: "http://127.0.0.1:59999/page")!
    return [
      ShellPageViewController(url: url, onAccount: {}, onFreshReturn: {}),
      StartPageViewController(url: url, onAccount: {}, onServer: {}, onFreshReturn: {}),
      ShellSheetViewController(url: url, onClose: {}),
    ]
  }

  @Test func aPageThatRendersLosesItsScreenAndVoiceOverIsToldSo() throws {
    for page in pagesTheShellShows() {
      let spy = AnnouncementSpy()
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
      window.windowScene = try scene()
      defer { window.isHidden = true }
      window.rootViewController = page
      window.isHidden = false
      screen(spy).cover(page)
      #expect(spy.calls.count == 1)

      page.visitableDidRender()

      let name = "\(type(of: page))"
      #expect(!page.view.subviews.contains { $0 is ConnectionErrorView }, "\(name) kept its screen")
      #expect(
        !page.view.subviews.contains { $0.accessibilityViewIsModal }, "\(name) is still hidden")
      #expect(spy.calls.count == 2, "\(name) did not tell VoiceOver")
      #expect(spy.calls.last?.notification == .screenChanged)
      #expect(spy.calls.last.map { $0.argument == nil } == true)
    }
  }

  @Test func aPageThatRendersLeavesAnotherPagesScreenAlone() throws {
    let spy = AnnouncementSpy()
    let (window, _, other) = try host(
      size: CGSize(width: 375, height: 667), safeArea: .zero, category: .large,
      displayText: "play.example.org", announce: { spy.record($0, $1) })
    defer { window.isHidden = true }
    #expect(spy.calls.count == 1)

    for page in pagesTheShellShows() {
      page.loadViewIfNeeded()
      page.visitableDidRender()
    }

    #expect(spy.calls.count == 1)
    #expect(other.superview != nil)
  }
}
