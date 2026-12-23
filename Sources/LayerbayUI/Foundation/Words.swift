import BambuddyAPI
import BambuddyCore
import Foundation
import LayerbayDesign

/// The words for the values of the core.
public extension PrinterStatus {
    enum Tone: Sendable {
        case active, calm, warning, danger
    }

    var word: String {
        if needsClearPlate {
            return L("Clear the plate")
        }
        return switch phase {
        case .offline: L("Offline")
        case .idle: L("Idle")
        case .preparing: L("Preparing")
        case .printing: L("Printing")
        case .paused: L("Paused")
        case .finished: L("Finished")
        case .failed: L("Failed")
        case .unknown: L("No data yet")
        case .busy: L("Busy")
        }
    }

    var tone: Tone {
        if phase == .failed || problems.contains(where: { $0.severity == .error }) {
            return .danger
        }
        if needsUser {
            return .warning
        }
        return phase == .printing || phase == .preparing ? .active : .calm
    }

    /// The most important problem for the user.
    var mainProblem: PrinterProblem? {
        problems.first(where: \.needsUser)
    }

    var progressPart: Double? {
        progress.map { min(max($0 / 100, 0), 1) }
    }

    var progressText: String? {
        progress.map { "\(Int($0.rounded(.down)))%" }
    }

    /// The color of the filament that prints.
    var activeColor: String? {
        activeFilament?.color
    }

    var activeFilament: FilamentSlot? {
        (units.flatMap(\.slots) + external).first { $0.id == activeSlot }
    }

    func endText(from now: Date = Date()) -> String? {
        guard let remainingMinutes, phase == .printing else { return nil }
        let end = now.addingTimeInterval(Double(remainingMinutes) * 60)
        return L("Ends at %1", end.formatted(date: .omitted, time: .shortened))
    }

    var layerText: String? {
        guard let layer else { return nil }
        guard let totalLayers else { return L("Layer %1", String(layer)) }
        return L("Layer %1 of %2", String(layer), String(totalLayers))
    }
}

public extension PrinterProblem {
    var message: String {
        text ?? L("Problem %1", code)
    }
}

public extension PrintSpeed {
    var word: String {
        switch self {
        case .silent: L("Silent")
        case .standard: L("Standard")
        case .sport: L("Sport")
        case .ludicrous: L("Ludicrous")
        }
    }
}

public extension ArchivedPrint.Result {
    var word: String {
        switch self {
        case .completed: L("Completed")
        case .failed: L("Failed")
        case .cancelled: L("Stopped")
        case .printing: L("Printing")
        case .archived: L("Not printed")
        }
    }

    var tone: PrinterStatus.Tone {
        self == .failed ? .danger : self == .printing ? .active : .calm
    }
}

public extension UserError {
    var message: String {
        switch kind {
        case .unreachable: L("The server does not answer. Check the address and the network.")
        case .unauthorized: L("The server did not accept this sign-in.")
        case .forbidden: L("Your account does not permit this action.")
        case .rejected: reason ?? L("The server refused the request.")
        case .badAnswer: L("The answer is not from a Bambuddy server.")
        case .address: L("This is not a server address.")
        case .notConfirmed: L("The printer did not confirm the command. Look at the printer.")
        case .limit: L("The limit is %1°C.", reason ?? "")
        }
    }
}

public extension Section {
    var word: String {
        switch self {
        case .printers: L("Printers")
        case .queue: L("Queue")
        case .archive: L("Archive")
        case .filament: L("Filament")
        }
    }

    var icon: Icon {
        switch self {
        case .printers: .printers
        case .queue: .queue
        case .archive: .archive
        case .filament: .filament
        }
    }
}

public enum Words {
    public static func duration(minutes: Int) -> String {
        minutes < 60 ? L("%1 min", String(max(minutes, 0))) : L(
            "%1 h %2 min",
            String(minutes / 60),
            String(minutes % 60),
        )
    }

    public static func duration(seconds: Int) -> String {
        duration(minutes: (seconds + 59) / 60)
    }

    public static func grams(_ value: Double) -> String {
        L("%1 g", String(Int(value.rounded())))
    }

    /// Joins the parts that exist.
    public static func list(_ parts: String?...) -> String {
        parts.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
    }

    public static func temperature(_ value: Temperature) -> String {
        "\(Int(value.current.rounded()))°"
    }

    public static func target(_ value: Temperature) -> String {
        guard let target = value.target, target > 0 else { return "" }
        return " / \(Int(target.rounded()))°"
    }
}
