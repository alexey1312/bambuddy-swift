import Foundation

/// The number of an NFC tag: capital letters and digits without separators.
public struct SpoolTag: Codable, Hashable, Sendable {
    public var number: String

    /// nil when the text is no number of a tag. Readers write the same number as `04:a1:b2` or `04A1B2`.
    public init?(_ text: String) {
        let number = text.uppercased().filter { !":- ".contains($0) }
        guard number.count >= 8, number.count <= 32, number.count.isMultiple(of: 2),
              number.allSatisfy({ $0.isASCII && $0.isHexDigit }), number.contains(where: { $0 != "0" })
        else { return nil }
        self.number = number
    }

    public init?(bytes: Data) {
        self.init(bytes.map { byte in
            let text = String(byte, radix: 16)
            return text.count == 1 ? "0" + text : text
        }.joined())
    }

    /// A printer reports 16 characters for an original spool. A phone reads only the first 8.
    public func isTag(of spool: Spool) -> Bool {
        guard let other = spool.tag else { return false }
        return other == self || (number.count == 8 && other.number.count == 16 && other.number.hasPrefix(number))
    }
}

/// The QR code on a label of the server.
public struct SpoolLabel: Codable, Equatable, Sendable {
    public var spool: Int
    public var host: String

    /// nil when the code is not from a label.
    public init?(_ text: String) {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty, parts.path.hasSuffix("/inventory"),
              let spool = parts.queryItems?.first(where: { $0.name == "spool" })?.value.flatMap({ Int($0) }), spool > 0
        else { return nil }
        self.spool = spool
        self.host = host.lowercased()
    }
}

/// What the server did with a tag.
public enum TagLink: Equatable, Sendable {
    case linked(Spool)
    /// A different spool has this tag.
    case taken(by: Int)
}

private struct TagPayload: Encodable {
    let tag: SpoolTag
    let source: Int?

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        try fields.encode(tag.number, forKey: AnyKey("tag_uid"))
        if let source {
            try fields.encode(true, forKey: AnyKey("move"))
            try fields.encode(source, forKey: AnyKey("source_spool_id"))
        }
    }
}

public extension BambuddyClient {
    /// Saves the tag for the spool. With `source`, the server takes the tag from this spool.
    /// The server does not move a tag to a spool that has one.
    func link(_ tag: SpoolTag, to spool: Int, from source: Int? = nil) async throws -> TagLink {
        do {
            return try await .linked(decode(Spool.self, from: call(
                "PATCH", "inventory/spools/\(spool)/link-tag", body: TagPayload(tag: tag, source: source),
            )))
        } catch let error as APIError {
            // The list of the spools knows the owner of the tag.
            guard case .rejected(409, _) = error, source == nil,
                  let owner = try await spools().first(where: { $0.tag == tag && $0.id != spool }) else { throw error }
            return .taken(by: owner.id)
        }
    }
}
