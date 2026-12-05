// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import HotwireNative

/// Puts the navigation rules in force for a server: the bundled file at once, then the rules
/// the server serves once they arrive. A failed fetch leaves the bundled rules, and each load
/// cancels the one before it, so an answer for a server the person has left never applies.
/// The library's own `.server` source is never used, because it keeps a copy on disk that would
/// outlive the server it came from (mobile/docs/navigation.md, "The rules file").
@MainActor
final class NavigationRules {
  typealias SetSources = @MainActor ([PathConfiguration.Source]) -> Void

  private let bundled: URL
  private let fetcher: ServedRulesFetching
  private let setSources: SetSources
  private var loading: Task<Void, Never>?

  init(
    bundled: URL, fetcher: ServedRulesFetching,
    setSources: @escaping SetSources = { Hotwire.loadPathConfiguration(from: $0) }
  ) {
    self.bundled = bundled
    self.fetcher = fetcher
    self.setSources = setSources
  }

  /// Resets the rules to the bundled ones, then fetches `address`'s without waiting. The
  /// returned task ends when the fetch has been applied or dropped.
  @discardableResult
  func load(for address: ServerAddress) -> Task<Void, Never> {
    setSources([.file(bundled)])
    loading?.cancel()
    let task = Task { [bundled, fetcher, setSources] in
      let served = await fetcher.rules(for: address)
      // This task runs on the main actor and nothing suspends between this check and the call,
      // so a newer load cannot slip in between them.
      guard !Task.isCancelled, let served else { return }
      setSources([.file(bundled), .data(served)])
    }
    loading = task
    return task
  }
}
