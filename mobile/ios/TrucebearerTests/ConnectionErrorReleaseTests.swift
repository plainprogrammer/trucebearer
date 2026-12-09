// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import Testing
import UIKit

@testable import Trucebearer

private struct NoServedRules: ServedRulesFetching {
  func rules(for address: ServerAddress) async -> Data? { nil }
}

private struct AnyServerAnswers: ServerChecking {
  func answers(_ address: ServerAddress) async -> Bool { true }
}

/// A reference that does not keep its object alive, so a test can see when the object goes.
private final class Weak<T: AnyObject> {
  weak var value: T?
  init(_ value: T?) { self.value = value }
}

/// Counts the reloads a page asks its session for.
private final class ReloadSpy: VisitableDelegate {
  var reloads = 0
  func visitableViewWillAppear(_ visitable: Visitable) {}
  func visitableViewDidAppear(_ visitable: Visitable) {}
  func visitableViewWillDisappear(_ visitable: Visitable) {}
  func visitableViewDidDisappear(_ visitable: Visitable) {}
  func visitableDidRequestReload(_ visitable: Visitable) { reloads += 1 }
  func visitableDidRequestRefresh(_ visitable: Visitable) {}
}

/// Checks that the page behind the "Can't reach" screen is released however the person leaves
/// it, and that "Try again" still reloads (mobile/docs/server.md, "The 'Can't reach' screen").
/// Serialized, because each test builds navigation and web views on the app's scene.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(5)))
struct ConnectionErrorReleaseTests {
  private let unreachable = ServerAddress(stored: "http://127.0.0.1:59999")!
  private let other = ServerAddress(stored: "http://127.0.0.1:59998")!

  private func coordinator(in window: UIWindow) -> ShellCoordinator {
    let rules = NavigationRules(
      bundled: Bundle.main.url(forResource: "path-configuration", withExtension: "json")!,
      fetcher: NoServedRules(), setSources: { _ in })
    let store = ServerStore(
      defaults: InMemoryDefaults(values: [ServerStore.key: unreachable.origin]))
    return ShellCoordinator(
      window: window, store: store, checker: AnyServerAnswers(), rules: rules)
  }

  private func makeWindow() throws -> UIWindow {
    let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.makeKeyAndVisible()
    return window
  }

  /// Waits until `condition` holds, a run-loop turn at a time.
  private func wait(_ what: String, until condition: () -> Bool) async throws {
    // A web view booting against a refused port is slow on a cold simulator.
    let deadline = Date().addingTimeInterval(45)
    while !condition() {
      try #require(Date() < deadline, "Timed out waiting for \(what)")
      try await Task.sleep(for: .milliseconds(50))
    }
  }

  private func screen(on page: UIViewController?) -> ConnectionErrorView? {
    page?.view.subviews.compactMap { $0 as? ConnectionErrorView }.first
  }

  private func tryAgainButton(in screen: ConnectionErrorView) -> UIButton? {
    func find(in view: UIView) -> UIButton? {
      if let button = view as? UIButton, button.accessibilityIdentifier == "error-try-again" {
        return button
      }
      return view.subviews.lazy.compactMap(find).first
    }
    return find(in: screen)
  }

  private let refused = HotwireNativeError.web(
    WebError(errorCode: NSURLErrorCannotConnectToHost, message: "refused"))

  /// What the library does when a page fails: the shell gets a retry handler that holds the page.
  private func fail(_ page: ShellPageViewController, with coordinator: ShellCoordinator) {
    coordinator.visitableDidFailRequest(page, error: refused, retryHandler: { _ = page })
  }

  private func makePage() -> ShellPageViewController {
    let page = ShellPageViewController(
      url: URL(string: "http://127.0.0.1:59999/page")!, onAccount: {}, onFreshReturn: {})
    page.loadViewIfNeeded()
    return page
  }

  // MARK: The library's own pages

  @Test func changingTheServerReleasesThePageBehindTheScreen() async throws {
    let window = try makeWindow()
    defer { window.isHidden = true }
    let coordinator = coordinator(in: window)

    coordinator.start()
    let page = Weak<UIViewController>(nil)
    try await wait("the screen") {
      page.value = (window.rootViewController as? UINavigationController)?.topViewController
      return screen(on: page.value) != nil
    }
    #expect(page.value != nil)

    coordinator.switchServer(to: other)
    try await wait("the old page to be released") { page.value == nil }
  }

  /// The pages the library shows are their session's topmost visitable when "Try again" is
  /// tapped, which is what lets a page reload itself through `reloadVisitable()`.
  @Test func aFailedPageIsItsSessionsTopmostPageAndTryAgainAsksAgain() async throws {
    let window = try makeWindow()
    defer { window.isHidden = true }
    let coordinator = coordinator(in: window)
    coordinator.start()
    let root = try #require(window.rootViewController as? UINavigationController)

    var first: UIViewController?
    try await wait("the first screen") {
      first = root.topViewController
      return screen(on: first) != nil
    }
    let firstPage = try #require(first as? Visitable)
    let session = try #require(firstPage.visitableDelegate as? Session)
    #expect(session.topmostVisitable === firstPage)

    coordinator.showAccount()
    var second: UIViewController?
    try await wait("the pushed page's screen") {
      second = root.topViewController
      return second !== first && screen(on: second) != nil
    }
    let secondPage = try #require(second as? Visitable)
    let secondSession = try #require(secondPage.visitableDelegate as? Session)
    #expect(secondSession.topmostVisitable === secondPage)

    // "Try again" reloads the page, which is refused again: a new screen replaces the old one.
    let old = try #require(screen(on: second))
    try #require(tryAgainButton(in: old)).sendActions(for: .primaryActionTriggered)
    try await wait("the page to fail again") {
      guard let now = screen(on: second) else { return false }
      return now !== old
    }
  }

  // MARK: Every way out

  @Test func goingBackReleasesTheFailedPage() async throws {
    let window = try makeWindow()
    defer { window.isHidden = true }
    let coordinator = coordinator(in: window)
    let navigation = HotwireNavigationController(rootViewController: UIViewController())
    window.rootViewController = navigation

    func pushFailedPage() -> Weak<ShellPageViewController> {
      let page = makePage()
      navigation.pushViewController(page, animated: false)
      fail(page, with: coordinator)
      return Weak(page)
    }
    let page = pushFailedPage()
    #expect(screen(on: page.value) != nil)

    _ = navigation.popViewController(animated: false)
    try await wait("the popped page to be released") { page.value == nil }
  }

  @Test func closingASheetReleasesTheFailedPage() async throws {
    let window = try makeWindow()
    defer { window.isHidden = true }
    let coordinator = coordinator(in: window)
    let root = UIViewController()
    window.rootViewController = root

    func presentFailedSheet() -> Weak<ShellPageViewController> {
      let page = makePage()
      root.present(
        HotwireNavigationController(rootViewController: page), animated: false)
      fail(page, with: coordinator)
      return Weak(page)
    }
    let page = presentFailedSheet()
    #expect(screen(on: page.value) != nil)

    root.dismiss(animated: false)
    try await wait("the sheet's page to be released") { page.value == nil }
  }

  @Test func replacingTheStackReleasesAFailedPageInTheMiddleOfIt() async throws {
    let window = try makeWindow()
    defer { window.isHidden = true }
    let coordinator = coordinator(in: window)
    let bottom = UIViewController()
    let top = UIViewController()
    let navigation = HotwireNavigationController(rootViewController: bottom)
    window.rootViewController = navigation

    func pushFailedPage() -> Weak<ShellPageViewController> {
      let page = makePage()
      navigation.pushViewController(page, animated: false)
      fail(page, with: coordinator)
      return Weak(page)
    }
    let page = pushFailedPage()
    navigation.pushViewController(top, animated: false)

    navigation.setViewControllers([bottom, top], animated: false)
    try await wait("the removed page to be released") { page.value == nil }
  }

  @Test func tryingAgainAfterAPushCoveredThePageStillReloadsIt() async throws {
    let window = try makeWindow()
    defer { window.isHidden = true }
    let coordinator = coordinator(in: window)
    let navigation = HotwireNavigationController(rootViewController: UIViewController())
    window.rootViewController = navigation
    let spy = ReloadSpy()

    let page = makePage()
    page.visitableDelegate = spy
    navigation.pushViewController(page, animated: false)
    fail(page, with: coordinator)
    navigation.pushViewController(UIViewController(), animated: false)
    _ = navigation.popViewController(animated: false)

    let covering = try #require(screen(on: page))
    try #require(tryAgainButton(in: covering)).sendActions(for: .primaryActionTriggered)
    #expect(spy.reloads == 1)
  }

  @Test func theLibrarysOwnErrorViewReplacesTheScreen() throws {
    let window = try makeWindow()
    defer { window.isHidden = true }
    let coordinator = coordinator(in: window)
    let navigation = HotwireNavigationController(rootViewController: UIViewController())
    window.rootViewController = navigation
    let page = makePage()
    navigation.pushViewController(page, animated: false)
    fail(page, with: coordinator)
    #expect(screen(on: page) != nil)

    // The server answered this time, so the screen that hides the page from VoiceOver goes.
    coordinator.visitableDidFailRequest(
      page, error: .http(try #require(HTTPError(statusCode: 500))), retryHandler: nil)

    #expect(screen(on: page) == nil)
    #expect(!page.children.isEmpty, "The library's view is shown in its place")
  }
}
