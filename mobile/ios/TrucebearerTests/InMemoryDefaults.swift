// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A `UserDefaults` that keeps its values in memory.
///
/// Tests that need preferences use this instead of a named suite, for two reasons. A real
/// suite writes to the simulator and is still there after the test, and every real instance
/// reads the process's argument domain, where the scheme's `-ServerOrigin` sits, so a test's
/// own values would be shadowed. This one never touches the disk, never reads the argument
/// domain, and so shares nothing with another test or suite.
///
/// It replaces the methods `ServerStore` calls: `object(forKey:)`, `string(forKey:)`,
/// `set(_:forKey:)` and `removeObject(forKey:)`. Any other method still reaches the real
/// suite, so a store that starts to use one has to override it here first.
///
/// A test that needs a value to shadow the stored one, the way a launch argument does, passes
/// `shadowing`: reads of those keys return that value whatever is saved. The real argument
/// domain is covered by the UI tests, which launch the app with `-ServerOrigin`
/// (mobile/docs/server.md, "Remembering the server").
final class InMemoryDefaults: UserDefaults, @unchecked Sendable {
  private let lock = NSLock()
  private var stored: [String: Any]
  private let shadow: [String: Any]

  init(values: [String: Any] = [:], shadowing shadow: [String: Any] = [:]) {
    stored = values
    self.shadow = shadow
    // The suite name is only a label: no read or write below reaches the real domain.
    super.init(suiteName: "InMemoryDefaults")!
  }

  override func object(forKey defaultName: String) -> Any? {
    shadow[defaultName] ?? lock.withLock { stored[defaultName] }
  }

  /// Like the real one, a stored number reads back as its text.
  override func string(forKey defaultName: String) -> String? {
    switch object(forKey: defaultName) {
    case let text as String: text
    case let number as NSNumber: number.stringValue
    default: nil
    }
  }

  override func set(_ value: Any?, forKey defaultName: String) {
    lock.withLock { stored[defaultName] = value }
  }

  override func removeObject(forKey defaultName: String) {
    lock.withLock { stored[defaultName] = nil }
  }
}
