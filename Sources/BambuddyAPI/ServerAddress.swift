import Foundation

/// The base address of a server, from the text that a person enters.
public struct ServerAddress: Equatable, Sendable, Codable {
    public let url: URL

    public init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        if !text.contains("://") {
            guard let host = URLComponents(string: "http://" + text)?.host else { return nil }
            text = (Self.isPrivate(host) ? "http://" : "https://") + text
        }
        guard var parts = URLComponents(string: text),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil
        else { return nil }
        var path = parts.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        if path.hasSuffix("/api/v1") {
            path.removeLast("/api/v1".count)
        }
        parts.scheme = scheme
        parts.path = path
        parts.query = nil
        parts.fragment = nil
        guard let url = parts.url else { return nil }
        self.url = url
    }

    public var text: String {
        url.absoluteString
    }

    /// The name for the interface: the host, and the port if the address has one.
    public var displayName: String {
        guard let host = url.host() else { return text }
        return url.port.map { "\(host):\($0)" } ?? host
    }

    /// The host without its port.
    public var host: String {
        url.host() ?? ""
    }

    /// A title for a server without a name from the user: the name of the device in a network of Tailscale.
    public var shortName: String {
        guard host.lowercased().hasSuffix(".ts.net"), let device = host.split(separator: ".").first else {
            return displayName
        }
        return String(device)
    }

    /// The host is a name that can belong to a network with its own control server.
    public var isName: Bool {
        let host = host.lowercased()
        let isNumber = host.contains(":") || host.allSatisfy { $0.isNumber || $0 == "." }
        return !isNumber && host != "localhost" && !host.hasSuffix(".local")
    }

    /// The traffic to this address is readable on the way: it is public and has no encryption.
    public var isExposed: Bool {
        url.scheme == "http" && !Self.isPrivate(url.host() ?? "")
    }

    /// The server is a device in a network of Tailscale.
    public var isTailnet: Bool {
        Self.isTailnet(url.host() ?? "")
    }

    /// The names of Tailscale, and the numbers 100.64.0.0/10 and fd7a:115c:a1e0::/48.
    public static func isTailnet(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host.hasSuffix(".ts.net") || host.hasPrefix("fd7a:115c:a1e0:") {
            return true
        }
        let numbers = host.split(separator: ".", omittingEmptySubsequences: false).map { UInt8($0) }
        guard numbers.count == 4, numbers.allSatisfy({ $0 != nil }), numbers[0] == 100, let second = numbers[1] else {
            return false
        }
        return (64 ... 127).contains(second)
    }

    /// A name or a number that exists only in a home network, on this machine or in a private overlay network.
    public static func isPrivate(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".lan") || host.hasSuffix(".home.arpa") {
            return true
        }
        if host.contains(":") {
            return host == "::1" || host.hasPrefix("fe80:") || host.hasPrefix("fc") || host.hasPrefix("fd")
        }
        let numbers = host.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard numbers.count == 4, let first = numbers[0], let second = numbers[1],
              numbers.allSatisfy({ $0.map { (0 ... 255).contains($0) } ?? false })
        else {
            // A name without a dot is a machine in the local network.
            return !host.contains(".")
        }
        return switch first {
        case 10, 127: true
        case 192: second == 168
        case 172: (16 ... 31).contains(second)
        case 169: second == 254
        case 100: (64 ... 127).contains(second)
        default: false
        }
    }
}
