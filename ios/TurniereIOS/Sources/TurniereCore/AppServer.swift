import CryptoKit
import Foundation

/// A backend is an HTTPS origin. A test host never inherits another server's session.
public struct AppServer: Hashable, Sendable {
    public static let production = AppServer(apiURL: APIClient.productionURL)
    public static let beta = AppServer(apiURL: URL(string: "https://beta.api.turnie.re")!)

    public let apiURL: URL

    private init(apiURL: URL) { self.apiURL = apiURL }

    public init?(address: String) {
        let input = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.contains(where: \.isWhitespace), !input.contains("\\"),
              var parts = URLComponents(string: input),
              parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.path.isEmpty || parts.path == "/",
              (1...65535).contains(parts.port ?? 443) else { return nil }
        parts.scheme = "https"
        parts.host = host.lowercased()
        parts.path = ""
        if parts.port == 443 { parts.port = nil }
        guard let url = parts.url else { return nil }
        apiURL = url
    }

    public static func selected(allowTesting: Bool, savedAddress: String) -> Self {
        guard allowTesting, let saved = Self(address: savedAddress) else { return .production }
        return saved
    }

    public var webURL: URL? {
        switch self {
        case .production: URL(string: "https://turnie.re")
        case .beta: URL(string: "https://beta.turnie.re")
        default: nil
        }
    }

    public var label: String {
        switch self {
        case .production: L10n.text("account.production")
        case .beta: L10n.text("account.beta")
        default: L10n.format("server.custom", apiURL.absoluteString)
        }
    }

    // Keep existing accounts and favorites from both previous TestFlight builds.
    public var storageKey: String {
        if self == .production { return "production" }
        if self == .beta { return "beta" }
        return SHA256.hash(data: Data(apiURL.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public var libraryFilename: String {
        self == .production ? "library.json" : "\(storageKey)-library.json"
    }
}
