import Foundation
import LayerbayDesign
import Testing

@Suite("Design tokens")
struct DesignTests {
    private static let pairs: [(ColorToken, ColorToken)] = [
        (.text, .base), (.text, .group), (.text, .well), (.muted, .base), (.muted, .group), (.muted, .well),
        (.accent, .base), (.accent, .group), (.accent, .tint), (.text, .tint),
        (.warning, .base), (.warning, .group), (.warning, .warningTint), (.text, .warningTint),
        (.danger, .base), (.danger, .group), (.danger, .dangerTint), (.onPrimary, .primary),
    ]

    @Test("Each text has a contrast of 4.5:1 in the light and the dark theme", arguments: pairs)
    func contrast(text: ColorToken, surface: ColorToken) throws {
        #expect(try #require(RGB(hex: text.light)).contrast(with: #require(RGB(hex: surface.light))) >= 4.5)
        #expect(try #require(RGB(hex: text.dark)).contrast(with: #require(RGB(hex: surface.dark))) >= 4.5)
    }

    @Test("Each filament color becomes a readable accent", arguments: [
        "FCFBF7", "24282D", "F3CA45", "22B69E", "FFFFFF", "000000", "FF853D",
    ])
    func filament(hex: String) throws {
        let color = try #require(RGB(hex: hex))
        for surface in [ColorToken.base.light, ColorToken.base.dark].compactMap(RGB.init(hex:)) {
            #expect(color.readable(on: [surface]).contrast(with: surface) >= 4.5)
        }
    }

    /// The catalog is a product of the tokens. `UPDATE_COLORS=1 swift test --filter catalog` writes it again.
    @Test("The asset catalog has the same colors as the tokens", arguments: ColorToken.allCases)
    func catalog(token: ColorToken) throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..").standardized
        let folder = root.appending(path: "Sources/LayerbayUI/Resources/Module.xcassets/\(token.rawValue).colorset")
        let file = folder.appending(path: "Contents.json")
        let expected = Self.contents(token)
        if ProcessInfo.processInfo.environment["UPDATE_COLORS"] == "1" {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(expected.utf8).write(to: file)
        }
        #expect(try String(contentsOf: file, encoding: .utf8) == expected)
    }

    @Test("The Android bars and sheets have the same colors as the tokens", arguments: ColorToken.allCases)
    func androidTheme(token: ColorToken) throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..").standardized
        let file = root.appending(path: "Android/app/src/main/kotlin/Theme.kt")
        let text = try String(contentsOf: file, encoding: .utf8)
        guard let line = text.split(separator: "\n").first(where: { $0.contains("val \(token.rawValue) = ") }) else {
            // The theme does not use each token.
            #expect([.warning, .warningTint, .primary, .onPrimary].contains(token))
            return
        }
        #expect(line.contains("if (isDark) 0xFF\(token.dark) else 0xFF\(token.light)"))
    }

    private static func contents(_ token: ColorToken) -> String {
        func color(_ hex: String, _ appearance: String) -> String {
            let parts = [0, 2, 4].map { start in
                let from = hex.index(hex.startIndex, offsetBy: start)
                return "0x" + hex[from ..< hex.index(from, offsetBy: 2)]
            }
            return """
                {
                  \(appearance)"color" : {
                    "color-space" : "srgb",
                    "components" : {
                      "alpha" : "1.000", "blue" : "\(parts[2])", "green" : "\(parts[1])", "red" : "\(parts[0])"
                    }
                  },
                  "idiom" : "universal"
                }
            """
        }
        let dark = #""appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],"# + "\n      "
        return """
        {
          "colors" : [
        \(color(token.light, "")),
        \(color(token.dark, dark))
          ],
          "info" : { "author" : "xcode", "version" : 1 }
        }

        """
    }
}
