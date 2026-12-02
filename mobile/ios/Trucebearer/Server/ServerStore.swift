// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Remembers which server the app talks to.
///
/// The store reads defaults once, at init, and keeps `current` in memory. A launch argument
/// (`-ServerOrigin <origin>`) sits in the argument domain and shadows the key for the whole
/// launch, so a value saved later could never be read back through defaults in that launch.
final class ServerStore {
  static let key = "ServerOrigin"

  private let defaults: UserDefaults
  private(set) var current: ServerAddress

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    current = defaults.string(forKey: Self.key).flatMap { ServerAddress(stored: $0) } ?? .default
  }

  func save(_ address: ServerAddress) {
    current = address
    defaults.set(address.origin, forKey: Self.key)
  }
}
