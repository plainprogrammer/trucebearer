// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// A page the shell pushes, with an "Account" bar button on the trailing side that opens the
/// server's account page (mobile/docs/navigation.md, "The Account button"). The button sits
/// opposite Back, so the two never compete. A sheet has no such button.
class ShellPageViewController: HotwireWebViewController {
  private let onAccount: () -> Void

  init(url: URL, onAccount: @escaping () -> Void) {
    self.onAccount = onAccount
    super.init(url: url)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ShellPageViewController is built in code, never from a storyboard")
  }

  override func viewDidLoad() {
    super.viewDidLoad()

    let button = UIBarButtonItem(
      image: UIImage(systemName: "person.crop.circle"),
      primaryAction: UIAction { [weak self] _ in self?.onAccount() })
    button.accessibilityLabel = "Account"
    button.accessibilityIdentifier = "account-button"
    navigationItem.rightBarButtonItem = button
  }
}
