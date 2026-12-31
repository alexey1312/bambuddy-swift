import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Layers")
    struct LayersModelTests {
        /// 201 is a vase without supports, 207 has two plates, supports and two filaments.
        private func open(_ file: Int = 207, prepare: (DemoServer) async -> Void = { _ in }) async -> Driver {
            let app = await Driver(prepare: prepare)
            app.open("models")
            app.perform("selectModelsPage", .object(["page": .string("library")]))
            await app.until("the library is loaded") { app.state["hasLoaded"] == .bool(true) }
            app.perform("openFile", id: file)
            app.perform("openLayers")
            await app.until("the layers are open") { app.screen == "layers" }
            return app
        }

        private func ready(_ file: Int = 207) async -> Driver {
            let app = await open(file)
            await app.until("the layers are ready") { app.state["phase"] == .string("ready") }
            return app
        }

        private func layer(_ app: Driver) -> Double? {
            app.state["layer"]?.numberValue
        }

        @Test("The screen starts with all layers of the first plate")
        func start() async {
            let app = await ready()
            #expect(layer(app) == 120)
            #expect(app.state["plate"] == .number(1))
            #expect(app.state["look"] == .string("model"))
            #expect(app.state["plan"]?["filaments"]?.arrayValue?.count == 2)
            #expect(await app.requests("library/files/207/gcode").map { $0.query["plate"] } == ["1"])
        }

        @Test("A file without G-code has no way to the layers")
        func unsliced() async {
            let app = await Driver()
            app.open("models")
            app.perform("selectModelsPage", .object(["page": .string("library")]))
            await app.until("the library is loaded") { app.state["hasLoaded"] == .bool(true) }
            app.perform("openFile", id: 204)
            app.perform("openLayers")
            try? await Task.sleep(for: .milliseconds(30))
            #expect(app.screen == "library")
        }

        @Test("The slider and the steps stay between the first and the last layer")
        func limits() async {
            let app = await ready()
            app.perform("setLayer", .object(["number": .number(12)]))
            #expect(layer(app) == 12)
            app.perform("step", .object(["count": .number(1)]))
            #expect(layer(app) == 13)
            app.perform("setLayer", .object(["number": .number(-4)]))
            app.perform("step", .object(["count": .number(-1)]))
            #expect(layer(app) == 1)
            app.perform("setLayer", .object(["number": .number(9000)]))
            #expect(layer(app) == 120)
        }

        @Test("The first layer shows all its lines from above")
        func first() async {
            let app = await ready()
            app.perform("toggleKind", .object(["kind": .number(0)]))
            app.perform("toggleFilament", id: 0)
            app.perform("showFirstLayer")
            #expect(layer(app) == 1)
            #expect(app.state["look"] == .string("layer"))
            #expect(app.state["hiddenKinds"] == .array([]))
            #expect(app.state["hiddenFilaments"] == .array([]))
        }

        @Test("The supports open their highest layer and are visible")
        func supports() async {
            let app = await ready()
            app.perform("setColoring", .object(["coloring": .string("filament")]))
            app.perform("toggleKind", .object(["kind": .number(Double(LineKind.support.rawValue))]))
            app.perform("showFirstLayer")
            app.perform("showSupports")
            #expect(layer(app) == 95)
            #expect(app.state["coloring"] == .string("kind"))
            #expect(app.state["look"] == .string("model"))
            #expect(app.state["hiddenKinds"] == .array([]))
        }

        @Test("Without supports, the layer stays")
        func noSupports() async {
            let app = await ready(201)
            app.perform("setLayer", .object(["number": .number(7)]))
            app.perform("showSupports")
            #expect(layer(app) == 7)
        }

        @Test("A different plate loads its own layers")
        func plate() async {
            let app = await ready()
            app.perform("selectPlate", id: 2)
            #expect(app.state["phase"] == .string("loading"))
            #expect(app.state["plan"] == nil)
            await app.until("the second plate is ready") { app.state["phase"] == .string("ready") }
            #expect(layer(app) == 25)
        }

        @Test("An error offers a new try")
        func retry() async {
            let app = await open { await $0.fail("library/files/207/gcode", status: 500) }
            await app.until("the error is on the screen") { app.state["phase"] == .string("failed") }
            #expect(app.state["error"]?["kind"] == .string("rejected"))
            await app.server.heal()
            app.perform("retry")
            await app.until("the layers are ready") { app.state["phase"] == .string("ready") }
            #expect(app.state["error"] == nil)
        }

        @Test("An answer without layers has its own text")
        func noLayers() async {
            let app = await open { await $0.fail("library/files/207/gcode", status: 404) }
            await app.until("the error is on the screen") { app.state["phase"] == .string("failed") }
            #expect(app.state["error"]?["kind"] == .string("noLayers"))
        }

        @Test("After a close, no copy of the G-code stays on the device")
        func copies() async {
            let app = await ready()
            app.perform("close")
            #expect(app.screen == "library")
            let copies = try? FileManager.default.contentsOfDirectory(atPath: GCodeFile.folder.path)
            #expect(copies?.isEmpty != false)
        }
    }

    /// A download that a test moves by hand.
    private final class SlowTransport: BambuddyTransport, @unchecked Sendable {
        private let lock = NSLock()
        private var waiting: [String: CheckedContinuation<HTTPResponse, any Error>] = [:]
        private var reports: [String: @Sendable (Int, Int?) -> Void] = [:]
        private var cancelled: Set<String> = []

        func send(_: HTTPRequest) async throws -> HTTPResponse {
            HTTPResponse(status: 200, body: Data(#"{"plates":[{"index":1}]}"#.utf8))
        }

        func download(
            _ request: HTTPRequest, to file: URL, progress: @escaping @Sendable (Int, Int?) -> Void,
        ) async throws -> HTTPResponse {
            let key = request.url.path()
            try Data("part".utf8).write(to: file)
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    lock.withLock {
                        waiting[key] = continuation
                        reports[key] = progress
                    }
                }
            } onCancel: {
                let continuation = lock.withLock {
                    cancelled.insert(key)
                    return waiting.removeValue(forKey: key)
                }
                continuation?.resume(throwing: CancellationError())
            }
        }

        func isWaiting(_ key: String) -> Bool {
            lock.withLock { waiting.keys.contains { $0.hasSuffix(key) } }
        }

        func isCancelled(_ key: String) -> Bool {
            lock.withLock { cancelled.contains { $0.hasSuffix(key) } }
        }

        func report(_ received: Int, _ total: Int?) {
            for report in lock.withLock({ Array(reports.values) }) {
                report(received, total)
            }
        }

        func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
            AsyncThrowingStream { $0.finish() }
        }

        func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
            nil
        }
    }

    @MainActor
    @Suite("Download of the layers")
    struct LayersDownloadTests {
        private func until(_ condition: () -> Bool, line: SourceLocation = #_sourceLocation) async {
            for _ in 0 ..< 600 where !condition() {
                try? await Task.sleep(for: .milliseconds(3))
            }
            #expect(condition(), sourceLocation: line)
        }

        private func file(_ id: Int) -> LayersFile {
            LayersFile(origin: .library, source: .file(id), name: "File \(id)")
        }

        @Test("The progress goes up, a close stops the download, and a new file gets nothing from the old one")
        func close() async throws {
            let transport = SlowTransport()
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            let model = LayersModel(client: BambuddyClient(
                address: address, credential: Credential.none, transport: transport,
            ))
            model.receive(.open(file(1)))
            await until { transport.isWaiting("files/1/gcode") }
            transport.report(12_000_000, 30_000_000)
            await until { model.state.received == 12_000_000 }
            #expect(model.state.progress == 0.4)
            transport.report(9_000_000, 30_000_000)
            try await Task.sleep(for: .milliseconds(10))
            #expect(model.state.received == 12_000_000)

            model.receive(.open(file(2)))
            await until { transport.isCancelled("files/1/gcode") && transport.isWaiting("files/2/gcode") }
            #expect(model.state.received == 0)
            #expect(model.state.phase == .loading)
            #expect(model.state.file?.name == "File 2")

            model.send(.close)
            await until { transport.isCancelled("files/2/gcode") }
            transport.report(20_000_000, 30_000_000)
            try await Task.sleep(for: .milliseconds(20))
            #expect(model.state == LayersState())
        }
    }
}
