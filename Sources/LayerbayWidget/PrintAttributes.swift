#if os(iOS)
    import ActivityKit
    import BambuddyCore
    import Foundation

    /// The activity of one print. The app and the extension use the same type.
    public struct PrintAttributes: ActivityAttributes, Sendable {
        public struct ContentState: Codable, Hashable, Sendable {
            public var print: LivePrint
            /// The time of the last read.
            public var date: Date

            public init(print: LivePrint, date: Date) {
                self.print = print
                self.date = date
            }
        }

        /// The language of the app. The system draws the activity without the app.
        public var language: Language
        public var key: String
        public var printerID: Int

        public init(language: Language, print: LivePrint) {
            self.language = language
            key = print.key
            printerID = print.printerID
        }
    }
#endif
