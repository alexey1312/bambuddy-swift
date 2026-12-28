import AppIntents
import BambuddyCore
import LayerbayUI

/// The entity of a view, for Siri AI.
enum ScreenEntity {
    static let identifier: @Sendable (ScreenItem) -> EntityIdentifier = { item in
        switch item {
        case let .printer(id): EntityIdentifier(for: PrinterEntity.self, identifier: id)
        case let .model(id): EntityIdentifier(for: ModelFileEntity.self, identifier: id)
        }
    }
}

#if os(iOS)
    // These actions open a screen. The search of the phone uses the first two for a tap on a result.

    struct OpenPrinterIntent: OpenIntent {
        static let title: LocalizedStringResource = "Open a printer"
        static let description = IntentDescription("Opens the screen of one 3D printer in the app.")

        @Parameter(title: "Printer", description: "The 3D printer to show") var target: PrinterEntity

        static var parameterSummary: some ParameterSummary {
            Summary("Open \(\.$target)")
        }

        @MainActor
        func perform() async throws -> some IntentResult {
            AppDoor.send(.openPrinter(target.id))
            return .result()
        }
    }

    struct OpenModelIntent: OpenIntent {
        static let title: LocalizedStringResource = "Open a model"
        static let description = IntentDescription("Opens a sliced model of the library in the app.")

        @Parameter(title: "Model", description: "The sliced model to show, by its name") var target: ModelFileEntity

        static var parameterSummary: some ParameterSummary {
            Summary("Open \(\.$target)")
        }

        @MainActor
        func perform() async throws -> some IntentResult {
            AppDoor.send(.openPlace(.model(id: target.id)))
            return .result()
        }
    }

    enum ScreenChoice: String, AppEnum {
        case queue, scan, sendFile

        static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Screen")
        static let caseDisplayRepresentations: [ScreenChoice: DisplayRepresentation] = [
            .queue: "Print queue", .scan: "Spool scanner", .sendFile: "File upload",
        ]

        var place: AppPlace {
            switch self {
            case .queue: .queue
            case .scan: .scan
            case .sendFile: .sendFile
            }
        }
    }

    struct OpenScreenIntent: OpenIntent {
        static let title: LocalizedStringResource = "Open a screen"
        static let description = IntentDescription(
            "Opens the print queue, the scanner for a filament spool, or the upload of a file to print.",
        )

        @Parameter(title: "Screen", description: "The screen to show") var target: ScreenChoice

        init() {}

        init(_ target: ScreenChoice) {
            self.target = target
        }

        static var parameterSummary: some ParameterSummary {
            Summary("Open \(\.$target)")
        }

        @MainActor
        func perform() async throws -> some IntentResult {
            AppDoor.send(.openPlace(target.place))
            return .result()
        }
    }
#endif
