import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

/// Holds the answers of some requests. The demo server gets each request at once.
private final class Gate: BambuddyTransport, @unchecked Sendable {
    let server: DemoServer
    private let lock = NSLock()
    private var held: Set<String> = []
    private var done: Set<String> = []
    /// The requests whose answer the app has.
    var passed: Set<String> { lock.withLock { done } }
    init(_ server: DemoServer) { self.server = server }
    func hold(_ key: String) { lock.withLock { _ = held.insert(key) } }
    func release(_ key: String) { lock.withLock { _ = held.remove(key) } }
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let path = request.url.path()
        let key = "\(request.method) " + (path.components(separatedBy: "/api/v1/").last ?? path)
        let answer = try await server.send(request)
        while lock.withLock({ held.contains { key.hasPrefix($0) } }) { try await Task.sleep(for: .milliseconds(3)) }
        lock.withLock { _ = done.insert(key) }
        return answer
    }

    func webSocket(_ url: URL) -> AsyncThrowingStream<String, any Error> { server.webSocket(url) }
    func imageStream(_ request: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? { server.imageStream(request) }
}

@MainActor
@Suite("Late answers")
struct LateAnswerTests {
    private func until(_ what: String, _ condition: @MainActor () -> Bool) async {
        // At the start, all suites run together, and one step can take more than 3 seconds.
        let end = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < end {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(3))
        }
        Issue.record("Not in time: \(what)")
    }

    private func launch() async throws -> (MainModel, Gate, TestClock, AppModel) {
        let clock = TestClock()
        let gate = Gate(DemoServer(now: { clock.now() }, sleep: { try await clock.sleep($0) }))
        let session = SavedSession(address: ServerAddress("bambuddy.local:8000")!, credential: Credential.none)
        let app = AppModel(services: AppServices(
            transport: gate, store: MemorySessionStore(session), preferences: MemoryPreferenceStore(), clock: clock,
            notifier: nil, push: nil, open: { _ in },
        ))
        app.send(.start)
        await until("the printers are loaded") { app.main?.printers.state.hasLoaded == true }
        return try (#require(app.main), gate, clock, app)
    }

    private func posts(_ gate: Gate, _ path: String) async -> Int {
        await gate.server.log.count { $0.method == "POST" && $0.path.hasSuffix(path) }
    }

    private func sliceFirstModel(_ main: MainModel, _ app: AppModel) async {
        app.send(.openShared("https://makerworld.com/en/models/10001"))
        await until("card 1") { main.importer.state.step == .card }
        main.importer.send(.save)
        await until("saved 1") { main.importer.state.hasSlicer == true }
        main.importer.send(.slice)
        await until("presets") { main.importer.state.slice?.canSlice == true }
        main.importer.send(.confirmSlice)
    }

    @Test("A second shared model never offers the file of the first one")
    func shareWhileSlicing() async throws {
        let (main, gate, clock, app) = try await launch()
        await sliceFirstModel(main, app)
        await until("the job runs") { main.importer.state.isSlicing }
        app.send(.openShared("https://makerworld.com/en/models/10002"))
        await until("card 2") { main.importer.state.step == .card && main.importer.state.card?.link.model == 10002 }
        main.importer.send(.save)
        await until("saved 2") { main.importer.state.step == .saved && main.importer.state.hasSlicer == true }
        for _ in 0 ..< 5 { await clock.advance(2) }
        #expect(main.importer.state.file?.name == "Mushroom lamp.3mf")
        #expect(main.importer.state.sliced == nil)
        // The first model still has one job, and nobody can print it from this card.
        #expect(await posts(gate, "/slice") == 1)
        main.importer.send(.slice)
        #expect(main.importer.state.slice != nil)
    }

    @Test("A second tap before the answer gives no second slice job")
    func doubleSlice() async throws {
        let (main, gate, _, app) = try await launch()
        gate.hold("POST library/files/300/slice")
        await sliceFirstModel(main, app)
        await until("the server has job 1") { main.importer.state.isBusy }
        main.importer.send(.slice)
        #expect(main.importer.state.slice == nil)
        gate.release("POST library/files/300/slice")
        await until("the job runs") { main.importer.state.isSlicing }
        #expect(await posts(gate, "/slice") == 1)
    }

    @Test("A late answer to a removal keeps the file that is open")
    func removal() async throws {
        let (main, gate, _, _) = try await launch()
        main.send(.selectSection(.models))
        await until("library") { main.library.state.hasLoaded }
        gate.hold("DELETE library/files")
        main.library.send(.openFile(202))
        main.library.send(.requestRemoval)
        main.library.send(.confirmRemoval)
        main.library.send(.closeFile)
        main.library.send(.openFile(207))
        try await Task.sleep(for: .milliseconds(50))
        gate.hold("GET library/files")
        gate.release("DELETE library/files")
        await until("the answer") { !main.library.state.isRemoving }
        #expect(main.library.state.opened == 207)
        #expect(main.library.state.content.files.contains { $0.id == 207 })
        #expect(!main.library.state.content.files.contains { $0.id == 202 })
        gate.release("GET library/files")
    }

    @Test("A late error of a removal is in the list, not on the page of a different file")
    func removalError() async throws {
        let (main, gate, _, _) = try await launch()
        main.send(.selectSection(.models))
        await until("library") { main.library.state.hasLoaded }
        await gate.server.fail("library/files/202", status: 409, body: #"{"detail":"In use"}"#)
        gate.hold("DELETE library/files")
        main.library.send(.openFile(202))
        main.library.send(.requestRemoval)
        main.library.send(.confirmRemoval)
        main.library.send(.closeFile)
        main.library.send(.openFile(207))
        gate.release("DELETE library/files")
        await until("the answer") { !main.library.state.isRemoving }
        #expect(main.library.state.opened == 207)
        #expect(main.library.state.error == nil)
        // A wide screen shows the list next to the file.
        #expect(main.library.state.removalError?.reason == "In use")
        main.library.send(.closeFile)
        #expect(main.library.state.error?.reason == "In use")
    }

    @Test("The first list of dryings does not end a drying that is on its way")
    func drying() async throws {
        let (main, gate, _, _) = try await launch()
        main.printers.send(.openPrinter(1))
        let detail = try #require(main.printers.detail)
        gate.hold("GET scheduled-dryings")
        gate.hold("POST scheduled-dryings")
        detail.send(.openPanel(.dryer(0)))
        await until("ready") { detail.state.drying.isReady }
        detail.send(.setDryingDelay(6))
        detail.send(.startDrying)
        try await Task.sleep(for: .milliseconds(50))
        let successes = detail.state.successes
        gate.release("GET scheduled-dryings")
        await until("the list is there") { gate.passed.contains("GET scheduled-dryings") }
        try await Task.sleep(for: .milliseconds(50))
        #expect(detail.state.isPlanning)
        #expect(detail.state.drying.delay == 6)
        #expect(detail.state.successes == successes)
        detail.send(.startDrying)
        gate.release("POST scheduled-dryings")
        await until("the drying is planned") { !detail.state.isPlanning }
        #expect(detail.state.planned.count == 1)
        #expect(detail.state.successes == successes + 1)
        #expect(await posts(gate, "scheduled-dryings") == 1)
        #expect(await posts(gate, "drying/start") == 0)
    }
}
