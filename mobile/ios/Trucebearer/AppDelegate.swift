// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // A navigator takes the path configuration when it is built, so the rules must be loaded
    // before any scene connects. The bundled file is the only source.
    if let rules = Bundle.main.url(forResource: "path-configuration", withExtension: "json") {
      Hotwire.loadPathConfiguration(from: [.file(rules)])
    }
    return true
  }
}
