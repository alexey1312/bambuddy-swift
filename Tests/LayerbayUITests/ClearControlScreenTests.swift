#if os(macOS)
    @testable import BambuddyCore
    import Foundation
    @testable import LayerbayUI
    @testable import LayerbayWidget
    import SwiftUI
    import Testing

    extension ScreenTests {
        /// The camera on the full screen, and a printer that lost its connection.
        @Test func clearPrinter() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            main.printers.send(.openPrinter(3))
            let detail = try #require(main.printers.detail)
            try await draw(
                "camera", Self.phone,
                CameraScreen(camera: main.camera(for: 3), printer: detail.state.snapshot) {},
            )
            var lost = detail.state.snapshot
            lost.status.phase = .offline
            try await draw(
                "printer-offline", CGSize(width: 393, height: 340), VStack(spacing: 16) {
                    PrinterAgeNote(status: lost.status, main: Store.of(main))
                    CameraView(main.camera(for: 3), printer: lost, isStream: true)
                }
                .padding(16),
            )
            app.close()
        }

        @Test func clearQueue() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            main.send(.selectSection(.queue))
            for _ in 0 ..< 200 where !main.queue.state.hasLoaded {
                try await Task.sleep(for: .milliseconds(20))
            }
            main.queue.send(.requestStart(12))
            main.queue.send(.confirmStart)
            for _ in 0 ..< 200 where main.queue.state.started.isEmpty {
                try await Task.sleep(for: .milliseconds(20))
            }
            try await draw("queue-starts", Self.phone, QueueView(main: main))
            try await draw("load-error", CGSize(width: 393, height: 320), LoadNote(error: UserError(.unreachable)) {})
            app.close()
        }

        /// A black and a white filament must be visible in both modes.
        @Test func clearProgress() async throws {
            try await draw(
                "progress-colors", CGSize(width: 190, height: 220), VStack(spacing: 16) {
                    ForEach(["000000", "FFFFFF", "24282D", "FCFBF7", "22B69E"], id: \.self) { color in
                        HStack(spacing: 16) {
                            LayerStack(progress: 60, color: color, size: 24)
                            ProgressBar(progress: 60, color: color)
                        }
                    }
                }
                .padding(16),
            )
        }
    }
#endif
