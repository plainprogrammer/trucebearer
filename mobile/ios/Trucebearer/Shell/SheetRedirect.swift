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

  /// What to do when a form on a sign-in page has redirected to a page that is not one
  /// (mobile/docs/navigation.md, "Sheets").
  ///
  /// Sign in and "Check your email" must not stay beneath the destination, whatever it is. The
  /// library has already popped the form's page when the destination opens as a sheet, which
  /// reveals Sign in, and pops nothing when it pushes. A path rule cannot say either: a rule sets
  /// a page's context and presentation, never what happens to the stack.
  ///
  /// It acts only on a form's redirect (a followed redirect proposed with `advance`; a link's is
  /// proposed with `replace`), with no sheet presented (a form inside a sheet is the library's),
  /// when the page on top of the stack is a sign-in page, and the destination is neither a sign-in
  /// page nor the start page (whose own rule already resets the stack). `stack` holds the main
  /// stack's controllers in order, `nil` for one that is not a web page.
  static func signInReset(
    _ proposal: VisitProposal, sheetPresented: Bool, stack: [StackPage?], signIn: URL, start: URL
  ) -> SignInReset {
    guard !sheetPresented,
      proposal.options.action == .advance,
      proposal.options.response?.redirected == true,
      proposal.presentation == .default,
      let top = stack.last,
      let topPage = top,
      isSignInPage(topPage, signIn: signIn),
      !isSignInPage(proposal.url, signIn: signIn),
      !isSamePage(proposal.url, as: start)
    else { return .unchanged }

    if proposal.context == .modal { return .resetToStart }

    let last = stack.count - 1
    var keeping = [0]
    for index in 1..<max(last, 1) {
      if let page = stack[index], isSignInPage(page, signIn: signIn) { continue }
      keeping.append(index)
    }
    if last > 0 { keeping.append(last) }
    return .replaceTop(keeping: keeping)
  }

  /// True when `url` is on the same origin as `signIn` and its path is that page's or is under it
  /// (`/sign-in/check`), whatever the query string. A path that only begins with the same letters
  /// (`/sign-in-help`) is not one.
  static func isSignInPage(_ url: URL, signIn: URL) -> Bool {
    guard
      let lhs = URLComponents(url: url, resolvingAgainstBaseURL: false),
      let rhs = URLComponents(url: signIn, resolvingAgainstBaseURL: false)
    else { return false }
    return lhs.scheme == rhs.scheme && lhs.host == rhs.host && lhs.port == rhs.port
      && (lhs.path == rhs.path || lhs.path.hasPrefix(rhs.path + "/"))
  }

  private static func isSignInPage(_ page: StackPage, signIn: URL) -> Bool {
    isSignInPage(page.initial, signIn: signIn) || isSignInPage(page.current, signIn: signIn)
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

/// A web page on the main stack: the address its controller was made for and the address its web
/// view last held. They differ when the web view followed a redirect before Turbo had booted, so
/// the controller made for `/account` can be showing Sign in.
struct StackPage: Equatable {
  let initial: URL
  let current: URL
}

/// What the shell does to the main stack when a sign-in form redirects away from the sign-in pages.
enum SignInReset: Equatable {
  /// Leave the proposal to the library.
  case unchanged
  /// The destination opens as a sheet: reset the stack to the start page first.
  case resetToStart
  /// The destination pushes: keep the controllers at these indices (ascending: the first page,
  /// every other page that is not a sign-in page, then the top), then replace the top.
  case replaceTop(keeping: [Int])
}
