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

/// When a sign-in form's redirect leaves no sign-in page on the stack, and which pages stay
/// (mobile/docs/navigation.md, "Sheets").
struct SignInResetTests {
  private let origin = "http://127.0.0.1:59999"
  private var signIn: URL { URL(string: origin + "/sign-in")! }
  private var start: URL { URL(string: origin + "/")! }

  /// A form's redirect: a followed redirect proposed with `advance`, unless told otherwise.
  private func proposal(
    to path: String,
    action: VisitAction = .advance,
    response: VisitResponse? = VisitResponse(statusCode: 200, redirected: true),
    properties: PathProperties = [:]
  ) -> VisitProposal {
    VisitProposal(
      url: URL(string: origin + path)!,
      options: VisitOptions(action: action, response: response),
      properties: properties)
  }

  private let modal: PathProperties = ["context": "modal"]

  /// A page whose initial and current address are the same path.
  private func page(_ path: String) -> StackPage {
    StackPage(initial: URL(string: origin + path)!, current: URL(string: origin + path)!)
  }

  private func page(initial: String, current: String) -> StackPage {
    StackPage(initial: URL(string: origin + initial)!, current: URL(string: origin + current)!)
  }

  private func reset(
    _ proposal: VisitProposal, stack: [StackPage?], sheetPresented: Bool = false
  ) -> SignInReset {
    SheetRedirect.signInReset(
      proposal, sheetPresented: sheetPresented, stack: stack, signIn: signIn, start: start)
  }

  // MARK: A destination that opens as a sheet

  @Test func aSheetDestinationOverSignInResetsToTheStartPage() {
    for path in ["/games/new", "/account/passkeys/new"] {
      #expect(
        reset(proposal(to: path, properties: modal), stack: [page("/"), page("/sign-in")])
          == .resetToStart, "\(path)")
    }
  }

  @Test func aSheetDestinationOverCheckResetsToTheStartPage() {
    #expect(
      reset(
        proposal(to: "/games/new", properties: modal),
        stack: [page("/"), page("/sign-in/check")]) == .resetToStart)
  }

  @Test func aSignInPageIsRecognizedByItsCurrentAddress() {
    let booted = page(initial: "/account", current: "/sign-in")
    #expect(
      reset(proposal(to: "/games/new", properties: modal), stack: [page("/"), booted])
        == .resetToStart)
  }

  @Test func aQueryStringOnTheTopPageDoesNotMatter() {
    #expect(
      reset(
        proposal(to: "/games/new", properties: modal), stack: [page("/"), page("/sign-in?x=1")])
        == .resetToStart)
  }

  // MARK: A destination that pushes

  @Test func aPushedDestinationReplacesCheckAndKeepsTheStartPage() {
    #expect(
      reset(proposal(to: "/account"), stack: [page("/"), page("/sign-in/check")])
        == .replaceTop(keeping: [0, 1]))
  }

  @Test func aPushedDestinationDropsTheSignInPageBeneathTheTop() {
    #expect(
      reset(
        proposal(to: "/account"),
        stack: [page("/"), page("/sign-in"), page("/sign-in/check")])
        == .replaceTop(keeping: [0, 2]))
  }

  @Test func aBootedSignInPageBeneathTheTopIsDropped() {
    let booted = page(initial: "/account", current: "/sign-in")
    #expect(
      reset(proposal(to: "/account"), stack: [page("/"), booted, page("/sign-in/check")])
        == .replaceTop(keeping: [0, 2]))
  }

  @Test func aPageBetweenTheStartPageAndSignInStays() {
    #expect(
      reset(
        proposal(to: "/account"),
        stack: [page("/"), page("/page"), page("/sign-in"), page("/sign-in/check")])
        == .replaceTop(keeping: [0, 1, 3]))
  }

  @Test func everySignInPageBeneathTheTopIsDropped() {
    #expect(
      reset(
        proposal(to: "/account"),
        stack: [
          page("/"), page("/sign-in"), page("/sign-in/check"), page("/sign-in"),
          page("/sign-in/check"),
        ]) == .replaceTop(keeping: [0, 4]))
  }

  @Test func theFirstPageStaysEvenWhenItsCurrentAddressIsASignInPage() {
    let first = page(initial: "/", current: "/sign-in")
    #expect(
      reset(proposal(to: "/account"), stack: [first, page("/sign-in/check")])
        == .replaceTop(keeping: [0, 1]))
  }

  @Test func aStackOfOneSignInPageKeepsIt() {
    #expect(
      reset(proposal(to: "/account"), stack: [page("/sign-in/check")]) == .replaceTop(keeping: [0]))
  }

  @Test func theEmailedLinksConfirmationPageCounts() {
    #expect(
      reset(proposal(to: "/account"), stack: [page("/"), page("/sign-in/link")])
        == .replaceTop(keeping: [0, 1]))
  }

  @Test func aGamePageIsPushedLikeAccount() {
    #expect(
      reset(proposal(to: "/games/abc"), stack: [page("/"), page("/sign-in/check")])
        == .replaceTop(keeping: [0, 1]))
  }

  // MARK: Everything else is left to the library

  @Test func aPresentedSheetLeavesTheRedirectToTheLibrary() {
    #expect(
      reset(
        proposal(to: "/account"), stack: [page("/"), page("/sign-in/check")], sheetPresented: true)
        == .unchanged)
  }

  @Test func aReplaceIsALinksRedirect() {
    #expect(
      reset(proposal(to: "/account", action: .replace), stack: [page("/"), page("/sign-in")])
        == .unchanged)
  }

  @Test func aProposalWithNoRedirectedResponseIsLeftAlone() {
    let stack = [page("/"), page("/sign-in/check")]
    #expect(reset(proposal(to: "/account", response: nil), stack: stack) == .unchanged)
    #expect(
      reset(
        proposal(to: "/account", response: VisitResponse(statusCode: 200, redirected: false)),
        stack: stack) == .unchanged)
  }

  @Test func anEmptyStackIsLeftAlone() {
    #expect(reset(proposal(to: "/account"), stack: []) == .unchanged)
  }

  @Test func aTopPageThatIsNotASignInPageIsLeftAlone() {
    let tops: [StackPage?] = [
      page("/"), page("/account"), page("/sign-in-help"), page("/signin"),
      StackPage(
        initial: URL(string: "http://127.0.0.1:59998/sign-in")!,
        current: URL(string: "http://127.0.0.1:59998/sign-in")!),
      nil,
    ]
    for top in tops {
      #expect(
        reset(proposal(to: "/account"), stack: [page("/"), top]) == .unchanged,
        "\(String(describing: top))")
    }
  }

  @Test func aSignInPageBeneathANonSignInTopIsLeftAlone() {
    #expect(
      reset(proposal(to: "/account"), stack: [page("/"), page("/sign-in"), page("/account")])
        == .unchanged)
  }

  @Test func aSignInStepIsLeftAlone() {
    #expect(
      reset(proposal(to: "/sign-in/check"), stack: [page("/"), page("/sign-in")]) == .unchanged)
    #expect(
      reset(proposal(to: "/sign-in"), stack: [page("/"), page("/sign-in"), page("/sign-in/check")])
        == .unchanged)
    #expect(
      reset(proposal(to: "/sign-in/check?x=1"), stack: [page("/"), page("/sign-in")])
        == .unchanged)
  }

  @Test func theStartPageResetsOnItsOwn() {
    #expect(reset(proposal(to: "/"), stack: [page("/"), page("/sign-in/check")]) == .unchanged)
  }

  @Test func aDestinationWithAnotherPresentationIsLeftToTheLibrary() {
    #expect(
      reset(
        proposal(to: "/account", properties: ["presentation": "pop"]),
        stack: [page("/"), page("/sign-in/check")]) == .unchanged)
  }

  // MARK: Which addresses are sign-in pages

  @Test func theSignInPageAndThePagesUnderItAreSignInPages() {
    for path in ["/sign-in", "/sign-in/check", "/sign-in/link?token=1", "/sign-in?x=1"] {
      #expect(SheetRedirect.isSignInPage(URL(string: origin + path)!, signIn: signIn), "\(path)")
    }
  }

  @Test func otherAddressesAreNotSignInPages() {
    for path in ["/sign-in-help", "/signin", "/account", "/"] {
      #expect(!SheetRedirect.isSignInPage(URL(string: origin + path)!, signIn: signIn), "\(path)")
    }
    #expect(
      !SheetRedirect.isSignInPage(URL(string: "http://127.0.0.1:59998/sign-in")!, signIn: signIn))
  }
}
