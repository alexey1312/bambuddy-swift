import AppIntents
import BambuddyAPI
import BambuddyCore
import CoreSpotlight
import LayerbayUI
import LayerbayWidget
import SwiftUI
import Synchronization

// The app and the extension both compile these actions: Siri starts the app, and the Control Center the extension.

/// The services of an action. The session is in the protected storage that the app and the extension share.
enum IntentHost {
    /// The app gives its own services, with the connection of Tailscale. The extension has only the usual ones.
    static let app = Mutex<AppServices?>(nil)

    static var services: AppServices {
        app.withLock(\.self) ?? AppServices(store: KeychainSessionStore(), preferences: KeychainPreferenceStore())
    }

    @MainActor
    static func text(_ make: @MainActor () -> String) -> String {
        Speech.use(services.preferences.loadLanguage())
        return make()
    }

    @MainActor
    static func entities(_ printers: [PrinterSnapshot]) -> [PrinterEntity] {
        Speech.use(services.preferences.loadLanguage())
        return printers.map(PrinterEntity.init)
    }
}

/// The words that Siri says when an action is not possible.
struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    let text: String

    init(_ failure: PrinterRemote.Failure) async {
        text = await IntentHost.text { Speech.refusal(failure) }
    }

    var localizedStringResource: LocalizedStringResource {
        "\(text)"
    }
}

struct PrinterEntity: IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Printer")
    static let defaultQuery = PrinterQuery()

    let id: Int
    /// The card of Siri AI shows the state of this time.
    let snapshot: PrinterSnapshot
    @Property(title: "Name") var name: String
    @Property(title: "Printer model") var model: String?
    @Property(title: "State") var state: String
    @Property(title: "Current print") var job: String?
    @Property(title: "Progress in percent") var progress: Int?
    @Property(title: "End time") var end: Date?

    /// The words of the state need the language of the app.
    @MainActor
    init(_ snapshot: PrinterSnapshot) {
        id = snapshot.id
        self.snapshot = snapshot
        let print = LivePrint(snapshot, now: Date()).flatMap { $0.isActive ? $0 : nil }
        name = snapshot.printer.name
        model = snapshot.printer.model
        state = snapshot.status.word
        job = print?.job
        progress = print?.progress
        end = print?.end
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: "cube"))
    }

    /// A state is old in a minute, so the search of the phone gets only the names.
    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        attributes.contentDescription = model
        return attributes
    }
}

struct PrinterQuery: EntityStringQuery {
    func entities(for identifiers: [Int]) async throws -> [PrinterEntity] {
        await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func entities(matching text: String) async throws -> [PrinterEntity] {
        await suggestedEntities().filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    func suggestedEntities() async -> [PrinterEntity] {
        let printers = try? await PrinterRemote.printers(nil, IntentHost.services).get()
        return await IntentHost.entities(printers ?? [])
    }
}

struct PrintReportIntent: AppIntent {
    static let title: LocalizedStringResource = "Print progress"
    static let description = IntentDescription("Tells the progress and the end time of your prints.")

    @Parameter(title: "Printer") var printer: PrinterEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Print progress of \(\.$printer)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetView {
        switch await PrinterRemote.printers(printer?.id, IntentHost.services) {
        case let .failure(failure): throw await IntentFailure(failure)
        case let .success(printers):
            let text = await IntentHost.text { Speech.report(printers) }
            let language = IntentHost.services.preferences.loadLanguage()
            return .result(value: text, dialog: "\(text)", view: PrinterCards(printers, language: language))
        }
    }
}

struct PausePrintIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause the print"
    static let description = IntentDescription("Pauses the print of one printer.")
    /// A person who finds the phone must not change a print.
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(title: "Printer") var printer: PrinterEntity?

    init() {}

    init(printer: PrinterEntity?) {
        self.printer = printer
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Pause the print on \(\.$printer)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await .result(dialog: "\(run(.pause, printer))")
    }
}

struct ResumePrintIntent: AppIntent {
    static let title: LocalizedStringResource = "Continue the print"
    static let description = IntentDescription("Continues a print that has a pause.")
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(title: "Printer") var printer: PrinterEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Continue the print on \(\.$printer)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await .result(dialog: "\(run(.resume, printer))")
    }
}

struct SetLightIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Switch the light"
    static let description = IntentDescription("Switches the light of a printer on or off.")

    @Parameter(title: "Light") var value: Bool
    @Parameter(title: "Printer") var printer: PrinterEntity?

    init() {}

    init(printer: PrinterEntity?) {
        self.printer = printer
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Switch the light \(\.$value) on \(\.$printer)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await .result(dialog: "\(run(.light(value), printer))")
    }
}

/// Does the action and gives the words of the answer.
private func run(_ command: PrinterRemote.Command, _ printer: PrinterEntity?) async throws -> String {
    switch await PrinterRemote.perform(command, printer: printer?.id, IntentHost.services) {
    case let .failure(failure): throw await IntentFailure(failure)
    case let .success(printer): await IntentHost.text { Speech.done(command, printer) }
    }
}
