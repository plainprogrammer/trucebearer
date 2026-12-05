// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import HotwireNative
import UIKit

/// A page the shell pushes, with an "Account" bar button on the trailing side that opens the
/// server's account page (mobile/docs/navigation.md, "The Account button"). The button sits
/// opposite Back, so the two never compete. A sheet has no such button.
///
/// A page that opened a sheet loads fresh, once, the next time Back reveals it after a push
/// (mobile/docs/navigation.md, "Sheets"). A form in the sheet may end on another page, which the
/// library shows by closing the sheet and pushing that page over this one. Turbo stores this
/// page as a snapshot when the pushed page renders, which is after the library's own clear of
/// the snapshot cache, so Back would restore a copy from before the form. The page is flagged
/// when the sheet opens, because a redirecting form is proposed after the library has already
/// closed the sheet and nothing at its end says a sheet was just up.
///
/// - The first time the flagged page starts to appear after a push covered it, it clears the
///   snapshot cache, so the restore visit that follows finds no snapshot and asks the server
///   once. That happens before `super.viewWillAppear`, which is where the library starts the
///   restore visit; a clear any later would come after it. The clear is the library's own
///   mechanism (`Session.markSnapshotCacheAsStale()` does it when the next page appears), moved
///   to the moment it works. Reloading the session instead reloads its topmost visit, which on
///   Back is the page being left.
/// - Only a record taken in `viewDidDisappear` is consulted, never the live `disappearReason`,
///   which can already read `.coveredByPush` during the push's own dismissal step. Flagging
///   clears the record, so a push that covered the page before the sheet opened does not count,
///   and a sheet covering the page (full screen on an iPhone in landscape) does not spend the
///   flag.
/// - An interactive Back that the person cancels also starts the appearance, and so spends the
///   flag. The cancelled transition sets it again, so the Back that completes still loads fresh.
class ShellPageViewController: HotwireWebViewController {
  private let onAccount: () -> Void
  private let onFreshReturn: () -> Void
  private var wasCoveredByPush = false

  /// Whether the next appearance after a push covered the page loads it fresh.
  private(set) var isFlaggedFresh = false

  /// `onFreshReturn` empties the web view's snapshot cache. It is a closure, and the coordinator
  /// reads the navigator's session when it runs, because the library replaces the session after
  /// a web view's process ends.
  init(url: URL, onAccount: @escaping () -> Void, onFreshReturn: @escaping () -> Void) {
    self.onAccount = onAccount
    self.onFreshReturn = onFreshReturn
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

  /// Flags the page to load fresh the next time a push that covers it is undone. Flagging again
  /// changes nothing more, so each step a sheet pushes inside itself may flag the same page.
  func loadFreshWhenRevealed() {
    isFlaggedFresh = true
    wasCoveredByPush = false
  }

  override func viewWillAppear(_ animated: Bool) {
    if isFlaggedFresh && wasCoveredByPush {
      isFlaggedFresh = false
      wasCoveredByPush = false
      onFreshReturn()
      transitionCoordinator?.animate(alongsideTransition: nil) { [weak self] context in
        if context.isCancelled { self?.transitionWasCancelled() }
      }
    }
    super.viewWillAppear(animated)
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    if isFlaggedFresh {
      wasCoveredByPush = disappearReason == .coveredByPush
    }
  }

  /// A Back the person began and then cancelled had already spent the flag, so the page is
  /// flagged again, as if a push still covered it.
  func transitionWasCancelled() {
    isFlaggedFresh = true
    wasCoveredByPush = true
  }
}
