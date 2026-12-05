// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  private var coordinator: ShellCoordinator?

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }

    let window = UIWindow(windowScene: windowScene)
    let rules = NavigationRules(
      bundled: Bundle.main.url(forResource: "path-configuration", withExtension: "json")!,
      fetcher: ServedRulesFetcher())
    let coordinator = ShellCoordinator(
      window: window, store: ServerStore(), checker: ServerChecker(), rules: rules)
    self.window = window
    self.coordinator = coordinator

    coordinator.start()
    window.makeKeyAndVisible()
  }
}
