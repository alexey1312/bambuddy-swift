import Foundation

/// Decoding that accepts missing fields, nulls and unknown types: one server release must not break the app.
struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? {
        nil
    }

    init(_ name: String) {
        stringValue = name
    }

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue _: Int) {
        nil
    }
}

struct LenientContainer {
    let container: KeyedDecodingContainer<AnyKey>

    init(_ decoder: any Decoder) throws {
        container = try decoder.container(keyedBy: AnyKey.self)
    }

    func string(_ name: String) -> String? {
        let text = try? container.decodeIfPresent(String.self, forKey: AnyKey(name))
        return text.flatMap { $0.isEmpty ? nil : $0 }
    }

    func double(_ name: String) -> Double? {
        if let number = try? container.decodeIfPresent(Double.self, forKey: AnyKey(name)) {
            return number
        }
        return string(name).flatMap(Double.init)
    }

    func int(_ name: String) -> Int? {
        double(name).flatMap { Int(exactly: $0.rounded()) }
    }

    func bool(_ name: String) -> Bool? {
        try? container.decodeIfPresent(Bool.self, forKey: AnyKey(name))
    }

    /// The server writes UTC times, some without a zone.
    func date(_ name: String) -> Date? {
        string(name).flatMap(ServerDate.parse)
    }

    func value<Value: Decodable>(_ name: String, _ type: Value.Type) -> Value? {
        try? container.decodeIfPresent(type, forKey: AnyKey(name))
    }

    func list<Value: Decodable>(_ name: String, _: Value.Type) -> [Value] {
        value(name, LenientList<Value>.self)?.items ?? []
    }

    /// An identifier has no default. An element without it is dropped from its list.
    func id(_ name: String = "id") throws -> Int {
        guard let id = int(name) else {
            throw DecodingError.valueNotFound(Int.self, .init(codingPath: container.codingPath, debugDescription: name))
        }
        return id
    }
}

/// Drops the elements that do not decode and keeps the others.
struct LenientList<Element: Decodable>: Decodable {
    private struct Slot: Decodable {
        let element: Element?

        init(from decoder: any Decoder) throws {
            element = try? Element(from: decoder)
        }
    }

    let items: [Element]

    init(from decoder: any Decoder) throws {
        items = try decoder.singleValueContainer().decode([Slot].self).compactMap(\.element)
    }
}

extension LenientList: Sendable where Element: Sendable {}

enum ServerDate {
    static func parse(_ text: String) -> Date? {
        var text = text.replacingOccurrences(of: " ", with: "T")
        // Remove the fraction of a second: it has three or six digits.
        if let dot = text.firstIndex(of: ".") {
            let end = text[dot...].dropFirst().firstIndex { !$0.isNumber } ?? text.endIndex
            text.removeSubrange(dot ..< end)
        }
        let time = text.split(separator: "T").last ?? ""
        if !text.hasSuffix("Z"), !time.contains("+"), !time.contains("-") {
            text += "Z"
        }
        return try? Date(text, strategy: .iso8601)
    }
}
