// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import Trucebearer

/// Pins how the server is remembered (mobile/docs/server.md, "Remembering the server").
///
/// Each test builds its own in-memory defaults (`InMemoryDefaults`), so none changes anything
/// another suite can see and none leaves a preference on the simulator.
struct ServerStoreTests {
  private let other = ServerAddress(stored: "https://play.example.org")!

  @Test func nothingStoredGivesTheDefault() {
    #expect(ServerStore(defaults: InMemoryDefaults()).current == .default)
  }

  @Test func aSavedAddressIsReadByANewStoreOnTheSameDefaults() {
    let defaults = InMemoryDefaults()
    ServerStore(defaults: defaults).save(other)
    #expect(ServerStore(defaults: defaults).current == other)
  }

  @Test func saveUpdatesCurrentWhileAShadowingValueStillHidesTheKey() {
    let store = ServerStore(
      defaults: InMemoryDefaults(shadowing: [ServerStore.key: "http://127.0.0.1:59999"]))
    #expect(store.current.origin == "http://127.0.0.1:59999")
    store.save(other)
    #expect(store.current == other)
  }

  @Test(arguments: [
    "", "garbage", "https://play.example.org/extra", "HTTPS://Play.Example.org",
  ])
  func aStoredStringThatIsNotAnOriginGivesTheDefault(_ text: String) {
    let defaults = InMemoryDefaults(values: [ServerStore.key: text])
    #expect(ServerStore(defaults: defaults).current == .default)
  }

  @Test func aStoredNumberGivesTheDefault() {
    let defaults = InMemoryDefaults(values: [ServerStore.key: 42])
    #expect(ServerStore(defaults: defaults).current == .default)
  }

  @Test func aStringPutUnderTheKeyByHandIsHonored() {
    let defaults = InMemoryDefaults(values: [ServerStore.key: "https://play.example.org"])
    #expect(ServerStore(defaults: defaults).current == other)
  }

  @Test func anOriginThatShadowsTheKeyIsHonored() {
    let defaults = InMemoryDefaults(shadowing: [ServerStore.key: "http://10.0.0.5:3000"])
    #expect(ServerStore(defaults: defaults).current.origin == "http://10.0.0.5:3000")
  }

  /// The real argument domain: the scheme's Test action launches the app that hosts these
  /// tests with `-ServerOrigin`, and the standard defaults hand it to the store. Only read, so
  /// nothing changes for another suite.
  @Test func theSchemesLaunchArgumentKeepsTheHostAppOffTheHostedInstance() {
    #expect(ServerStore().current.origin == "http://127.0.0.1:59999")
  }
}
