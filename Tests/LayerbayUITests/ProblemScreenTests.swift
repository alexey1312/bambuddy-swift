#if os(macOS)
    import BambuddyAPI
    @testable import BambuddyCore
    import Foundation
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        /// The answers to a problem: a known one, each other button, and one that only the display accepts.
        @Test func problemAnswers() async throws {
            let app = try await demo()
            let printers = try #require(app.main?.printers)
            printers.send(.openPrinter(3))
            let detail = try #require(printers.detail)
            var snapshot = detail.state.snapshot
            var problem = PrinterProblem(
                code: "0500030000010001", severity: .error, text: "A simulated problem of the printer.",
                hasAction: true,
            )
            problem.answers = [.ignoreResume, .resumeWithDefect, .retrySolved, .extruded, .abort, .confirm, .camera]
            var other = PrinterProblem(code: "05008051", severity: .warning, text: "A second problem.", hasAction: true)
            snapshot.status.problems += [problem, other]
            other.code = "05008052"
            other.answers = [.readNozzle, .stopDrying, .stopPurification, .silenceAlarm]
            snapshot.status.problems.append(other)
            let model = PrinterDetailModel(
                snapshot: snapshot, client: detail.client, clock: SystemClock(), onStatus: { _ in },
            )
            try await draw(
                "problem-answers", CGSize(width: 393, height: 1250),
                VStack { ProblemList(store: Store.of(model)) }.padding(16),
            )
            model.close()
            app.close()
        }
    }
#endif
