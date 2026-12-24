#if os(iOS) || os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import Foundation

    /// The answers about files, filament and old prints.
    public extension Speech {
        static func staged(_ order: VoiceQuestions.Staged) -> String {
            L("“%1” waits in the queue of %2. Start it in the app.", order.file, order.printer)
        }

        static func stock(_ stock: VoiceQuestions.Stock) -> String {
            guard !stock.spools.isEmpty else { return L("You have no such filament.") }
            return L("Filament left: %1. Spools: %2.", Words.weight(stock.grams), String(stock.spools.count))
        }

        static func found(_ found: VoiceQuestions.Found) -> String {
            guard let last = found.prints.first else {
                return found.isPartial ? L("The newest prints have no such print.") : L("No such print.")
            }
            let day = last.completedAt.map(Words.day)
            let about = Words.list(last.name, day, last.result.word)
            return L("Prints found: %1. The last one: %2.", String(found.prints.count), about)
        }

        static func refusal(_ failure: VoiceQuestions.Failure) -> String {
            switch failure {
            case .noSession: refusal(PrinterRemote.Failure.noSession)
            case .noAnswer: refusal(PrinterRemote.Failure.noAnswer)
            case .noPrinter: refusal(PrinterRemote.Failure.noPrinter)
            case .noFile: L("This file is not ready for a printer. Slice it first.")
            case .unclearPrinter: L("Name the printer for this file.")
            case let .notFitting(file, printer): L("“%1” is not for the printer %2.", file, printer)
            case .refused: L("The server did not accept this.")
            }
        }
    }
#endif
