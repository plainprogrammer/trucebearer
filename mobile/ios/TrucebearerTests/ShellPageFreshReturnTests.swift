// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative
import Testing
import UIKit

@testable import Trucebearer

/// A page that opened a sheet loads fresh, once, the first time it appears after a push covered
/// it (mobile/docs/navigation.md, "Sheets"). The tests call the appearance methods directly and
/// set the reason the library's navigation controller would have set.
@MainActor
final class ShellPageFreshReturnTests {
  private final class Counter {
    var count = 0
  }

  private let counter = Counter()
  private let page: ShellPageViewController

  private var fresh: Int { counter.count }

  init() {
    let counter = counter
    page = ShellPageViewController(
      url: URL(string: "http://127.0.0.1:59999/")!, onAccount: {},
      onFreshReturn: { counter.count += 1 })
    page.loadViewIfNeeded()
  }

  /// The page leaves the screen the way `reason` says, then comes back.
  private func leaveAndReturn(_ reason: VisitableViewController.DisappearReason) {
    page.disappearReason = reason
    page.viewDidDisappear(false)
    page.viewWillAppear(false)
  }

  @Test func aFlaggedPageLoadsFreshOnceAfterAPushCoveredIt() {
    page.loadFreshWhenRevealed()

    leaveAndReturn(.coveredByPush)
    #expect(fresh == 1)
    #expect(!page.isFlaggedFresh)

    // The flag was spent, so a later push and Back asks for nothing more.
    leaveAndReturn(.coveredByPush)
    #expect(fresh == 1)
  }

  /// Each step a sheet pushes inside itself flags the same page again.
  @Test func flaggingTwiceBeforeTheCoverLoadsOnce() {
    page.loadFreshWhenRevealed()
    page.loadFreshWhenRevealed()

    leaveAndReturn(.coveredByPush)

    #expect(fresh == 1)
  }

  /// On an iPhone in landscape the system presents a sheet full screen, so the page leaves and
  /// returns as the sheet opens and closes; that must not spend the flag.
  @Test func aSheetCoveringThePageDoesNotSpendTheFlag() {
    page.loadFreshWhenRevealed()

    leaveAndReturn(.coveredByModal)
    #expect(fresh == 0)
    #expect(page.isFlaggedFresh)

    leaveAndReturn(.coveredByPush)
    #expect(fresh == 1)
  }

  @Test func aPushThatCoveredThePageBeforeItWasFlaggedDoesNotCount() {
    page.loadFreshWhenRevealed()
    page.disappearReason = .coveredByPush
    page.viewDidDisappear(false)

    page.loadFreshWhenRevealed()
    page.viewWillAppear(false)

    #expect(fresh == 0)
    #expect(page.isFlaggedFresh)
  }

  @Test func anUnflaggedPageNeverLoadsFresh() {
    leaveAndReturn(.coveredByPush)
    leaveAndReturn(.coveredByPush)

    #expect(fresh == 0)
    #expect(!page.isFlaggedFresh)
  }

  /// A Back swipe the person cancels starts the page's appearance, which spends the flag. The
  /// transition's cancellation sets it again, so the Back that completes still loads fresh.
  @Test func aCancelledTransitionFlagsThePageAgain() {
    page.loadFreshWhenRevealed()
    leaveAndReturn(.coveredByPush)
    #expect(fresh == 1)

    page.transitionWasCancelled()
    #expect(page.isFlaggedFresh)

    // The record is re-armed whichever order UIKit sends the callbacks in: `disappearReason`
    // stays `.coveredByPush`, because `HotwireNavigationController.popViewController` only
    // touches the popped page. The next appearance loads fresh.
    page.viewWillAppear(false)
    #expect(fresh == 2)
  }
}
