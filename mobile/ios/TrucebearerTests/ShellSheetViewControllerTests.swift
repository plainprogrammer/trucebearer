// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative
import Testing
import UIKit
import WebKit

@testable import Trucebearer

/// The Close item every sheet page carries (mobile/docs/navigation.md, "Sheets").
@MainActor
struct ShellSheetViewControllerTests {
  private let url = URL(string: "http://127.0.0.1:59999/games/new")!

  @Test func closeItemCarriesTheIdentifierAndNoCustomLabel() throws {
    let sheet = ShellSheetViewController(url: url, onClose: {})
    sheet.loadViewIfNeeded()

    let item = try #require(sheet.navigationItem.rightBarButtonItem)
    #expect(item.accessibilityIdentifier == "sheet-close-button")
    // The shell sets no accessibility label: the system supplies "Close" and translates it.
    #expect(item.accessibilityLabel == nil)
    // The leading side is the sheet's own Back on a step, so the controller holds nothing there.
    #expect(sheet.navigationItem.leftBarButtonItem == nil)
  }

  @Test func closeItemExistsBeforeAnyPageLoads() throws {
    let sheet = ShellSheetViewController(url: url, onClose: {})
    // No visit is made: the item comes from the controller's own load, not from a page.
    sheet.loadViewIfNeeded()

    #expect(
      sheet.navigationItem.rightBarButtonItem?.accessibilityIdentifier == "sheet-close-button")
  }

  @Test func performingTheItemCallsOnCloseOnce() throws {
    var closed = 0
    let sheet = ShellSheetViewController(url: url, onClose: { closed += 1 })
    sheet.loadViewIfNeeded()

    let item = try #require(sheet.navigationItem.rightBarButtonItem)
    let action = try #require(item.primaryAction)
    action.performWithSender(item, target: nil)

    #expect(closed == 1)
  }

  // MARK: The bar title follows the page (mobile/docs/navigation.md, "Sheets")

  /// Loads a page into the web view and waits until the web view reports its title, which is the
  /// moment the library's own copy at render time can already have read a stale one.
  private func load(_ title: String?, into webView: WKWebView) async throws {
    webView.loadHTMLString("<html><head><title>\(title ?? "")</title></head></html>", baseURL: nil)
    try await wait { (webView.title ?? "") == (title ?? "") && !webView.isLoading }
  }

  private func wait(_ condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(10)
    while !condition() && Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
    try #require(condition(), "the condition never held")
  }

  @Test func theBarFollowsTheWebViewsTitleOnceItsTitleCatchesUp() async throws {
    let sheet = ShellSheetViewController(url: url, onClose: {})
    sheet.loadViewIfNeeded()
    let webView = WKWebView()
    sheet.visitableDidActivateWebView(webView)

    try await load("Sign in", into: webView)
    try await wait { sheet.navigationItem.title == "Sign in" }

    // The web view's title changes after the visit that rendered it, as it does when a Turbo
    // visit swaps the page: the bar follows.
    try await load("New game", into: webView)
    try await wait { sheet.navigationItem.title == "New game" }
  }

  @Test func theBarCorrectsTheLibrarysStaleCopyAtRender() async throws {
    let webView = WKWebView()
    try await load("Sign in", into: webView)
    let sheet = ShellSheetViewController(url: url, onClose: {})
    sheet.loadViewIfNeeded()
    // The library installs the web view in the sheet's view and then tells the sheet.
    sheet.visitableView.activateWebView(webView, forVisitable: sheet)
    sheet.visitableDidActivateWebView(webView)

    // A visit renders while the web view still reports the title of the page it showed
    // before: the library copies that title to the bar.
    sheet.visitableDidRender()
    #expect(sheet.navigationItem.title == "Sign in")

    // The web view then reports the rendered page's title, and the bar follows.
    try await load("New game", into: webView)
    try await wait { sheet.navigationItem.title == "New game" }
  }

  @Test func anEmptyTitleLeavesTheLastOneOnTheBar() async throws {
    let sheet = ShellSheetViewController(url: url, onClose: {})
    sheet.loadViewIfNeeded()
    let webView = WKWebView()
    sheet.visitableDidActivateWebView(webView)
    try await load("New game", into: webView)
    try await wait { sheet.navigationItem.title == "New game" }

    try await load(nil, into: webView)

    #expect(sheet.navigationItem.title == "New game")
  }

  @Test func aDeactivatedSheetStopsFollowingTheWebView() async throws {
    let sheet = ShellSheetViewController(url: url, onClose: {})
    sheet.loadViewIfNeeded()
    let webView = WKWebView()
    sheet.visitableDidActivateWebView(webView)
    try await load("New game", into: webView)
    try await wait { sheet.navigationItem.title == "New game" }

    sheet.visitableDidDeactivateWebView()
    // The web view now belongs to another sheet, which shows another page.
    try await load("Account", into: webView)

    #expect(sheet.navigationItem.title == "New game")
  }
}
