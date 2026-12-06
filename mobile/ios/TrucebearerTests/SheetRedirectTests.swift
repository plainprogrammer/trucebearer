// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative
import Testing

@testable import Trucebearer

/// When a redirect out of a sheet pushes Sign in instead of replacing the page beneath
/// (mobile/docs/navigation.md, "Sheets").
struct SheetRedirectTests {
  private let signIn = URL(string: "http://127.0.0.1:59999/sign-in")!

  /// A proposal that is a followed redirect, proposed with `replace` in the default context,
  /// unless the arguments say otherwise.
  private func proposal(
    to url: String = "http://127.0.0.1:59999/sign-in",
    action: VisitAction = .replace,
    response: VisitResponse? = VisitResponse(statusCode: 200, redirected: true),
    properties: PathProperties = [:]
  ) -> VisitProposal {
    VisitProposal(
      url: URL(string: url)!,
      options: VisitOptions(action: action, response: response),
      properties: properties)
  }

  private func pushes(_ proposal: VisitProposal, sheetOpened: Bool = true) -> Bool {
    SheetRedirect.pushesSignIn(proposal, sheetOpened: sheetOpened, signIn: signIn)
  }

  @Test func aRedirectedReplaceToSignInAfterASheetOpenedPushes() {
    #expect(pushes(proposal()))
  }

  @Test func aQueryStringOnSignInDoesNotMatter() {
    #expect(pushes(proposal(to: "http://127.0.0.1:59999/sign-in?next=1")))
  }

  @Test func noSheetOpenedMeansTheLibraryReplaces() {
    #expect(!pushes(proposal(), sheetOpened: false))
  }

  @Test func aFormRedirectProposedWithAdvanceIsLeftAlone() {
    #expect(!pushes(proposal(action: .advance)))
  }

  @Test func aProposalWithNoResponseIsNotARedirect() {
    #expect(!pushes(proposal(response: nil)))
  }

  @Test func aResponseThatWasNotRedirectedIsNotARedirect() {
    #expect(!pushes(proposal(response: VisitResponse(statusCode: 200, redirected: false))))
  }

  @Test func aSignInThatRulesOpenAsASheetStaysInTheSheet() {
    #expect(!pushes(proposal(properties: ["context": "modal"])))
  }

  @Test func onlyTheSignInPageItselfMatches() {
    let others = [
      "http://127.0.0.1:59999/sign-in/check",
      "http://127.0.0.1:59999/sign-in-help",
      "http://127.0.0.1:59999/account",
      "http://127.0.0.1:59999/",
      "http://127.0.0.1:59999/games/new",
    ]
    for other in others {
      #expect(!pushes(proposal(to: other)), "\(other)")
    }
  }

  @Test func anotherOriginsSignInDoesNotMatch() {
    #expect(!pushes(proposal(to: "http://127.0.0.1:59998/sign-in")))
    #expect(!pushes(proposal(to: "https://127.0.0.1:59999/sign-in")))
    #expect(!pushes(proposal(to: "http://localhost:59999/sign-in")))
  }
}
