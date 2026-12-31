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
        return L("Ends at %1", Words.time(end))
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
        case .checkRefused: L("The printer did not accept the change. This model may not have the check.")
        case .limit: L("The limit is %1°C.", reason ?? "")
        case .notAModel: L("This is not the link of a model on MakerWorld.")
        case .chineseSite: L("The server does not accept makerworld.com.cn. Use a link of makerworld.com.")
        case .noModel: L("MakerWorld has no model with this link.")
        case .modelRefused: reason.map { L("The server cannot get this model: %1", $0) }
            ?? L("The server cannot get this model.")
        case .makerWorld: L("MakerWorld does not answer your server now. Try again later.")
        case .cloudSignIn: L("Your server needs a sign-in to Bambu Cloud.")
        case .cloudRefused: reason ?? L("Bambu Cloud did not accept this sign-in.")
        case .captcha: L("Bambu Lab does not accept a sign-in from your server now. Try again later.")
        case .noLayers: L("This file has no layers. Slice it again.")
        case .slicing: reason.map { L("The slicer stopped: %1", $0) } ?? L("The slicer stopped.")
        case .lostSlice: L("The server does not know the result of the slice any more. Look in the library.")
        }
    }
}

public extension Section {
    var word: String {
        switch self {
        case .printers: L("Printers")
        case .queue: L("Queue")
        case .models: L("Models")
        case .history: L("History")
        case .filament: L("Filament")
        }
    }

    var icon: Icon {
        switch self {
        case .printers: .printers
        case .queue: .queue
        case .models: .models
        case .history: .history
        case .filament: .filament
        }
    }
}

public extension Language {
    /// Each language has its own name, so a person finds it in a foreign interface.
    var word: String {
        switch self {
        case .system: L("Language of the system")
        case .english: "English"
        case .russian: "Русский"
        case .kazakh: "Қазақша"
        }
    }
}

public extension ModelsPage {
    var word: String {
        switch self {
        case .library: L("Library")
        case .makerWorld: L("MakerWorld")
        case .projects: L("Projects")
        }
    }
}

public extension VirtualPrinter {
    var word: String {
        !isEnabled ? L("Off") : isRunning ? L("Ready to receive") : L("Does not work")
    }

    var tone: PrinterStatus.Tone {
        !isEnabled ? .calm : isRunning ? .active : .danger
    }

    /// What the server does with a file.
    var explanation: String {
        switch mode {
        case .queue: L("Each file from the slicer goes to the queue.")
        case .library: L("Each file from the slicer goes to the library.")
        case .review: L("Each file from the slicer waits for your decision.")
        case .proxy: L("Each file from the slicer goes to a real printer.")
        case .other: L("This app does not know the mode of this printer.")
        }
    }
}

public extension PrintEvent {
    var title: String {
        switch kind {
        case .finished: L("“%1” is ready", job)
        case .failed: L("“%1” failed", job)
        case .paused: L("“%1” is paused", job)
        }
    }

    var message: String {
        if isOutOfFilament {
            return L("The filament ended. Put new filament in %1.", printerName)
        }
        return reason ?? (kind == .finished ? L("Take the print from %1.", printerName) : L("Look at %1.", printerName))
    }
}

public extension PrintNotice.Button {
    var word: String {
        switch self {
        case .pause: L("Pause")
        case .resume: L("Resume")
        case .stop: L("Stop")
        }
    }

    /// The title of the message after a command that did not work.
    var failureTitle: String {
        L("“%1” did not work", word)
    }
}

public extension PrinterRemote.Failure {
    var message: String {
        switch self {
        case .noSession: L("Open the app and connect it to your server first.")
        case .noAnswer: L("The server does not answer.")
        case .noPrinter: L("No printer has this name.")
        case .notPossible(printer: ""): L("No printer can do this now, or several can. Name one printer.")
        case let .notPossible(printer): L("%1 cannot do this now.", printer)
        }
    }
}

public enum Words {
    public static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Texts.locale))
    }

    public static func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Texts.locale))
    }

    public static func moment(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Texts.locale))
    }

    public static func shortDay(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: Texts.locale).day().month(.abbreviated))
    }

    public static func month(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: Texts.locale).month(.abbreviated).year())
    }

    /// Grams below one kilogram, and kilograms above it.
    public static func weight(_ grams: Double) -> String {
        guard grams >= 1000 else { return self.grams(grams) }
        return L("%1 kg", decimal(grams / 1000, 10))
    }

    public static func length(_ meters: Double) -> String {
        guard meters >= 1000 else { return L("%1 m", String(Int(meters.rounded()))) }
        return L("%1 km", decimal(meters / 1000, 10))
    }

    /// The server gives a code such as `EUR`. An unknown code stays a code.
    public static func money(_ value: Double, _ currency: String?) -> String {
        // Two digits, also for 3.50.
        let cents = Int((value * 100).rounded())
        let rest = cents % 100
        let isLarge = value >= 1000
        let whole = isLarge ? String(Int(value.rounded())) : String(cents / 100)
        let point = decimal(0.5, 10).contains(",") ? "," : "."
        let text = isLarge || rest == 0 ? whole : whole + point + (rest < 10 ? "0" : "") + String(rest)
        guard let currency, !currency.isEmpty else { return text }
        return text + "\u{00A0}" + (symbols[currency] ?? currency)
    }

    static let symbols = [
        "EUR": "€", "USD": "$", "GBP": "£", "KZT": "₸", "RUB": "₽", "UAH": "₴", "PLN": "zł", "JPY": "¥", "TRY": "₺",
    ]

    public static func number(_ value: Double) -> String {
        decimal(value, 1000)
    }

    /// The number formatter on Android writes a point in each language, so the separator comes from here.
    static func decimal(_ value: Double, _ parts: Double) -> String {
        let rounded = (value * parts).rounded() / parts
        let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        let hasComma = ["ru", "kk"].contains(Texts.locale.language.languageCode?.identifier ?? "")
        return text.replacingOccurrences(of: ".", with: hasComma ? "," : Texts.locale.decimalSeparator ?? ".")
    }

    public static func size(_ bytes: Int) -> String {
        let megabytes = Double(bytes) / 1_000_000
        guard megabytes >= 0.1 else { return L("%1 KB", String(max(bytes / 1000, 1))) }
        return L("%1 MB", decimal(megabytes, 10))
    }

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

    /// How long a filament lasts.
    public static func enough(_ days: Int) -> String {
        days == 0 ? L("Ends today") : L("Enough for %1 d", String(days))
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
