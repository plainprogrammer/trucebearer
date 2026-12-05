// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative
import Testing
import UIKit

@testable import Trucebearer

/// The Close item every sheet page carries (mobile/docs/navigation.md, "Sheets").
@MainActor
struct ShellSheetViewControllerTests {
  private let url = URL(string: "http://127.0.0.1:59999/games/new")!

  @Test func closeItemCarriesTheIdentifierAndNoCustomLabel() throws {
    let sheet = ShellSheetViewController(url: url, onClose: {})
    sheet.loadViewIfNeeded()

    let item = try #require(sheet.navigationItem.rightBarButtonItem)
    #expect(item.accessibilityIdentifier == "sheet-close-button")
    // The shell sets no accessibility label: the system supplies "Close" and translates it.
    #expect(item.accessibilityLabel == nil)
    // The leading side is the sheet's own Back on a step, so the controller holds nothing there.
    #expect(sheet.navigationItem.leftBarButtonItem == nil)
  }

  @Test func closeItemExistsBeforeAnyPageLoads() throws {
    let sheet = ShellSheetViewController(url: url, onClose: {})
    // No visit is made: the item comes from the controller's own load, not from a page.
    sheet.loadViewIfNeeded()

    #expect(
      sheet.navigationItem.rightBarButtonItem?.accessibilityIdentifier == "sheet-close-button")
  }

  @Test func performingTheItemCallsOnCloseOnce() throws {
    var closed = 0
    let sheet = ShellSheetViewController(url: url, onClose: { closed += 1 })
    sheet.loadViewIfNeeded()

    let item = try #require(sheet.navigationItem.rightBarButtonItem)
    let action = try #require(item.primaryAction)
    action.performWithSender(item, target: nil)

    #expect(closed == 1)
  }
}
