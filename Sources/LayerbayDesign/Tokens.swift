import Foundation

/// The name of the product. A new name needs a change only here and in the app projects.
public enum Product {
    public static let name = "Layerbay"
    public static let serverPage = URL(string: "https://github.com/maziggy/bambuddy")
    /// The page opens after the app is in the App Store.
    public static let reviewPage = URL(string: "https://apps.apple.com/app/id6851534892?action=write-review")
    /// The licences of the libraries in the app.
    public static let licences = URL(string: "https://github.com/alexey1312/bambuddy-swift/blob/main/NOTICE")
    public static let privacyPolicy = URL(string: "https://github.com/alexey1312/bambuddy-swift/blob/main/PRIVACY.md")
}

public struct RGB: Equatable, Sendable {
    public let red, green, blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Reads six hexadecimal digits.
    public init?(hex: String) {
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        self.init(
            red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
        )
    }

    public var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// The contrast ratio of WCAG 2.2, from 1 to 21.
    public func contrast(with other: RGB) -> Double {
        let values = [luminance, other.luminance].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }

    public func mixed(with other: RGB, part: Double) -> RGB {
        RGB(
            red: red + (other.red - red) * part, green: green + (other.green - green) * part,
            blue: blue + (other.blue - blue) * part,
        )
    }

    /// The color of a filament as an accent: it moves to black or white until the contrast is sufficient.
    public func readable(on surfaces: [RGB], ratio: Double = 4.5) -> RGB {
        let isDark = (surfaces.first?.luminance ?? 1) < 0.5
        let target = isDark ? RGB(red: 1, green: 1, blue: 1) : RGB(red: 0, green: 0, blue: 0)
        for step in 0 ... 50 {
            let color = mixed(with: target, part: Double(step) * 0.02)
            if surfaces.allSatisfy({ color.contrast(with: $0) >= ratio }) {
                return color
            }
        }
        return target
    }
}

/// The roles of color. The asset catalog of the interface has a color with the same name for each role.
public enum ColorToken: String, CaseIterable, Sendable {
    case base, group, well, text, muted, divider
    case accent, tint, warning, warningTint, danger, dangerTint
    case primary, onPrimary

    public var light: String {
        switch self {
        case .base: "FFFFFF"
        case .group: "F2F3F5"
        case .well: "E9ECEF"
        case .text: "171B20"
        case .muted: "545E68"
        case .divider: "D9DEE2"
        case .accent: "006C61"
        case .tint: "D9F3EB"
        case .warning: "8A4800"
        case .warningTint: "FFF0D6"
        case .danger: "B62430"
        case .dangerTint: "FFE9E9"
        case .primary: "192126"
        case .onPrimary: "FFFFFF"
        }
    }

    public var dark: String {
        switch self {
        case .base: "1B1E22"
        case .group: "0D0F12"
        case .well: "2A2F35"
        case .text: "F6F8F9"
        case .muted: "B5BEC7"
        case .divider: "383F46"
        case .accent: "71E2C7"
        case .tint: "113D35"
        case .warning: "FFD08A"
        case .warningTint: "462E15"
        case .danger: "FF9B9F"
        case .dangerTint: "49262D"
        case .primary: "EDF4F5"
        case .onPrimary: "13191C"
        }
    }
}

public enum Space {
    public static let hair = 2.0
    public static let tiny = 4.0
    public static let small = 8.0
    public static let medium = 12.0
    public static let regular = 16.0
    public static let large = 20.0
    public static let huge = 24.0
    public static let section = 32.0
}

public enum Radius {
    public static let small = 8.0
    public static let medium = 12.0
    public static let large = 16.0
    public static let card = 20.0
    public static let section = 32.0
}

/// Durations in seconds.
public enum Motion {
    public static let press = 0.15
    public static let change = 0.2
    public static let layer = 0.26
    public static let roll = 0.45
    public static let grow = 0.9
    public static let sweep = 1.3
    public static let breath = 3.6
    public static let turn = 7.0
}

/// The smallest height of a control: 48 satisfies Android and is more than the 44 of iOS.
public enum Target {
    public static let height = 48.0
}
