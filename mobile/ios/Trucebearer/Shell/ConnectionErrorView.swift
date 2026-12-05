// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import UIKit

/// Covers a page that could not load because the server could not be reached, and offers to
/// try again or to choose another server. The screen scrolls when its content is taller than the
/// screen, as at the largest text sizes (mobile/docs/server.md, "Large text and screen readers").
final class ConnectionErrorView: UIView {
  private let onTryAgain: () -> Void

  let scrollView = UIScrollView()
  let stack = UIStackView()
  let message = UILabel()

  init(
    displayText: String, onTryAgain: @escaping () -> Void,
    onChangeServer: @escaping () -> Void
  ) {
    self.onTryAgain = onTryAgain
    super.init(frame: .zero)
    backgroundColor = .systemBackground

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
    let frame = scrollView.frameLayoutGuide
    let matchHeight = container.heightAnchor.constraint(equalTo: frame.heightAnchor)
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
      container.widthAnchor.constraint(equalTo: frame.widthAnchor),
      container.heightAnchor.constraint(greaterThanOrEqualTo: frame.heightAnchor),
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

  /// Fills the view, the way the library adds its own error view, replacing any earlier one.
  func cover(_ view: UIView) {
    Self.remove(from: view)
    view.addSubview(self)
    translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      leadingAnchor.constraint(equalTo: view.leadingAnchor),
      trailingAnchor.constraint(equalTo: view.trailingAnchor),
      topAnchor.constraint(equalTo: view.topAnchor),
      bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
  }

  static func remove(from view: UIView) {
    for screen in view.subviews where screen is ConnectionErrorView {
      screen.removeFromSuperview()
    }
  }

  private func tryAgain() {
    removeFromSuperview()
    onTryAgain()
  }

}
