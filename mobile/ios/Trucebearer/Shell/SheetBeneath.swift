// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// Which page a sheet flags when it opens. The page on top of the main stack is the one the
/// sheet opens over, and it loads fresh the next time Back reveals it after a push
/// (`ShellPageViewController`). The sheet's opening is where it is flagged because every ending
/// of a sheet follows from it, including a redirecting form, which the library proposes after it
/// has already closed the sheet.
enum SheetBeneath {
  /// Flags the page under a sheet that is opening. A page proposed in the default context opens
  /// nothing, and a top that is not one of the shell's pages is left alone.
  @MainActor
  static func flag(for context: Navigation.Context, onTopOf top: UIViewController?) {
    guard context == .modal else { return }
    (top as? ShellPageViewController)?.loadFreshWhenRevealed()
  }
}
