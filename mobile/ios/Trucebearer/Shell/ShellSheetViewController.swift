// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit
import WebKit

/// A page the shell shows in a sheet, with the system's Close item on the trailing side
/// (mobile/docs/navigation.md, "Sheets"). Close dismisses the whole sheet, whichever step of it
/// is showing; the sheet's own Back, on the leading side, goes back one step.
///
/// The library's own Done option is not used. Done says "I finished and saved", which is the
/// wrong word for a form a person may abandon, and its item carries no identifier a test could
/// find. Close is the system's item, so its label, its translation and its size are the
/// system's, and the shell sets none of them.
///
/// The bar's title follows the page's title. The library copies the web view's title to the bar
/// once, when a visit renders, and a web view reports a new title only after the page has
/// swapped, so that copy can read the title of the page the web view showed before: the sheet
/// that opens after a sheet that showed Sign in would still say "Sign in". The sheet therefore
/// watches its web view's title for as long as the web view is its own, and an empty title (a
/// page between loads) leaves the last one on the bar (mobile/docs/navigation.md, "Sheets").
final class ShellSheetViewController: HotwireWebViewController {
  private let onClose: () -> Void
  /// Held only while this sheet owns the session's web view, so it never watches a web view
  /// another page has since been given.
  private var titleObservation: NSKeyValueObservation?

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

  override func visitableDidActivateWebView(_ webView: WKWebView) {
    super.visitableDidActivateWebView(webView)
    titleObservation = webView.observe(\.title, options: [.new]) { [weak self] _, change in
      let title = change.newValue.flatMap { $0 }
      MainActor.assumeIsolated { self?.show(title: title) }
    }
  }

  override func visitableDidDeactivateWebView() {
    super.visitableDidDeactivateWebView()
    titleObservation = nil
  }

  private func show(title: String?) {
    guard let title, !title.isEmpty else { return }
    navigationItem.title = title
  }
}
