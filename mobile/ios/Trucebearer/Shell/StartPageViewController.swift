// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// The server's start page, with a "Server" bar button that leads to choosing another server.
/// Only the start page carries the button, so it is never inside a sheet and never competes
/// with Back; the web header's "Trucebearer" link returns to the start page from anywhere.
final class StartPageViewController: HotwireWebViewController {
  private let onServer: () -> Void

  init(url: URL, onServer: @escaping () -> Void) {
    self.onServer = onServer
    super.init(url: url)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("StartPageViewController is built in code, never from a storyboard")
  }

  override func viewDidLoad() {
    super.viewDidLoad()

    let button = UIBarButtonItem(
      title: "Server", primaryAction: UIAction { [weak self] _ in self?.onServer() })
    button.accessibilityLabel = "Server"
    button.accessibilityIdentifier = "server-button"
    navigationItem.leftBarButtonItem = button
  }
}
