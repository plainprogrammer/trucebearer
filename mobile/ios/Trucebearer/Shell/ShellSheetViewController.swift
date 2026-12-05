// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// A page the shell shows in a sheet, with the system's Close item on the trailing side
/// (mobile/docs/navigation.md, "Sheets"). Close dismisses the whole sheet, whichever step of it
/// is showing; the sheet's own Back, on the leading side, goes back one step.
///
/// The library's own Done option is not used. Done says "I finished and saved", which is the
/// wrong word for a form a person may abandon, and its item carries no identifier a test could
/// find. Close is the system's item, so its label, its translation and its size are the
/// system's, and the shell sets none of them.
final class ShellSheetViewController: HotwireWebViewController {
  private let onClose: () -> Void

  init(url: URL, onClose: @escaping () -> Void) {
    self.onClose = onClose
    super.init(url: url)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ShellSheetViewController is built in code, never from a storyboard")
  }

  override func viewDidLoad() {
    super.viewDidLoad()

    let close = UIBarButtonItem(
      systemItem: .close,
      primaryAction: UIAction { [weak self] _ in self?.onClose() })
    close.accessibilityIdentifier = "sheet-close-button"
    navigationItem.rightBarButtonItem = close
  }
}
