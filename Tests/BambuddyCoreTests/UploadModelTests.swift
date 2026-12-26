@testable import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("File from the device")
    struct UploadModelTests {
        private static let zip = Data([0x50, 0x4B, 0x03, 0x04, 1, 2, 3])

        private func file(_ name: String, _ data: Data = zip) throws -> URL {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try data.write(to: url)
            return url
        }

        private func start(prepare: (DemoServer) async -> Void = { _ in }) async throws -> (Driver, UploadModel) {
            let app = await Driver(prepare: prepare)
            app.open("models")
            let main = try #require(app.app.main)
            await app.until("the library is there") { main.library.state.hasLoaded }
            return (app, main.upload)
        }

        private func select(_ app: Driver, _ upload: UploadModel, _ url: URL) async {
            app.perform("selectFile", .object(["path": .string(url.path)]))
            await app.until("the app read the file") { upload.state.phase == .ready }
        }

        private func finish(_ app: Driver, _ upload: UploadModel) async {
            await app.until("the upload runs") { upload.state.isBusy }
            for _ in 0 ..< 15 where upload.state.isBusy {
                await app.clock.advance(1)
            }
            await app.until("the upload ended") { !upload.state.isBusy }
        }

        private func uploads(_ app: Driver) async -> [DemoServer.Entry] {
            await app.server.log.filter { $0.path == "library/files" && $0.method == "POST" }
        }

        @Test("A file goes to the open folder, and only after the start by the person")
        func sends() async throws {
            let (app, upload) = try await start()
            app.perform("openFolder", id: 2)
            try await select(app, upload, file("Bracket.3mf"))
            #expect(app.screen == "upload")
            #expect(upload.state.name == "Bracket.3mf")
            #expect(upload.state.size == Self.zip.count)
            #expect(await uploads(app).isEmpty)
            app.perform("startUpload")
            await finish(app, upload)
            #expect(upload.state.phase == .done)
            #expect(upload.state.successes == 1)
            #expect(await uploads(app).map(\.query) == [["folder_id": "2"]])
            app.perform("openUploaded")
            let library = try #require(app.app.main?.library)
            await app.until("the file is open") { library.state.openedFile?.filename == "Bracket.3mf" }
            #expect(library.state.folder == 2)
            #expect(library.state.openedFile?.canSlice == true)
            #expect(library.state.openedFile?.bytes == Self.zip.count)
            #expect(!upload.state.isOpen)
        }

        @Test("The app does not send a file that the server refuses", arguments: [
            ("a.gcode", Data([1]), UploadProblem.plainGCode), ("a.3mf", Data([1]), .damaged),
            ("a.pdf", Data([1]), .type), ("a.stl", Data(), .empty),
        ])
        func refuses(name: String, data: Data, problem: UploadProblem) async throws {
            let (app, upload) = try await start()
            try await select(app, upload, file(name, data))
            #expect(upload.state.problem == problem)
            app.perform("startUpload")
            #expect(upload.state.phase == .ready)
            #expect(await uploads(app).isEmpty)
        }

        @Test("The app corrects a name that the server does not accept")
        func name() async throws {
            let (app, upload) = try await start()
            try await select(app, upload, file("Part?.stl"))
            #expect(upload.state.name == "Part_.stl")
            #expect(upload.state.hasNewName)
            app.perform("startUpload")
            await finish(app, upload)
            let files = try #require(app.app.main?.library)
            await app.until("the library has the file") {
                files.state.content.files.contains { $0.filename == "Part_.stl" }
            }
        }

        @Test("A folder without write access needs a different folder")
        func readOnly() async throws {
            let (app, upload) = try await start { await $0.setReadOnly(folder: 2) }
            app.perform("openFolder", id: 2)
            try await select(app, upload, file("a.stl"))
            #expect(upload.state.isFolderReadOnly)
            #expect(!upload.state.canStart)
            app.perform("selectFolder", id: 1)
            #expect(upload.state.canStart)
        }

        @Test("The app shows the file with the same content")
        func same() async throws {
            let (app, upload) = try await start()
            let url = try file("a.stl")
            await select(app, upload, url)
            app.perform("startUpload")
            await finish(app, upload)
            let first = try #require(upload.state.uploaded)
            #expect(upload.state.sameAs == nil)
            await select(app, upload, url)
            app.perform("startUpload")
            await finish(app, upload)
            #expect(upload.state.sameAs == first)
            app.perform("openSame")
            let library = try #require(app.app.main?.library)
            await app.until("the first file is open") { library.state.opened == first }
        }

        @Test("A stop ends the transfer, and the file stays selected")
        func stops() async throws {
            let (app, upload) = try await start()
            try await select(app, upload, file("a.stl"))
            app.perform("startUpload")
            await app.until("the upload runs") { upload.state.isBusy }
            await app.clock.advance(1)
            #expect(upload.state.progress > 0)
            app.perform("stopUpload")
            await app.clock.advance(5)
            #expect(upload.state.phase == .ready)
            #expect(upload.state.failure == nil)
            #expect(await uploads(app).isEmpty)
        }

        @Test("After a lost answer, the app finds the file and sends it one time only")
        func lostAnswer() async throws {
            let (app, upload) = try await start { await $0.loseNextUploadAnswer() }
            try await select(app, upload, file("a.stl"))
            app.perform("startUpload")
            await finish(app, upload)
            #expect(upload.state.phase == .done)
            #expect(upload.state.failure == nil)
            #expect(await uploads(app).count == 1)
        }

        @Test("After a lost connection, the app says that the file did not arrive")
        func notArrived() async throws {
            let (app, upload) = try await start { await $0.breakNextUpload() }
            try await select(app, upload, file("a.stl"))
            app.perform("startUpload")
            await finish(app, upload)
            #expect(upload.state.failure == .notArrived)
            #expect(await uploads(app).isEmpty)
            app.perform("startUpload")
            await finish(app, upload)
            #expect(upload.state.phase == .done)
        }

        @Test("A size limit has its own reason")
        func tooLarge() async throws {
            let (app, upload) = try await start { await $0.limitUploads(to: 3) }
            try await select(app, upload, file("a.stl"))
            app.perform("startUpload")
            await finish(app, upload)
            #expect(upload.state.failure == .tooLarge)
        }

        @Test("A file from a different app waits for the sign-in and for the start by the person")
        func openWith() async throws {
            let app = await Driver(signedIn: false)
            let url = try file("Gift.3mf")
            app.perform("openWith", .object(["path": .string(url.path)]))
            #expect(app.screen == "connection")
            app.perform("startDemo")
            await app.until("the dialog is open") { app.app.main?.upload.state.phase == .ready }
            #expect(app.app.main?.state.section == .models)
            #expect(app.screen == "upload")
            #expect(app.app.main?.upload.state.name == "Gift.3mf")
        }

        @Test("The app deletes the copy of the system, and it does not touch a file of the person")
        func copies() async throws {
            let (app, upload) = try await start()
            let (own, copy) = try (file("own.stl"), file("copy.stl"))
            upload.send(.select(PickedFile(url: copy, isCopy: true)))
            await app.until("the app read the file") { upload.state.phase == .ready }
            await select(app, upload, own)
            #expect(!FileManager.default.fileExists(atPath: copy.path))
            app.perform("closeUpload")
            #expect(FileManager.default.fileExists(atPath: own.path))
        }

        @Test("The introspection does not show the path of the file")
        func privacy() async throws {
            let (app, upload) = try await start()
            let url = try file("a.stl")
            await select(app, upload, url)
            let folder = url.deletingLastPathComponent().lastPathComponent
            #expect(!String(describing: app.state).contains(folder))
        }
    }
}
