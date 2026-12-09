// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import UIKit

/// Covers a page that could not load because the server could not be reached, and offers to
/// try again or to choose another server. The screen scrolls when its content is taller than the
/// screen, as at the largest text sizes (mobile/docs/server.md, "Large text and screen readers").
final class ConnectionErrorView: UIView {
  /// Posts an accessibility notification. It is a parameter so that a test can check the
  /// notification without VoiceOver; the default posts it to the system.
  typealias Announce = @MainActor (UIAccessibility.Notification, Any?) -> Void

  private let onTryAgain: () -> Void
  private let announce: Announce
  /// Weak, so the screen never keeps its page alive.
  private weak var page: UIViewController?
  private var hasAnnounced = false

  let scrollView = UIScrollView()
  let stack = UIStackView()
  let message = UILabel()

  init(
    displayText: String, onTryAgain: @escaping () -> Void,
    onChangeServer: @escaping () -> Void,
    announce: @escaping Announce = { UIAccessibility.post(notification: $0, argument: $1) }
  ) {
    self.onTryAgain = onTryAgain
    self.announce = announce
    super.init(frame: .zero)
    backgroundColor = .systemBackground
    // VoiceOver skips the page's content, a sibling of this screen, while it is up
    // (mobile/docs/server.md, "Large text and screen readers").
    accessibilityViewIsModal = true

    message.text = "Can't reach \(displayText)."
    message.font = .preferredFont(forTextStyle: .title3)
    message.adjustsFontForContentSizeCategory = true
    message.numberOfLines = 0
    message.textAlignment = .center

    let tryAgain = UIButton.titled("Try again", identifier: "error-try-again", style: .filled()) {
      [weak self] in self?.tryAgain()
    }
    let changeServer = UIButton.titled(
      "Change server", identifier: "error-change-server", style: .plain(), action: onChangeServer)

    stack.addArrangedSubview(message)
    stack.addArrangedSubview(tryAgain)
    stack.addArrangedSubview(changeServer)
    stack.axis = .vertical
    stack.spacing = 16
    stack.alignment = .center
    stack.translatesAutoresizingMaskIntoConstraints = false

    // The scroll view is the safe area, so "does not scroll" means the content fits its bounds.
    scrollView.accessibilityIdentifier = "error-screen-scroll"
    scrollView.contentInsetAdjustmentBehavior = .never
    scrollView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(scrollView)

    // At least as tall as the scroll view, so a short stack is centered in it. The lower-priority
    // equal height breaks the tie so that such a container is exactly the scroll view's height.
    let container = UIView()
    container.translatesAutoresizingMaskIntoConstraints = false
    scrollView.addSubview(container)
    container.addSubview(stack)

    let content = scrollView.contentLayoutGuide
    let visible = scrollView.frameLayoutGuide
    let matchHeight = container.heightAnchor.constraint(equalTo: visible.heightAnchor)
    matchHeight.priority = .defaultLow
    NSLayoutConstraint.activate([
      scrollView.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
      scrollView.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor),
      scrollView.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor),

      container.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      container.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      container.topAnchor.constraint(equalTo: content.topAnchor),
      container.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      container.widthAnchor.constraint(equalTo: visible.widthAnchor),
      container.heightAnchor.constraint(greaterThanOrEqualTo: visible.heightAnchor),
      matchHeight,

      // Centered when it fits; when it does not, the top limit wins and the stack starts at the
      // top, so the message is in view first and its top edge can be reached.
      stack.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      stack.topAnchor.constraint(greaterThanOrEqualTo: container.topAnchor, constant: 24),
      stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -24),
      stack.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ConnectionErrorView is built in code, never from a storyboard")
  }

  /// Fills the page's view, the way the library adds its own error view, replacing any earlier
  /// one, and tells VoiceOver the screen has replaced the page.
  func cover(_ page: UIViewController) {
    let view: UIView = page.view
    Self.remove(from: view)
    view.addSubview(self)
    translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      leadingAnchor.constraint(equalTo: view.leadingAnchor),
      trailingAnchor.constraint(equalTo: view.trailingAnchor),
      topAnchor.constraint(equalTo: view.topAnchor),
      bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
    // Set last, so that `didMoveToWindow` inside `addSubview`, which finds no page, leaves the
    // decision here: the announcement then waits for the page's transition, and its message has
    // been laid out when it is posted.
    self.page = page
    settleThenAnnounce()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil && !hasAnnounced { settleThenAnnounce() }
  }

  /// The system posts its own screen change when a transition ends, which would move VoiceOver off
  /// the message, so a page that is still transitioning is announced after the transition, never
  /// after a fixed delay.
  private func settleThenAnnounce() {
    // Without a page the screen has not been covered yet, so it is not this call's to decide.
    guard let page else { return }
    guard let coordinator = page.transitionCoordinator else {
      postIfStillShown()
      return
    }
    let queued = coordinator.animate(alongsideTransition: nil) { [weak self] _ in
      MainActor.assumeIsolated { self?.postIfStillShown() }
    }
    // The completion may never run, as when the transition has already finished.
    if !queued { postIfStillShown() }
  }

  /// Announces once. A screen that was removed or replaced says nothing, and one that is not in a
  /// window yet stays pending until `didMoveToWindow`.
  private func postIfStillShown() {
    guard superview != nil, !hasAnnounced, window != nil else { return }
    hasAnnounced = true
    // VoiceOver moves to the message where it is, so it must have its frame.
    layoutIfNeeded()
    announce(.screenChanged, message)
  }

  static func remove(from view: UIView) {
    for screen in view.subviews where screen is ConnectionErrorView {
      screen.removeFromSuperview()
    }
  }

  /// Removes every screen over `view` because the page under it has loaded, which the person did
  /// nothing to cause, and tells VoiceOver the screen changed so it does not keep a focus on
  /// controls that are gone. A screen that never announced itself has nothing to take back.
  static func clear(from view: UIView) {
    for screen in view.subviews.compactMap({ $0 as? ConnectionErrorView }) {
      screen.removeFromSuperview()
      if screen.hasAnnounced { screen.announce(.screenChanged, nil) }
    }
  }

  private func tryAgain() {
    removeFromSuperview()
    onTryAgain()
  }

}
