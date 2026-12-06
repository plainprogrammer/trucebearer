// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import Trucebearer

/// Pins what the Server screen accepts and how it stores it (mobile/docs/server.md, "Addresses").
struct ServerAddressTests {
  struct Accepted: Sendable, CustomTestStringConvertible {
    let input: String
    let origin: String
    var testDescription: String { input }
  }

  struct Refused: Sendable, CustomTestStringConvertible {
    let input: String
    let error: ServerAddressError
    var testDescription: String { input.isEmpty ? "(empty)" : "\"\(input)\"" }
  }

  static let accepted: [Accepted] = [
    Accepted(input: "play.example.org", origin: "https://play.example.org"),
    Accepted(input: "  https://Play.Example.org/  ", origin: "https://play.example.org"),
    Accepted(input: "play.example.org:8443", origin: "https://play.example.org:8443"),
    Accepted(input: "https://play.example.org:443", origin: "https://play.example.org"),
    Accepted(input: "http://localhost:3000", origin: "http://localhost:3000"),
    Accepted(input: "http://192.168.1.20:3000", origin: "http://192.168.1.20:3000"),
    Accepted(input: "http://10.0.0.5", origin: "http://10.0.0.5"),
    Accepted(input: "http://172.16.4.1:3000", origin: "http://172.16.4.1:3000"),
    Accepted(input: "http://mac.local:3000", origin: "http://mac.local:3000"),
    Accepted(input: "http://127.0.0.1:8123", origin: "http://127.0.0.1:8123"),
    Accepted(input: "http://[::1]:3000", origin: "http://[::1]:3000"),
    Accepted(input: "192.168.1.20:3000", origin: "https://192.168.1.20:3000"),
    Accepted(input: "http://169.254.10.20", origin: "http://169.254.10.20"),
    Accepted(input: "http://172.31.255.1", origin: "http://172.31.255.1"),
    Accepted(input: "https://010.0.0.5", origin: "https://010.0.0.5"),
  ]

  static let refused: [Refused] = [
    Refused(input: "", error: .empty),
    Refused(input: "   ", error: .empty),
    Refused(input: "not a host", error: .notAnAddress),
    Refused(input: "https://", error: .notAnAddress),
    Refused(input: "play.example.org:99999", error: .notAnAddress),
    Refused(input: "ftp://play.example.org", error: .notAnAddress),
    Refused(input: "play.example.org/games", error: .hasMoreThanHost),
    Refused(input: "https://play.example.org/?a=1", error: .hasMoreThanHost),
    Refused(input: "https://play.example.org/#x", error: .hasMoreThanHost),
    Refused(input: "https://user@play.example.org", error: .hasMoreThanHost),
    Refused(input: "http://play.example.org", error: .insecure),
    Refused(input: "http://172.32.0.1", error: .insecure),
    Refused(input: "http://8.8.8.8", error: .insecure),
    Refused(input: "http://010.0.0.5", error: .insecure),
    Refused(input: "http://192.168.01.20", error: .insecure),
    Refused(input: "http://127.0.0.01", error: .insecure),
    Refused(input: "http://localhost.evil.com", error: .insecure),
    Refused(input: "http://10.0.0.5.evil.com", error: .insecure),
    Refused(input: "http://127.1", error: .insecure),
    Refused(input: "http://172.15.0.1", error: .insecure),
    Refused(input: "http://foo.local.", error: .notAnAddress),
  ]

  @Test(arguments: accepted)
  func acceptsInput(_ row: Accepted) throws {
    let address = try ServerAddress(userInput: row.input)
    #expect(address.origin == row.origin)
  }

  @Test(arguments: refused)
  func refusesInput(_ row: Refused) {
    #expect(throws: row.error) {
      try ServerAddress(userInput: row.input)
    }
  }

  @Test(arguments: accepted)
  func storedOriginRoundTrips(_ row: Accepted) {
    let stored = ServerAddress(stored: row.origin)
    #expect(stored != nil)
    #expect(stored?.origin == row.origin)
  }

  @Test(arguments: ["", "garbage", "https://play.example.org/"])
  func storedRefusesAnythingButAnOrigin(_ text: String) {
    #expect(ServerAddress(stored: text) == nil)
  }

  @Test func defaultIsTheHostedInstance() {
    #expect(ServerAddress.default.origin == "https://play.trucebearer.app")
    #expect(ServerAddress.default.displayText == "play.trucebearer.app")
    #expect(!ServerAddress.default.isLocalNetwork)
  }

  @Test func derivedURLs() throws {
    let address = try ServerAddress(userInput: "play.example.org:8443")
    #expect(address.startURL.absoluteString == "https://play.example.org:8443/")
    #expect(address.healthURL.absoluteString == "https://play.example.org:8443/up")
  }

  @Test func thePathConfigurationURLIsTheVersionOneAddress() {
    let address = ServerAddress(stored: "https://play.example.org:8443")!
    #expect(
      address.pathConfigurationURL.absoluteString
        == "https://play.example.org:8443/native/path-configuration/v1.json")
  }

  @Test func accountURLIsTheOriginFollowedByAccount() throws {
    let expected = [
      ("play.trucebearer.app", "https://play.trucebearer.app/account"),
      ("play.example.org", "https://play.example.org/account"),
      ("http://localhost:3000", "http://localhost:3000/account"),
      ("play.example.org:8443", "https://play.example.org:8443/account"),
    ]
    for (input, accountURL) in expected {
      let address = try ServerAddress(userInput: input)
      #expect(address.accountURL.absoluteString == accountURL)
    }
  }

  @Test func signInURLIsTheOriginFollowedBySignIn() throws {
    let expected = [
      ("play.trucebearer.app", "https://play.trucebearer.app/sign-in"),
      ("play.example.org", "https://play.example.org/sign-in"),
      ("http://localhost:3000", "http://localhost:3000/sign-in"),
      ("play.example.org:8443", "https://play.example.org:8443/sign-in"),
    ]
    for (input, signInURL) in expected {
      let address = try ServerAddress(userInput: input)
      #expect(address.signInURL.absoluteString == signInURL)
    }
  }

  @Test func httpOriginKeepsItsSchemeInDisplayText() throws {
    let address = try ServerAddress(userInput: "http://localhost:3000")
    #expect(address.displayText == "http://localhost:3000")
    #expect(address.isLocalNetwork)
  }

  @Test func equalAddressesAreEqual() throws {
    let a = try ServerAddress(userInput: "Play.Example.org")
    let b = try ServerAddress(userInput: "https://play.example.org/")
    #expect(a == b)
  }
}
