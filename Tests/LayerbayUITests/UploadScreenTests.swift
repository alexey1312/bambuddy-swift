#if os(macOS)
    @testable import BambuddyCore
    import BambuddyDemo
    import Foundation
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        /// The dialog of an upload in each step.
        @Test func uploads() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            main.send(.selectSection(.models))
            let upload = main.upload
            try await waitForUpload { !upload.state.folders.isEmpty }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            func select(_ name: String, _ data: Data) async throws {
                let file = folder.appendingPathComponent(name)
                try data.write(to: file)
                upload.send(.select(PickedFile(url: file)))
                try await waitForUpload { upload.state.phase == .ready }
            }
            let size = CGSize(width: 440, height: 560)
            let zip = Data([0x50, 0x4B, 0x03, 0x04]) + Data(count: 1_240_000)
            try await draw("models-plus", CGSize(width: 393, height: 852), ModelsView(main: main, isWide: false))
            try await select("Bracket.gcode", Data([1]))
            try await draw("upload-refused", size, UploadView(store: Store.of(upload)))
            try await select("Bracket?.3mf", zip)
            try await draw("upload-ready", size, UploadView(store: Store.of(upload)))
            upload.send(.start)
            try await waitForUpload { upload.state.progress > 0.3 }
            try await draw("upload-sending", size, UploadView(store: Store.of(upload)))
            upload.receive(.finished(.failure(.notArrived)))
            try await draw("upload-failed", size, UploadView(store: Store.of(upload)))
            upload.receive(.finished(.success(.init(id: 202, sameAs: 201))))
            try await draw("upload-done", size, UploadView(store: Store.of(upload)))
            app.close()
        }

        private func waitForUpload(_ condition: () -> Bool) async throws {
            for _ in 0 ..< 200 where !condition() {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(condition())
        }
    }
#endif
