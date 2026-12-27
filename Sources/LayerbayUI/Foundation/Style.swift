import BambuddyCore
import Foundation
import LayerbayDesign
import Observation
import SwiftUI
#if os(Android)
    import SkipFuse
#endif

public extension Color {
    static func app(_ token: ColorToken) -> Color {
        #if os(watchOS)
            // The watch is always dark, but its color assets use the light value.
            Color(RGB(hex: token.dark) ?? RGB(red: 1, green: 1, blue: 1))
        #else
            Color(token.rawValue, bundle: .module)
        #endif
    }

    init(_ rgb: RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    /// The color of a filament without a change. Gray when the server does not know it.
    init(filament hex: String?) {
        self.init(hex.flatMap(RGB.init(hex:)) ?? RGB(red: 0.6, green: 0.63, blue: 0.66))
    }

    /// The color of a filament as text on the surfaces of the app. It always has a contrast of 4.5:1.
    static func ink(filament hex: String?, in scheme: ColorScheme) -> Color {
        readable(hex, in: scheme, ratio: 4.5)
    }

    /// The color of a filament as a bar or a shape. A contrast of 3:1 is enough, so more colors stay as they are.
    static func mark(filament hex: String?, in scheme: ColorScheme) -> Color {
        readable(hex, in: scheme, ratio: 3)
    }

    private static func readable(_ hex: String?, in scheme: ColorScheme, ratio: Double) -> Color {
        guard let rgb = hex.flatMap(RGB.init(hex:)) else { return .app(.accent) }
        let surfaces = [ColorToken.base, .group].compactMap { RGB(hex: scheme == .dark ? $0.dark : $0.light) }
        return Color(rgb.readable(on: surfaces, ratio: ratio))
    }
}

/// The text styles of the app. Each one follows the text size of the system.
public enum TextRole: Sendable {
    case screen, heading, value, label, body, detail, small

    var font: Font {
        switch self {
        case .screen: .system(.largeTitle, weight: .bold)
        case .heading: .system(.title3, weight: .semibold)
        case .value: .system(.title2, weight: .semibold)
        case .label: .system(.body, weight: .semibold)
        case .body: .system(.body)
        case .detail: .system(.subheadline)
        case .small: .system(.footnote)
        }
    }
}

public extension View {
    func role(_ role: TextRole, _ color: ColorToken = .text) -> some View {
        font(role.font).foregroundStyle(Color.app(color))
    }

    func role(_ role: TextRole, ink: Color) -> some View {
        font(role.font).foregroundStyle(ink)
    }

    /// Digits with the same width, so a value that changes does not move its neighbors.
    func steadyDigits() -> some View {
        #if os(Android)
            self
        #else
            monospacedDigit()
        #endif
    }

    /// A card on the group background.
    func card(padding: Double = Space.regular) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.app(.base))
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
    }
}

/// The language of the interface. Each text reads it, so a view that has a text follows a change.
@Observable
final class TextSource: @unchecked Sendable {
    var bundle: Bundle
    var locale: Locale
    /// The person did not select a language in the app.
    var isSystem = true

    init(bundle: Bundle, locale: Locale) {
        self.bundle = bundle
        self.locale = locale
    }
}

enum Texts {
    static let module = Bundle.module
    static let source = TextSource(bundle: module, locale: .current)
    @MainActor static var language = Language.system

    static var bundle: Bundle {
        source.bundle
    }

    /// The key "en" has the code of the language as its text.
    static var isEnglish: Bool {
        L("en") == "en"
    }

    static var locale: Locale {
        #if os(Android)
            // Android selects the texts in the language of the app, but `Locale.current` is the one of the device.
            // The texts know their own language.
            if source.isSystem { return locale(L("en")) }
        #endif
        return source.locale
    }

    /// The region of the device stays: it decides about the form of dates and numbers.
    private static func locale(_ language: String) -> Locale {
        Locale(identifier: language + (Locale.current.region.map { "_" + $0.identifier } ?? ""))
    }

    @MainActor static func select(_ language: Language) {
        guard language != Self.language else { return }
        Self.language = language
        // Android has an index of files and not of folders, so look for the file with the texts.
        guard language != .system, let file = module.url(
            forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language.rawValue,
        ), let bundle = Bundle(url: file.deletingLastPathComponent())
        else {
            source.bundle = module
            source.locale = .current
            source.isSystem = true
            return
        }
        source.bundle = bundle
        source.locale = locale(language.rawValue)
        source.isSystem = false
    }
}

public extension View {
    /// Uses this language for all texts, dates and numbers of the app.
    func language(_ language: Language) -> some View {
        Texts.select(language)
        return environment(\.locale, Texts.locale)
    }
}

// swiftlint:disable identifier_name

/// A text of the catalog. `%1` and `%2` take the values in their order.
public func L(_ key: String, _ values: String...) -> String {
    var text = Texts.bundle.localizedString(forKey: key, value: key, table: nil)
    for (index, value) in values.enumerated() {
        text = text.replacingOccurrences(of: "%\(index + 1)", with: value)
    }
    return text
}

public extension View {
    /// A screen reader reads the parts together. Skip does not have this function, so Android reads each part.
    func spokenAsOne() -> some View {
        #if os(Android)
            self
        #else
            accessibilityElement(children: .combine)
        #endif
    }

    /// The visible name of a control that has the same name for VoiceOver.
    /// TalkBack does not get the name of the control from Skip, so it reads this text.
    func nameOfControl() -> some View {
        #if os(Android)
            self
        #else
            accessibilityHidden(true)
        #endif
    }

    /// What a control does. Skip does not have this function.
    internal func spokenHint(_ text: String) -> some View {
        #if os(Android)
            self
        #else
            accessibilityHint(Text(text))
        #endif
    }
}
