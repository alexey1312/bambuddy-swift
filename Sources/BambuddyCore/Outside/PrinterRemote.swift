import BambuddyAPI
import Foundation

/// The actions for Siri, the Shortcuts app and the Control Center. They work without the app on the screen.
public enum PrinterRemote {
    public enum Command: Equatable, Sendable {
        case pause, resume
        case light(Bool)

        var command: PrinterCommand {
            switch self {
            case .pause: .pause
            case .resume: .resume
            case let .light(isOn): .light(isOn)
            }
        }
    }

    public enum Failure: Error, Equatable, Sendable {
        case noSession, noAnswer, noPrinter
        /// The printer cannot do this now, for example a pause without a print.
        case notPossible(printer: String)
    }

    /// All printers, or the one with this number.
    public static func printers(_ id: Int? = nil, _ services: AppServices) async -> Result<[PrinterSnapshot], Failure> {
        switch await PrinterReader.read(services) {
        case .failure(.noSession): .failure(.noSession)
        case .failure(.noAnswer): .failure(.noAnswer)
        case let .success(printers):
            found(printers.filter { id == nil || $0.id == id })
        }
    }

    private static func found(_ printers: [PrinterSnapshot]) -> Result<[PrinterSnapshot], Failure> {
        guard !printers.isEmpty else { return .failure(.noPrinter) }
        return .success(printers)
    }

    /// Without a number, a pause goes to the only printer that prints, and so on. The result is the printer.
    public static func perform(
        _ command: Command, printer id: Int?, _ services: AppServices,
    ) async -> Result<PrinterSnapshot, Failure> {
        let found: [PrinterSnapshot]
        switch await printers(id, services) {
        case let .failure(failure): return .failure(failure)
        case let .success(printers): found = printers
        }
        let ready = found.filter { $0.status.allows(command.command) }
        guard ready.count == 1 || (id == nil && command.isForAll && !ready.isEmpty), let printer = ready.first else {
            return .failure(.notPossible(printer: found.count == 1 ? found[0].printer.name : ""))
        }
        guard let session = services.store.load() else { return .failure(.noSession) }
        let client = services.client(for: session)
        for printer in ready where !command.command.isDone(printer.status) {
            guard await (try? command.command.perform(client, printer: printer.id, status: printer.status)) != nil
            else {
                return .failure(.noAnswer)
            }
        }
        return .success(printer)
    }
}

private extension PrinterRemote.Command {
    /// The light of all printers can change at the same time. A pause needs one clear printer.
    var isForAll: Bool {
        if case .light = self { true } else { false }
    }
}
