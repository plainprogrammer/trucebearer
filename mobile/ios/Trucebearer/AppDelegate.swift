// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    styleNavigationBars()
    return true
  }

  /// Gives every navigation bar the web app's brand colors, so the bar and the web app's pages
  /// read as one surface (mobile/README.md, "Icon and colors").
  private func styleNavigationBars() {
    let text = UIColor(named: "BarText")!
    let appearance = UINavigationBarAppearance()
    appearance.configureWithOpaqueBackground()
    appearance.backgroundColor = UIColor(named: "BarBackground")
    appearance.shadowColor = nil
    appearance.titleTextAttributes = [.foregroundColor: text]
    appearance.largeTitleTextAttributes = [.foregroundColor: text]

    let bar = UINavigationBar.appearance()
    bar.standardAppearance = appearance
    bar.scrollEdgeAppearance = appearance
    bar.compactAppearance = appearance
    bar.compactScrollEdgeAppearance = appearance
    bar.tintColor = text
  }
}
