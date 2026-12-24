#if os(iOS) || os(macOS)
    import BambuddyCore
    import Foundation
    import FoundationModels

    /// Understands a search with the language model of the device. The text stays on the device.
    public struct ModelReader: SearchReader {
        public init() {}

        public func read(_ text: String) async -> SearchFilter? {
            guard #available(iOS 26, macOS 26, *), SystemLanguageModel.default.isAvailable else { return nil }
            let session = LanguageModelSession(instructions: """
            You read a search in the history of a 3D printer. The search can be in English, Russian or Kazakh. \
            Fill only the values that the person asks for. Do not guess a value.
            """)
            guard let request = try? await session.respond(to: text, generating: SearchRequest.self).content else {
                return nil
            }
            return request.filter
        }
    }

    @available(iOS 26, macOS 26, *)
    @Generable
    struct SearchRequest {
        @Guide(description: "The plastic, only if the person names it", .anyOf([
            "PLA", "PETG", "ABS", "ASA", "TPU", "PC", "PA", "PVA", "none",
        ]))
        var material: String
        @Guide(description: "The color, only if the person names or describes it", .anyOf(
            ColorFamily.allCases.map(\.rawValue) + ["none"],
        ))
        var color: String
        @Guide(description: "The longest print time in minutes. 0 if the person gives none", .range(0 ... 10000))
        var longestMinutes: Int
        @Guide(description: "The shortest print time in minutes. 0 if the person gives none", .range(0 ... 10000))
        var shortestMinutes: Int

        var filter: SearchFilter? {
            var conditions: [SearchCondition] = []
            if material != "none" {
                conditions.append(.material(material))
            }
            if let family = ColorFamily(rawValue: color) {
                conditions.append(.color(family))
            }
            if longestMinutes > 0 {
                conditions.append(.shorter(minutes: longestMinutes))
            }
            if shortestMinutes > 0, longestMinutes == 0 || shortestMinutes < longestMinutes {
                conditions.append(.longer(minutes: shortestMinutes))
            }
            return conditions.isEmpty ? nil : SearchFilter(conditions)
        }
    }
#endif
