// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import UIKit

/// The one native screen: a field for the server's address, a way back to the default, and
/// Save, which hands an address back only once the server has answered.
final class ServerViewController: UIViewController {
  private let form: ServerForm
  private let onSaved: (ServerAddress) -> Void

  private let field = UITextField()
  private let message = UILabel()
  private var saveButton: UIButton!
  private var useDefaultButton: UIButton!
  private var cancelItem: UIBarButtonItem!

  init(form: ServerForm, onSaved: @escaping (ServerAddress) -> Void) {
    self.form = form
    self.onSaved = onSaved
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("ServerViewController is built in code, never from a storyboard")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    title = "Server"
    view.backgroundColor = .systemGroupedBackground

    cancelItem = UIBarButtonItem(
      systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?.cancel() })
    cancelItem.accessibilityLabel = "Cancel"
    navigationItem.leftBarButtonItem = cancelItem

    configureField()
    configureMessage()
    useDefaultButton = UIButton.titled(
      "Use the default", identifier: "server-use-default", style: .plain()
    ) { [weak self] in self?.useDefault() }
    saveButton = UIButton.titled("Save", identifier: "server-save", style: .filled()) {
      [weak self] in self?.save()
    }

    layOut([field, message, useDefaultButton, saveButton])
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    field.becomeFirstResponder()
  }

  private func configureField() {
    field.text = form.currentText
    field.accessibilityIdentifier = "server-field"
    field.accessibilityLabel = "Server"
    field.font = .preferredFont(forTextStyle: .body)
    field.adjustsFontForContentSizeCategory = true
    field.borderStyle = .roundedRect
    field.keyboardType = .URL
    field.autocorrectionType = .no
    field.autocapitalizationType = .none
    field.spellCheckingType = .no
    field.textContentType = .URL
    field.clearButtonMode = .whileEditing
    field.returnKeyType = .go
    field.addAction(UIAction { [weak self] _ in self?.save() }, for: .editingDidEndOnExit)
  }

  private func configureMessage() {
    message.accessibilityIdentifier = "server-message"
    message.font = .preferredFont(forTextStyle: .footnote)
    message.adjustsFontForContentSizeCategory = true
    message.textColor = .systemRed
    message.numberOfLines = 0
    message.isHidden = true
  }

  /// Stacks the controls in a scroll view, so they stay reachable at the largest text sizes.
  private func layOut(_ views: [UIView]) {
    let stack = UIStackView(arrangedSubviews: views)
    stack.axis = .vertical
    stack.spacing = 16
    stack.translatesAutoresizingMaskIntoConstraints = false

    let scroll = UIScrollView()
    scroll.keyboardDismissMode = .interactive
    scroll.accessibilityIdentifier = "server-scroll"
    scroll.translatesAutoresizingMaskIntoConstraints = false
    scroll.addSubview(stack)
    view.addSubview(scroll)

    let content = scroll.contentLayoutGuide
    let frame = scroll.frameLayoutGuide
    NSLayoutConstraint.activate([
      scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
      scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
      stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -24),
      content.widthAnchor.constraint(equalTo: frame.widthAnchor),
      stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
    ])
  }

  private func cancel() {
    dismiss(animated: true)
  }

  private func useDefault() {
    field.text = form.defaultText
    show(nil)
  }

  private func save() {
    guard saveButton.isEnabled else { return }
    setSubmitting(true)
    show(nil)
    let text = field.text ?? ""
    Task { [weak self, form] in
      let result = await form.submit(text)
      guard let self else { return }
      switch result {
      case .success(let address):
        // The controls stay disabled while the sheet closes, so nothing can be tapped on the
        // way out.
        self.onSaved(address)
      case .failure(let error):
        self.setSubmitting(false)
        self.show(form.message(for: error))
      }
    }
  }

  /// While the server is asked, nothing on the screen can start another change or leave it,
  /// so an answer never arrives after the person has backed out.
  private func setSubmitting(_ submitting: Bool) {
    saveButton.isEnabled = !submitting
    saveButton.configuration?.showsActivityIndicator = submitting
    useDefaultButton.isEnabled = !submitting
    cancelItem.isEnabled = !submitting
    field.isEnabled = !submitting
    (navigationController ?? self).isModalInPresentation = submitting
  }

  private func show(_ text: String?) {
    message.text = text
    message.isHidden = text == nil
    if let text {
      UIAccessibility.post(notification: .announcement, argument: text)
    }
  }
}
