// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// The server's start page. Like every pushed page it carries the "Account" bar button
/// (mobile/docs/navigation.md, "The Account button"), and it is the only page that also carries
/// a "Server" button, on the leading side, that leads to choosing another server. Having no
/// Back button, it has the room, and the server is chosen from here and nowhere else.
final class StartPageViewController: ShellPageViewController {
  private let onServer: () -> Void

  init(
    url: URL, onAccount: @escaping () -> Void, onServer: @escaping () -> Void,
    onFreshReturn: @escaping () -> Void
  ) {
    self.onServer = onServer
    super.init(url: url, onAccount: onAccount, onFreshReturn: onFreshReturn)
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
