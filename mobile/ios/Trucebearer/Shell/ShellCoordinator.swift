// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// Owns the window's navigator: builds one for the current server, and a fresh one whenever
/// the server changes, so no page or history from one server survives into another. A start
/// also loads the navigation rules for the server it builds the navigator for, so the rules
/// that server serves never apply to another. It also picks the controller for each page: the
/// start page, a page in a sheet (with a Close item) and a pushed page (with an Account button).
@MainActor
final class ShellCoordinator: @preconcurrency NavigatorDelegate {
  private let window: UIWindow
  private let store: ServerStore
  private let checker: ServerChecking
  private let rules: NavigationRules
  private var navigator: Navigator?
  /// Whether a sheet opened and no other proposal has been handled since. A redirect out of a
  /// sheet is the next proposal after the sheet's own, and a redirect in the main stack is always
  /// preceded by the proposal that began its visit, so the flag marks the first kind. A sheet
  /// closed by hand leaves it set until the next proposal, which clears it. Two visits that
  /// start with no proposal, a Back restore and a refresh of the page showing, can leave it set
  /// when their redirect arrives (mobile/docs/navigation.md, "Sheets").
  private var sheetOpenedSinceLastProposal = false

  init(window: UIWindow, store: ServerStore, checker: ServerChecking, rules: NavigationRules) {
    self.window = window
    self.store = store
    self.checker = checker
    self.rules = rules
  }

  /// Builds a navigator for the current server and shows it. The rules load first: the bundled
  /// ones are in force at once, and the server's follow when they arrive, without holding up
  /// the first page (mobile/docs/navigation.md, "The rules file").
  func start() {
    rules.load(for: store.current)
    sheetOpenedSinceLastProposal = false
    let navigator = Navigator(
      configuration: .init(name: "main", startLocation: store.current.startURL),
      delegate: self
    )
    self.navigator = navigator
    window.rootViewController = navigator.rootViewController
    navigator.start()
  }

  /// Saves the address, then replaces the window's root with a navigator for it.
  func switchServer(to address: ServerAddress) {
    store.save(address)
    start()
  }

  /// Presents the Server screen as a sheet over whatever is on top, the start page or the
  /// connection error screen.
  func showServerScreen() {
    guard var top = navigator?.rootViewController as UIViewController? else { return }
    while let presented = top.presentedViewController { top = presented }

    let screen = ServerViewController(form: ServerForm(store: store, checker: checker)) {
      [weak self] address in self?.serverChosen(address)
    }
    top.present(UINavigationController(rootViewController: screen), animated: true)
  }

  /// Dismisses everything the old root presents before switching, so no sheet outlives the
  /// navigator it belongs to.
  private func serverChosen(_ address: ServerAddress) {
    guard let root = navigator?.rootViewController, root.presentedViewController != nil else {
      switchServer(to: address)
      return
    }
    root.dismiss(animated: true) { [weak self] in self?.switchServer(to: address) }
  }

  /// Opens the server's account page, which the web app resolves to Account or Sign in
  /// (mobile/docs/navigation.md, "The Account button").
  func showAccount() {
    navigator?.route(store.current.accountURL)
  }

  /// Dismisses the sheet over the window, whatever step of it is showing. The navigator's root
  /// presents the sheet, so dismissing from it closes the whole sheet, the same as a swipe.
  func closeSheet() {
    navigator?.rootViewController.dismiss(animated: true)
  }

  func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
    let sheetOpened = sheetOpenedSinceLastProposal
    sheetOpenedSinceLastProposal = false
    // The library replaces the page beneath a sheet when the sheet's page redirects to Sign in,
    // which leaves Sign in with no Back. Reject that proposal and route the same page as an
    // advance, which pushes (mobile/docs/navigation.md, "Sheets"). The new proposal carries no
    // redirect response, so it passes this check unchanged.
    if SheetRedirect.pushesSignIn(
      proposal, sheetOpened: sheetOpened, signIn: store.current.signInURL)
    {
      navigator.route(proposal.url, options: VisitOptions(action: .advance))
      return .reject
    }
    // A form on a sign-in page that redirects elsewhere leaves no sign-in page on the stack
    // (mobile/docs/navigation.md, "Sheets"). What the library has done by now decides how: for a
    // sheet it has popped the form's page and revealed Sign in, so the stack is reset to the start
    // page, the one visit the library offers that ends on it; for a page that pushes it has
    // popped nothing, so the sign-in pages beneath the top are dropped (the top stays on screen,
    // so nothing is shown or restored) and the destination is routed again as a replace, which
    // the rule leaves alone because only a form's redirect, proposed with `advance`, matches it.
    let root = navigator.rootViewController
    let pages = root.viewControllers.map { controller in
      (controller as? Visitable).map {
        StackPage(initial: $0.initialVisitableURL, current: $0.currentVisitableURL)
      }
    }
    switch SheetRedirect.signInReset(
      proposal, sheetPresented: root.presentedViewController != nil, stack: pages,
      signIn: store.current.signInURL, start: store.current.startURL)
    {
    case .unchanged:
      break
    case .resetToStart:
      navigator.clearAll(animated: false)
    case .replaceTop(let keeping):
      let controllers = root.viewControllers
      root.setViewControllers(keeping.map { controllers[$0] }, animated: false)
      navigator.route(
        proposal.url, options: VisitOptions(action: .replace, response: proposal.options.response))
      return .reject
    }
    if proposal.url == store.current.startURL {
      return .acceptCustom(
        StartPageViewController(
          url: proposal.url,
          onAccount: { [weak self] in self?.showAccount() },
          onServer: { [weak self] in self?.showServerScreen() },
          onFreshReturn: { [weak self] in self?.clearSnapshotCache() }))
    }
    // A sheet gets Close instead of Account: Account would open inside the sheet and leave the
    // person in a modal flow (mobile/docs/navigation.md, "The Account button"), and a sheet
    // needs a way out that does not depend on a swipe (mobile/docs/navigation.md, "Sheets").
    if proposal.context == .modal {
      SheetBeneath.flag(
        for: proposal.context, onTopOf: navigator.rootViewController.topViewController)
      sheetOpenedSinceLastProposal = true
      return .acceptCustom(
        ShellSheetViewController(url: proposal.url) { [weak self] in self?.closeSheet() })
    }
    return .acceptCustom(
      ShellPageViewController(
        url: proposal.url, onAccount: { [weak self] in self?.showAccount() },
        onFreshReturn: { [weak self] in self?.clearSnapshotCache() }))
  }

  /// Empties the main web view's snapshot cache. The session is read when this runs, not when
  /// the page is built, because the library replaces it after a web view's process ends.
  private func clearSnapshotCache() {
    navigator?.session.clearSnapshotCache()
  }

  /// A page that failed with no usable HTTP answer gets the connection error screen, which
  /// offers another server (mobile/docs/server.md, the "Can't reach" screen). An HTTP error
  /// status, or Turbo not loading, means the server answered, so the library's own error view
  /// stays, and it replaces a screen still over the page, whose modal flag would hide it from
  /// VoiceOver.
  ///
  /// The screen does not keep the library's retry handler, which holds the page, because the
  /// screen is a subview of the page and the two would keep each other alive after the person
  /// left. "Try again" asks the page, which it holds weakly, to reload through its session.
  func visitableDidFailRequest(
    _ visitable: Visitable, error: HotwireNativeError, retryHandler: RetryBlock?
  ) {
    let page = visitable.visitableViewController
    guard case .web = error else {
      ConnectionErrorView.remove(from: page.view)
      page.presentError(error, retryHandler: retryHandler)
      return
    }
    ConnectionErrorView(
      displayText: store.current.displayText,
      onTryAgain: { [weak visitable] in visitable?.reloadVisitable() },
      onChangeServer: { [weak self] in self?.showServerScreen() }
    ).cover(page)
  }
}
