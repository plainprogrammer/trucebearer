// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import UIKit

extension UIButton {
  /// A button whose VoiceOver label is its title, with an identifier for the UI tests.
  static func titled(
    _ title: String, identifier: String, style configuration: UIButton.Configuration,
    action: @escaping () -> Void
  ) -> UIButton {
    var configuration = configuration
    configuration.title = title
    let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
    button.accessibilityIdentifier = identifier
    button.accessibilityLabel = title
    return button
  }
}
