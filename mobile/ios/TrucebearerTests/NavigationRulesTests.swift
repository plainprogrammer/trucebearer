// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative
import Testing

@testable import Trucebearer

/// Pins the bundled path configuration: which pages push and which open as sheets
/// (mobile/docs/navigation.md, "The rules file" and "Sheets").
/// The library hands a file's rules over synchronously only on the main thread.
@MainActor
struct NavigationRulesTests {
  enum Expectation: String, Sendable {
    case modal
    case push
    case root
  }

  struct Row: Sendable, CustomTestStringConvertible {
    let path: String
    let expectation: Expectation
    var testDescription: String { "\(path) is \(expectation.rawValue)" }
  }

  nonisolated static let game = "/games/abc123"

  nonisolated static func rows(_ paths: [String], _ expectation: Expectation) -> [Row] {
    paths.map { Row(path: $0, expectation: expectation) }
  }

  nonisolated static let table: [Row] =
    rows(["/"], .root)
    + rows(["/games/new", "/games/new?from=home", "/games/new/"], .modal)
    + rows(
      [
        "\(game)/host/close",
        "\(game)/host/retire",
        "\(game)/host/phases/3/reveal",
        "\(game)/host/phases/3/reopen",
        "\(game)/host/phases/3/draw",
        "\(game)/host/seats/france/phases/3/step-in",
        "\(game)/host/seats/france/reissue",
        "\(game)/phases/3/orders/par",
        "\(game)/phases/3/orders/par?draft=abc",
        "\(game)/host/seats/france/phases/3/orders/par",
        "\(game)/host/phases/3/position/units/new",
        "/account/passkeys/new",
        "/account/passkeys/7/remove",
        "/account/passkeys/7/rename",
        "/account/seats/abc123/release",
        "/account/delete",
        "/account/delete/code",
        "/account/delete/code?choice%5Babc123%5D=retire",
        "/admin/invitations/new",
        "/admin/invitations/7/withdraw",
        "/admin/invitations/7/delete",
        "/admin/hosts/7/remove",
      ], .modal)
    + rows(
      [
        game,
        "\(game)/host",
        "\(game)/history",
        "\(game)/board",
        "\(game)/phases/3/orders",
        "\(game)/phases/3/results",
        "\(game)/host/phases/3/position",
        "\(game)/host/phases/3/position/units/par",
        "\(game)/host/phases/3/position/owners",
        "\(game)/host/phases/3/position/date",
        "\(game)/host/seats/france/qr",
        "\(game)/host-link",
        "\(game)/seat-link",
        "\(game)/host/phases/3/results",
        "\(game)/phases/3/replaced/1",
        "/sign-in",
        "/sign-in/check",
        "/sign-in/link",
        "/sign-in?return_to=/games/new",
        "/account",
        "/admin",
        "/admin/invitations",
        "/admin/invitations/link",
        "/admin/hosts",
        "/admin/games",
        "/invitation",
        "/about",
        "/join",
        "/join/XYZ",
        "/anything/unknown",
      ], .push)

  static func loadedConfiguration() throws -> PathConfiguration {
    let url = try #require(
      Bundle.main.url(forResource: "path-configuration", withExtension: "json"))
    return PathConfiguration(sources: [.file(url)])
  }

  static func expect(_ row: Row, in properties: PathProperties) {
    switch row.expectation {
    case .modal:
      #expect(properties["context"] as? String == "modal")
    case .push:
      #expect(properties["context"] as? String == "default")
      #expect(properties["presentation"] == nil)
    case .root:
      #expect(properties["context"] as? String == "default")
      #expect(properties["presentation"] as? String == "replace_root")
    }
  }

  @Test(arguments: table)
  func rulesDecideTheContext(row: Row) throws {
    Self.expect(row, in: try Self.loadedConfiguration().properties(for: row.path))
  }
}
