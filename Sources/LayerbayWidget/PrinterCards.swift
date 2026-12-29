#if os(iOS) || os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// The card of an answer of Siri. The system draws it one time, so nothing in it moves.
    public struct PrinterCards: View {
        /// A card has no scrolling.
        static let limit = 3

        let printers: [PrinterSnapshot]
        let language: Language
        let date: Date

        public nonisolated init(_ printers: [PrinterSnapshot], language: Language, date: Date = Date()) {
            // A print is more important than a free printer.
            let active = printers.filter(\.status.phase.hasPrint)
            self.printers = Array((active.isEmpty ? printers : active).prefix(Self.limit))
            self.language = language
            self.date = date
        }

        public var body: some View {
            VStack(spacing: 0) {
                ForEach(printers) { printer in
                    if let print = LivePrint(printer, now: date), print.isActive {
                        LivePrintView(print: print, date: date, isStale: false)
                    } else {
                        HStack {
                            Text(printer.printer.name).font(.headline).lineLimit(1)
                            Spacer(minLength: Space.small)
                            StatusLabel(printer.status)
                        }
                        .padding(Space.regular)
                    }
                }
            }
            .language(language)
        }
    }
#endif
