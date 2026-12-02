// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// Owns the window's navigator: builds one for the current server, and a fresh one whenever
/// the server changes, so no page or history from one server survives into another.
@MainActor
final class ShellCoordinator: @preconcurrency NavigatorDelegate {
  private let window: UIWindow
  private let store: ServerStore
  private let checker: ServerChecking
  private var navigator: Navigator?

  init(window: UIWindow, store: ServerStore, checker: ServerChecking) {
    self.window = window
    self.store = store
    self.checker = checker
  }

  /// Builds a navigator for the current server and shows it.
  func start() {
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

  func showServerScreen() {}

  func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
    guard proposal.url == store.current.startURL else { return .accept }
    return .acceptCustom(
      StartPageViewController(url: proposal.url) { [weak self] in self?.showServerScreen() })
  }
}
