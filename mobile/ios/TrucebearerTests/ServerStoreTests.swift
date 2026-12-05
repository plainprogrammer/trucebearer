// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import Trucebearer

/// Pins how the server is remembered (mobile/docs/server.md, "Remembering the server").
///
/// Every suite here also sees the argument domain, where the scheme's `-ServerOrigin` launch
/// argument sits. Each test therefore sets that domain itself and restores it afterwards,
/// and the suite runs serially so no test sees another's domain.
@Suite(.serialized)
struct ServerStoreTests {
  private func withArgumentDomain<T>(_ values: [String: Any] = [:], _ body: () throws -> T) rethrows
    -> T
  {
    let standard = UserDefaults.standard
    let original = standard.volatileDomain(forName: UserDefaults.argumentDomain)
    standard.setVolatileDomain(values, forName: UserDefaults.argumentDomain)
    defer { standard.setVolatileDomain(original, forName: UserDefaults.argumentDomain) }
    return try body()
  }

  private func freshDefaults() -> UserDefaults {
    let name = "ServerStoreTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }

  private let other = ServerAddress(stored: "https://play.example.org")!

  @Test func nothingStoredGivesTheDefault() {
    withArgumentDomain {
      #expect(ServerStore(defaults: freshDefaults()).current == .default)
    }
  }

  @Test func aSavedAddressIsReadByANewStoreOnTheSameSuite() {
    withArgumentDomain {
      let defaults = freshDefaults()
      ServerStore(defaults: defaults).save(other)
      #expect(ServerStore(defaults: defaults).current == other)
    }
  }

  @Test func saveUpdatesCurrentWhileTheArgumentDomainStillShadowsTheKey() {
    withArgumentDomain([ServerStore.key: "http://127.0.0.1:59999"]) {
      let store = ServerStore(defaults: freshDefaults())
      #expect(store.current.origin == "http://127.0.0.1:59999")
      store.save(other)
      #expect(store.current == other)
    }
  }

  @Test(arguments: [
    "", "garbage", "https://play.example.org/extra", "HTTPS://Play.Example.org",
  ])
  func aStoredStringThatIsNotAnOriginGivesTheDefault(_ text: String) {
    withArgumentDomain {
      let defaults = freshDefaults()
      defaults.set(text, forKey: ServerStore.key)
      #expect(ServerStore(defaults: defaults).current == .default)
    }
  }

  @Test func aStoredNumberGivesTheDefault() {
    withArgumentDomain {
      let defaults = freshDefaults()
      defaults.set(42, forKey: ServerStore.key)
      #expect(ServerStore(defaults: defaults).current == .default)
    }
  }

  @Test func aStringPutUnderTheKeyByHandIsHonored() {
    withArgumentDomain {
      let defaults = freshDefaults()
      defaults.set("https://play.example.org", forKey: ServerStore.key)
      #expect(ServerStore(defaults: defaults).current == other)
    }
  }

  @Test func anOriginInTheArgumentDomainIsHonored() {
    withArgumentDomain([ServerStore.key: "http://10.0.0.5:3000"]) {
      #expect(ServerStore(defaults: freshDefaults()).current.origin == "http://10.0.0.5:3000")
    }
  }
}
