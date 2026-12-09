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

  /// A web view whose title the test sets and announces the way WebKit does, so no page has to
  /// load: starting a web view's process can take minutes on a loaded machine.
  private final class TitledWebView: WKWebView {
    private var reported: String?
    override var title: String? { reported }

    func report(_ title: String?) {
      willChangeValue(forKey: "title")
      reported = title
      didChangeValue(forKey: "title")
    }
  }

  /// A sheet with its view loaded and `webView` installed in it, as the library does when a
  /// visit makes the sheet's page the one showing.
  private func activeSheet(showing webView: WKWebView) -> ShellSheetViewController {
    let sheet = ShellSheetViewController(url: url, onClose: {})
    sheet.loadViewIfNeeded()
    sheet.visitableView.activateWebView(webView, forVisitable: sheet)
    sheet.visitableDidActivateWebView(webView)
    return sheet
  }

  @Test func theBarFollowsTheWebViewsTitle() {
    let webView = TitledWebView()
    let sheet = activeSheet(showing: webView)

    webView.report("Sign in")
    #expect(sheet.navigationItem.title == "Sign in")

    // The page changes inside the sheet, as after a redirect or a form: the bar follows.
    webView.report("Create a game")
    #expect(sheet.navigationItem.title == "Create a game")
  }

  @Test func theBarCorrectsTheLibrarysStaleCopyAtRender() {
    let webView = TitledWebView()
    webView.report("Sign in")
    let sheet = activeSheet(showing: webView)

    // A visit renders while the web view still reports the title of the page it showed
    // before: the library copies that title to the bar.
    sheet.visitableDidRender()
    #expect(sheet.navigationItem.title == "Sign in")

    // The web view then reports the rendered page's title, and the bar follows.
    webView.report("Create a game")
    #expect(sheet.navigationItem.title == "Create a game")
  }

  @Test func anEmptyTitleLeavesTheLastOneOnTheBar() {
    let webView = TitledWebView()
    let sheet = activeSheet(showing: webView)
    webView.report("Create a game")

    webView.report("")
    #expect(sheet.navigationItem.title == "Create a game")
    webView.report(nil)
    #expect(sheet.navigationItem.title == "Create a game")
  }

  @Test func aDeactivatedSheetStopsFollowingTheWebView() {
    let webView = TitledWebView()
    let sheet = activeSheet(showing: webView)
    webView.report("Create a game")

    sheet.visitableDidDeactivateWebView()
    // The web view now belongs to another sheet, which shows another page.
    webView.report("Account")

    #expect(sheet.navigationItem.title == "Create a game")
  }
}
