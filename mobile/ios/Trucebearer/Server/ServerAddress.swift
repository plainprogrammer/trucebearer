// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

enum ServerAddressError: Error, Equatable {
  case empty
  case notAnAddress
  case hasMoreThanHost
  case insecure
}

/// The server a person points the app at: a scheme, a host and an optional port, nothing else.
///
/// A bare input gets `https`. Plain `http` is kept only for a host on the local network,
/// so a person can reach a development server without the app ever sending traffic in clear
/// over the internet.
struct ServerAddress: Equatable {
  static let `default` = ServerAddress(scheme: "https", host: "play.trucebearer.app", port: nil)

  /// `https://host` or `https://host:port`: lowercase host, no trailing slash, and no port
  /// that is the scheme's default.
  let origin: String

  private let scheme: String
  private let host: String

  init(userInput: String) throws(ServerAddressError) {
    let trimmed = userInput.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { throw .empty }
    guard !trimmed.contains(where: \.isWhitespace) else { throw .notAnAddress }

    let text = trimmed.contains("://") ? trimmed : "https://" + trimmed
    guard let components = URLComponents(string: text) else { throw .notAnAddress }

    guard let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https"
    else { throw .notAnAddress }
    guard let rawHost = components.host, !rawHost.isEmpty else { throw .notAnAddress }

    var port: Int?
    if let given = components.port {
      guard (1...65535).contains(given) else { throw .notAnAddress }
      port = given
    }

    guard components.user == nil, components.password == nil,
      components.path.isEmpty || components.path == "/",
      components.query == nil, components.fragment == nil
    else { throw .hasMoreThanHost }

    guard let host = Self.normalizedHost(rawHost) else { throw .notAnAddress }
    if scheme == "http", !Self.isLocalNetwork(host: host) { throw .insecure }

    let defaultPort = scheme == "https" ? 443 : 80
    self.init(scheme: scheme, host: host, port: port == defaultPort ? nil : port)
  }

  /// Succeeds only for text that is exactly an `origin` this type produces.
  init?(stored: String) {
    guard let address = try? ServerAddress(userInput: stored), address.origin == stored
    else { return nil }
    self = address
  }

  private init(scheme: String, host: String, port: Int?) {
    self.scheme = scheme
    self.host = host
    let hostText = host.contains(":") ? "[\(host)]" : host
    origin = "\(scheme)://\(hostText)" + (port.map { ":\($0)" } ?? "")
  }

  var startURL: URL { url(path: "/") }

  /// The web app resolves this to Account or Sign in (mobile/docs/navigation.md, "The Account button").
  var accountURL: URL { url(path: "/account") }

  /// The page the web app sends a signed-out visitor to. The shell names the path to recognise a
  /// sheet's redirect to it (`SheetRedirect`), and does not rely on it: if a web release moves
  /// Sign in, the redirect no longer matches and the library's own handling applies
  /// (mobile/docs/navigation.md, "Sheets").
  var signInURL: URL { url(path: "/sign-in") }

  var healthURL: URL { url(path: "/up") }

  var pathConfigurationURL: URL { url(path: "/native/path-configuration/v1.json") }

  var displayText: String {
    scheme == "https" ? String(origin.dropFirst("https://".count)) : origin
  }

  var isLocalNetwork: Bool { Self.isLocalNetwork(host: host) }

  private func url(path: String) -> URL {
    // The origin was built from a validated host, so it always forms a URL.
    URL(string: origin + path)!
  }

  /// Lowercases the host, drops IPv6 brackets, and refuses characters a host never holds.
  private static func normalizedHost(_ raw: String) -> String? {
    var host = raw.lowercased()
    if host.hasPrefix("[") && host.hasSuffix("]") {
      host = String(host.dropFirst().dropLast())
    }
    guard !host.isEmpty else { return nil }
    if host.contains(":") {
      let allowed = Set("0123456789abcdef:.")
      return host.allSatisfy { allowed.contains($0) } ? host : nil
    }
    let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-.")
    guard host.allSatisfy({ allowed.contains($0) }) else { return nil }
    guard !host.hasPrefix("."), !host.hasSuffix("."), !host.contains("..") else { return nil }
    return host
  }

  private static func isLocalNetwork(host: String) -> Bool {
    if host == "localhost" || host.hasSuffix(".local") || host == "::1" { return true }
    let parts = host.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 4 else { return false }
    // A leading zero makes many resolvers read the octet as octal, so such a host may not be
    // the address it looks like. Only canonical decimal counts as local.
    guard parts.allSatisfy({ $0 == "0" || !$0.hasPrefix("0") }) else { return false }
    let octets = parts.compactMap { UInt8($0) }
    guard octets.count == 4 else { return false }
    switch (octets[0], octets[1]) {
    case (127, _), (10, _), (192, 168), (169, 254): return true
    case (172, 16...31): return true
    default: return false
    }
  }
}
