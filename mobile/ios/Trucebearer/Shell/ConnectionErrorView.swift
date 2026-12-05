// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import UIKit

/// Covers a page that could not load because the server could not be reached, and offers to
/// try again or to choose another server.
final class ConnectionErrorView: UIView {
  private let onTryAgain: () -> Void

  init(
    displayText: String, onTryAgain: @escaping () -> Void,
    onChangeServer: @escaping () -> Void
  ) {
    self.onTryAgain = onTryAgain
    super.init(frame: .zero)
    backgroundColor = .systemBackground

    let label = UILabel()
    label.text = "Can't reach \(displayText)."
    label.font = .preferredFont(forTextStyle: .title3)
    label.adjustsFontForContentSizeCategory = true
    label.numberOfLines = 0
    label.textAlignment = .center

    let tryAgain = UIButton.titled("Try again", identifier: "error-try-again", style: .filled()) {
      [weak self] in self?.tryAgain()
    }
    let changeServer = UIButton.titled(
      "Change server", identifier: "error-change-server", style: .plain(), action: onChangeServer)

    let stack = UIStackView(arrangedSubviews: [label, tryAgain, changeServer])
    stack.axis = .vertical
    stack.spacing = 16
    stack.alignment = .center
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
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
