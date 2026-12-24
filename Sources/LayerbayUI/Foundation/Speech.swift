#if os(iOS) || os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import Foundation

    /// The answers of Siri and of the Shortcuts app.
    @MainActor
    public enum Speech {
        /// An action runs without the interface, so it selects the language by itself.
        public static func use(_ language: Language) {
            Texts.select(language)
        }

        /// One sentence for each active print.
        public static func report(_ printers: [PrinterSnapshot], now: Date = Date()) -> String {
            let prints = printers.compactMap { LivePrint($0, now: now) }.filter(\.isActive)
            guard !prints.isEmpty else { return L("No printer prints now.") }
            return prints.map { print in
                let progress = String(print.progress)
                if print.phase == .paused {
                    return L("%1 on %2 is paused at %3%.", print.job, print.printerName, progress)
                }
                guard let end = print.end else { return L("%1 on %2: %3%.", print.job, print.printerName, progress) }
                return L("%1 on %2: %3%, ready at %4.", print.job, print.printerName, progress, Words.time(end))
            }
            .joined(separator: " ")
        }

        public static func done(_ command: PrinterRemote.Command, _ printer: PrinterSnapshot) -> String {
            switch command {
            case .pause: L("%1 has a pause now.", printer.printer.name)
            case .resume: L("%1 prints again.", printer.printer.name)
            case .light(true): L("The light is on.")
            case .light(false): L("The light is off.")
            }
        }

        public static func refusal(_ failure: PrinterRemote.Failure) -> String {
            switch failure {
            case .noSession: L("Open the app and connect it to your server first.")
            case .noAnswer: L("The server does not answer.")
            case .noPrinter: L("No printer has this name.")
            case .notPossible(printer: ""): L("No printer can do this now, or several can. Name one printer.")
            case let .notPossible(printer): L("%1 cannot do this now.", printer)
            }
        }
    }
#endif
