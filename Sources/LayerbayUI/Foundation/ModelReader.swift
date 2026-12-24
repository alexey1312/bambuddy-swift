#if os(iOS) || os(macOS)
    import BambuddyCore
    import Foundation
    import FoundationModels

    /// Finds the color in a description, for example "the color of the sea", with the language model of the device.
    /// The text stays on the device.
    ///
    /// The model invents a material and a time for a text without them, so only the rules read those.
    public struct ModelReader: SearchReader {
        public init() {}

        public func read(_ text: String) async -> SearchFilter? {
            guard #available(iOS 26, macOS 26, *), SystemLanguageModel.default.isAvailable else { return nil }
            let session = LanguageModelSession(instructions: """
            A person describes the color of a 3D print in English, Russian or Kazakh. \
            Select the nearest color. Select "none" when the text describes no color.
            """)
            let answer = try? await session.respond(to: text, generating: DescribedColor.self).content
            return answer.flatMap { ColorFamily(rawValue: $0.color) }.map { SearchFilter([.color($0)]) }
        }
    }

    @available(iOS 26, macOS 26, *)
    @Generable
    struct DescribedColor {
        @Guide(description: "The nearest color", .anyOf(ColorFamily.allCases.map(\.rawValue) + ["none"]))
        var color: String
    }
#endif
