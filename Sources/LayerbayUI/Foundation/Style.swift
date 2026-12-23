import Foundation
import LayerbayDesign
import SwiftUI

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
        guard let rgb = hex.flatMap(RGB.init(hex:)) else { return .app(.accent) }
        let surfaces = [ColorToken.base, .group].compactMap { RGB(hex: scheme == .dark ? $0.dark : $0.light) }
        return Color(rgb.readable(on: surfaces))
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

/// The bundle of the text catalog. A test selects one language here.
enum Texts {
    static let module = Bundle.module
    nonisolated(unsafe) static var bundle = module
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
}
