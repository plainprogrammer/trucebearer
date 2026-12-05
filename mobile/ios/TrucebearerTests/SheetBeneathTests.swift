// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative
import Testing
import UIKit

@testable import Trucebearer

/// Which page a sheet flags when it opens (mobile/docs/navigation.md, "Sheets").
@MainActor
struct SheetBeneathTests {
  private let url = URL(string: "http://127.0.0.1:59999/")!

  private func page() -> ShellPageViewController {
    ShellPageViewController(url: url, onAccount: {}, onFreshReturn: {})
  }

  @Test func aSheetFlagsThePageItOpensOver() {
    let top = page()

    SheetBeneath.flag(for: .modal, onTopOf: top)

    #expect(top.isFlaggedFresh)
  }

  @Test func aPushedPageFlagsNothing() {
    let top = page()

    SheetBeneath.flag(for: .default, onTopOf: top)

    #expect(!top.isFlaggedFresh)
  }

  @Test func noTopControllerOrAnotherKindOfOneIsLeftAlone() {
    let beneath = page()
    let stack = UINavigationController(rootViewController: beneath)
    stack.pushViewController(ShellSheetViewController(url: url, onClose: {}), animated: false)

    SheetBeneath.flag(for: .modal, onTopOf: nil)
    SheetBeneath.flag(for: .modal, onTopOf: UIViewController())
    SheetBeneath.flag(for: .modal, onTopOf: stack.topViewController)

    #expect(!beneath.isFlaggedFresh)
  }
}
