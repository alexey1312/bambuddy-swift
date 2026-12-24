#if os(iOS)
    import ActivityKit
    import BambuddyAPI
    import BambuddyCore
    import Foundation

    /// The activity of one print. The app, the extension and the push service use the same fields.
    public struct PrintAttributes: ActivityAttributes, Sendable {
        /// The part that changes. It has no names, so the push service does not need to keep them.
        public struct ContentState: Codable, Hashable, Sendable {
            public var phase: PrinterPhase
            public var progress: Int
            public var layer: Int?
            public var totalLayers: Int?
            public var end: Date?
            /// The time of the last read.
            public var date: Date

            public init(print: LivePrint, date: Date) {
                phase = print.phase
                progress = print.progress
                layer = print.layer
                totalLayers = print.totalLayers
                end = print.end
                self.date = date
            }
        }

        /// The language of the app. The system draws the activity without the app.
        public var language: Language
        public var printerID: Int
        public var printerName: String
        public var job: String
        /// nil when the push service started the activity: Bambuddy does not send the color.
        public var color: String?

        public init(language: Language, print: LivePrint) {
            self.language = language
            printerID = print.printerID
            printerName = print.printerName
            job = print.job
            color = print.color
        }

        public var key: String {
            LivePrint.key(printer: printerID, job: job)
        }

        public func print(_ state: ContentState) -> LivePrint {
            LivePrint(
                printerID: printerID, printerName: printerName, job: job, phase: state.phase,
                progress: state.progress, layer: state.layer, totalLayers: state.totalLayers, end: state.end,
                color: color ?? "22B69E",
            )
        }
    }
#endif
