// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

enum ServerFormError: Error, Equatable {
  case address(ServerAddressError)
  case noAnswer
}

/// What the Server screen does with the text a person types: validates it, asks the server
/// whether it answers, and words what went wrong. It never saves; the coordinator saves an
/// address only once the screen hands it back.
@MainActor
final class ServerForm {
  private let store: ServerStore
  private let checker: ServerChecking

  init(store: ServerStore, checker: ServerChecking) {
    self.store = store
    self.checker = checker
  }

  var currentText: String { store.current.displayText }

  var defaultText: String { ServerAddress.default.displayText }

  func submit(_ text: String) async -> Result<ServerAddress, ServerFormError> {
    let address: ServerAddress
    do {
      address = try ServerAddress(userInput: text)
    } catch {
      return .failure(.address(error))
    }
    return await checker.answers(address) ? .success(address) : .failure(.noAnswer)
  }

  func message(for error: ServerFormError) -> String {
    switch error {
    case .address(.empty), .address(.notAnAddress):
      "Enter a host name, such as play.example.org."
    case .address(.hasMoreThanHost):
      "Enter only the host name, with nothing after it."
    case .address(.insecure):
      "Use https, unless the server is on your own network."
    case .noAnswer:
      "No server answered at that address."
    }
  }
}
