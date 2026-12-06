// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative

/// Tells a sheet's redirect to Sign in from every other proposal (mobile/docs/navigation.md,
/// "Sheets").
///
/// Once a sheet's web view has loaded a page, Turbo follows a redirect itself and proposes the
/// destination as a `replace`. The library has by then closed the sheet, so the replace lands on
/// the page the sheet opened over and leaves Sign in with no Back. The shell pushes Sign in
/// instead. A path rule cannot do this: a rule sets a page's context and presentation, never the
/// visit's action, and it would also apply to the redirects in the main stack that must replace.
enum SheetRedirect {
  /// True when `proposal` is a followed redirect, proposed with `replace` in the default context,
  /// to the sign-in page, and a sheet opened since the last proposal the shell handled.
  ///
  /// A form that ends on another page is proposed with `advance` and already pushes, so it never
  /// matches. A destination that is not exactly the sign-in page (its query string aside) does
  /// not match either: every other redirect out of a sheet keeps the library's behavior.
  static func pushesSignIn(_ proposal: VisitProposal, sheetOpened: Bool, signIn: URL) -> Bool {
    guard sheetOpened,
      proposal.options.action == .replace,
      proposal.options.response?.redirected == true,
      proposal.context == .default
    else { return false }
    return isSamePage(proposal.url, as: signIn)
  }

  private static func isSamePage(_ url: URL, as page: URL) -> Bool {
    guard
      let lhs = URLComponents(url: url, resolvingAgainstBaseURL: false),
      let rhs = URLComponents(url: page, resolvingAgainstBaseURL: false)
    else { return false }
    return lhs.scheme == rhs.scheme && lhs.host == rhs.host && lhs.port == rhs.port
      && lhs.path == rhs.path
  }
}
