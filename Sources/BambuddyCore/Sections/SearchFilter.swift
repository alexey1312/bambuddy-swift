import BambuddyAPI
import Foundation

/// A group of similar colors. A person says "blue", and the server has the value of the filament.
public enum ColorFamily: String, Codable, Sendable, CaseIterable {
    case red, orange, yellow, green, teal, blue, purple, pink, brown, black, white, gray

    /// The family of a color in the form "22B69E".
    public init?(hex: String) {
        guard let color = Self.read(hex) else { return nil }
        self = color.family
    }

    /// Teal is also green or blue: each person draws the border in a different place.
    func matches(_ hex: String) -> Bool {
        guard let color = Self.read(hex) else { return false }
        return self == color.family || (color.family == .teal && self == (color.hue < 175 ? .green : .blue))
    }

    private static func read(_ hex: String) -> (family: ColorFamily, hue: Double)? {
        guard hex.count >= 6, let value = Int(hex.prefix(6), radix: 16) else { return nil }
        let red = Double(value >> 16) / 255, green = Double(value >> 8 & 0xFF) / 255, blue = Double(value & 0xFF) / 255
        let top = max(red, green, blue), range = top - min(red, green, blue)
        guard top > 0.2 else { return (.black, 0) }
        guard range / top > 0.16 else { return (top > 0.85 ? .white : .gray, 0) }
        let part = switch top {
        case red: (green - blue) / range
        case green: 2 + (blue - red) / range
        default: 4 + (red - green) / range
        }
        let hue = (part * 60 + 360).truncatingRemainder(dividingBy: 360)
        let family: ColorFamily = switch hue {
        case ..<14, 345...: .red
        case ..<42: top < 0.65 ? .brown : .orange
        case ..<68: .yellow
        case ..<158: .green
        case ..<192: .teal
        case ..<256: .blue
        case ..<292: .purple
        default: .pink
        }
        return (family, hue)
    }
}

/// One part of a search. The screen shows each part, and the person can remove it.
public enum SearchCondition: Codable, Equatable, Hashable, Sendable {
    case material(String)
    case color(ColorFamily)
    case shorter(minutes: Int)
    case longer(minutes: Int)
    case result(ArchivedPrint.Result)
    case favorite
    /// The last days, with today.
    case days(Int)
    case word(String)
}

/// What a person wants to find, for example "blue PETG parts under two hours".
public struct SearchFilter: Codable, Equatable, Sendable {
    public var conditions: [SearchCondition]

    public init(_ conditions: [SearchCondition] = []) {
        self.conditions = conditions
    }

    /// Without a real condition, the search of the server is better.
    public var isUseful: Bool {
        conditions.contains { if case .word = $0 { false } else { true } }
    }

    /// The words that the rules do not know: a part of a name, or an unusual wording.
    public var words: [String] {
        conditions.compactMap { if case let .word(word) = $0 { word } else { nil } }
    }

    public func matches(_ print: ArchivedPrint, now: Date, calendar: Calendar = .current) -> Bool {
        conditions.allSatisfy { condition in
            switch condition {
            case let .material(name):
                return Self.parts(print.material ?? "").contains(name)
            case let .color(family):
                return print.color.map(family.matches) ?? false
            case let .shorter(minutes): return print.seconds.map { $0 <= minutes * 60 } ?? false
            case let .longer(minutes): return print.seconds.map { $0 >= minutes * 60 } ?? false
            case let .result(result): return print.result == result
            case .favorite: return print.isFavorite
            case let .days(count):
                let today = calendar.startOfDay(for: now)
                guard let date = print.completedAt,
                      let first = calendar.date(byAdding: .day, value: 1 - count, to: today) else { return false }
                return date >= first
            case let .word(word): return SearchText.clean(print.name).contains(Self.stem(word))
            }
        }
    }

    private static func parts(_ material: String) -> [String] {
        material.uppercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// The ending of a word changes with its place in a sentence.
    private static func stem(_ word: String) -> String {
        String(word.dropLast(word.count > 5 ? 2 : word.count > 3 ? 1 : 0))
    }

    /// Adds the conditions of the language model. The rules win, because they do not guess.
    func adding(_ other: SearchFilter) -> SearchFilter {
        func kind(_ condition: SearchCondition) -> String {
            switch condition {
            case .material: "material"
            case .color: "color"
            case .shorter, .longer: "time"
            case .result: "result"
            case .favorite: "favorite"
            case .days: "days"
            case .word: "word"
            }
        }
        let known = Set(conditions.map(kind))
        let new = other.conditions.filter { !known.contains(kind($0)) && kind($0) != "word" }
        guard !new.isEmpty else { return self }
        // The model understood the wording, so only its own words are a part of a name.
        return SearchFilter(conditions.filter { kind($0) != "word" } + new + other.words.map(SearchCondition.word))
    }
}

/// Understands an unusual wording. The device does it, and no text leaves the device.
public protocol SearchReader: Sendable {
    /// nil when the model is not available or does not understand the text.
    func read(_ text: String) async -> SearchFilter?
}
