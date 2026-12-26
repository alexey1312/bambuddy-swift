import BambuddyAPI
import Foundation

/// The QR code of an Apple TV: where it listens, and the key for the data.
public struct PairingOffer: Equatable, Sendable {
    public let host: String
    public let port: UInt16
    /// The public key of the Apple TV for this code only.
    public let key: Data

    public init(host: String, port: UInt16, key: Data) {
        self.host = host
        self.port = port
        self.key = key
    }

    public var url: URL? {
        var parts = URLComponents()
        parts.scheme = PrinterLink.scheme
        parts.host = "tv"
        parts.queryItems = [
            URLQueryItem(name: "h", value: host), URLQueryItem(name: "p", value: String(port)),
            URLQueryItem(name: "k", value: key.map { String(format: "%02x", $0) }.joined()),
        ]
        return parts.url
    }

    /// nil for a link that is not from an Apple TV in the home network.
    public init?(_ url: URL) {
        guard url.scheme == PrinterLink.scheme, url.host() == "tv",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        func value(_ name: String) -> String {
            items.first { $0.name == name }?.value ?? ""
        }
        let host = value("h")
        let numbers = host.split(separator: ".", omittingEmptySubsequences: false)
        guard numbers.count == 4, numbers.allSatisfy({ UInt8($0) != nil }), ServerAddress.isPrivate(host),
              let port = UInt16(value("p")), port > 0
        else { return nil }
        let text = Array(value("k").utf8)
        guard text.count == 64 else { return nil }
        let bytes = stride(from: 0, to: 64, by: 2).compactMap {
            UInt8(String(decoding: text[$0 ..< $0 + 2], as: UTF8.self), radix: 16)
        }
        guard bytes.count == 32 else { return nil }
        self.init(host: host, port: port, key: Data(bytes))
    }

    /// The number that the person compares on the two screens.
    public var number: String {
        let value = key.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) } % 1_000_000
        let digits = String(value)
        let text = String(repeating: "0", count: 6 - digits.count) + digits
        return "\(text.prefix(3)) \(text.suffix(3))"
    }
}

/// What the Apple TV says about the sign-in that it got.
public enum PairingAnswer: String, Codable, Sendable {
    case accepted
    /// The Apple TV does not reach the server with this address.
    case unreachable
    /// The server refused the sign-in.
    case refused
    /// The Apple TV gave no answer to the phone.
    case noAnswer
    /// The phone has no permission for the local network. Only the phone itself says this.
    case notAllowed
}

public enum PairingEvent: Equatable, Sendable {
    case offer(PairingOffer)
    /// The Apple TV has no address in a home network now.
    case noNetwork
    /// A phone sent its sign-in, and the Apple TV asks the server.
    case checking
    case failed(PairingAnswer)
    case signedIn(SavedSession)
}

/// The side of the Apple TV. The end of the stream stops it.
public protocol PairingHost: Sendable {
    func listen(check: @escaping @Sendable (SavedSession) async -> PairingAnswer) -> AsyncStream<PairingEvent>
}

/// The side of the phone.
public protocol PairingSender: Sendable {
    func send(_ session: SavedSession, to offer: PairingOffer) async -> PairingAnswer
}
