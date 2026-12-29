#if os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    @testable import LayerbayWidget
    import SwiftUI
    import Testing

    /// The card in an answer of Siri.
    @MainActor
    struct AnswerCardTests {
        private func printers() async throws -> [PrinterSnapshot] {
            let app = try await ScreenTests().demo()
            defer { app.close() }
            return try #require(app.main).printers.state.printers
        }

        @Test func aPrintComesBeforeAFreePrinter() async throws {
            let all = try await printers()
            let shown = PrinterCards(all, language: .english).printers
            #expect(!shown.isEmpty && shown.allSatisfy(\.status.phase.hasPrint))
            let free = all.filter { !$0.status.phase.hasPrint }
            #expect(!free.isEmpty && PrinterCards(free, language: .english).printers.map(\.id) == free.map(\.id))
        }

        @Test func pictures() async throws {
            let all = try await printers()
            let free = all.filter { !$0.status.phase.hasPrint }
            try await ScreenTests().draw("answer", CGSize(width: 360, height: 320), VStack {
                PrinterCards(all, language: .system)
                PrinterCards(free, language: .system)
            })
        }
    }
#endif
