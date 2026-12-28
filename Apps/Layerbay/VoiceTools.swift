import AppIntents
import BambuddyAPI
import BambuddyCore
import LayerbayUI

// The actions that only the app has. Siri AI can also use them as tools, see SiriTools.swift.
// No action here starts, stops or heats a printer.

private extension IntentFailure {
    init(_ failure: VoiceQuestions.Failure) async {
        text = await IntentHost.text { Speech.refusal(failure) }
    }
}

/// A sliced file on the server.
struct ModelFileEntity: IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Model")
    static let defaultQuery = ModelFileQuery()

    let id: Int
    let name: String

    init(_ file: StoredFile) {
        id = file.id
        name = file.title
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct ModelFileQuery: EntityStringQuery {
    func entities(for identifiers: [Int]) async throws -> [ModelFileEntity] {
        try await files("").filter { identifiers.contains($0.id) }
    }

    func entities(matching text: String) async throws -> [ModelFileEntity] {
        try await files(text)
    }

    func suggestedEntities() async throws -> [ModelFileEntity] {
        try await Array(files("").prefix(20))
    }

    private func files(_ text: String) async throws -> [ModelFileEntity] {
        switch await VoiceQuestions.files(text, IntentHost.services) {
        case let .failure(failure): throw await IntentFailure(failure)
        case let .success(files): files.map(ModelFileEntity.init)
        }
    }
}

struct QueueModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a model to the queue"
    static let description = IntentDescription(
        "Adds a sliced model from the server to the print queue. The print waits until a person starts it in the app.",
    )
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(title: "Model", description: "The sliced model to print, by its name") var model: ModelFileEntity
    @Parameter(title: "Printer", description: "The 3D printer. Without it, the app selects the printer that fits")
    var printer: PrinterEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$model) to the queue of \(\.$printer)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        switch await VoiceQuestions.stage(file: model.id, printer: printer?.id, IntentHost.services) {
        case let .failure(failure): throw await IntentFailure(failure)
        case let .success(order):
            let text = await IntentHost.text { Speech.staged(order) }
            return .result(dialog: "\(text)")
        }
    }
}

struct FilamentLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Filament left"
    static let description = IntentDescription("Tells how much 3D printer filament of one kind is left on the spools.")

    @Parameter(
        title: "Filament",
        description: "The material, the color or the brand, for example: blue PETG. Empty for all filament",
        default: "",
    )
    var filament: String

    static var parameterSummary: some ParameterSummary {
        Summary("How much \(\.$filament) is left")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        switch await VoiceQuestions.stock(filament, IntentHost.services) {
        case let .failure(failure): throw await IntentFailure(failure)
        case let .success(stock):
            let text = await IntentHost.text { Speech.stock(stock) }
            return .result(value: stock.grams, dialog: "\(text)")
        }
    }
}

struct FindPrintsIntent: AppIntent {
    static let title: LocalizedStringResource = "Find old prints"
    static let description = IntentDescription("Searches the finished 3D prints and tells the number and the last one.")

    @Parameter(
        title: "Search",
        description: "A name, a material, a color, a result or a time, for example: failed blue PETG this week",
        default: "",
    )
    var search: String

    static var parameterSummary: some ParameterSummary {
        Summary("Find the prints \(\.$search)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        switch await VoiceQuestions.prints(search, IntentHost.services) {
        case let .failure(failure): throw await IntentFailure(failure)
        case let .success(found):
            let text = await IntentHost.text { Speech.found(found) }
            return .result(value: found.prints.count, dialog: "\(text)")
        }
    }
}
