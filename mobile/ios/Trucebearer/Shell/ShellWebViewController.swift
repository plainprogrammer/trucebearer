// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// The base of every page the shell shows. A page that has rendered has loaded, so a "Can't
/// reach" screen still over it is stale, as when the library reloads the page by itself after
/// its web view's process ends (mobile/docs/server.md, "The 'Can't reach' screen").
///
/// The page's activation hooks are left alone, so a subclass can use them.
class ShellWebViewController: HotwireWebViewController {
  override func visitableDidRender() {
    super.visitableDidRender()
    ConnectionErrorView.clear(from: view)
  }
}
