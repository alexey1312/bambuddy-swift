import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

/// Time that moves only when a test moves it.
final class TestClock: AppClock, @unchecked Sendable {
    private let lock = NSLock()
    private var time = Date(timeIntervalSince1970: 1_800_000_000)
    private var sleepers: [UUID: Sleeper] = [:]
    private var changes = 0

    private struct Sleeper {
        let wake: Date
        let continuation: CheckedContinuation<Void, any Error>
    }

    func now() -> Date {
        lock.withLock { time }
    }

    func sleep(_ seconds: Double) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                add(id, seconds, continuation)
            }
        } onCancel: {
            cancel(id)
        }
    }

    /// Waits until no task starts or ends a sleep for some milliseconds: then all work waits for the time.
    private func settle() async {
        var quiet = 0
        var last = lock.withLock { changes }
        for _ in 0 ..< 200 where quiet < 5 {
            try? await Task.sleep(for: .milliseconds(3))
            let current = lock.withLock { changes }
            quiet = current == last ? quiet + 1 : 0
            last = current
        }
    }

    private func add(_ id: UUID, _ seconds: Double, _ continuation: CheckedContinuation<Void, any Error>) {
        let isCancelled: Bool = lock.withLock {
            guard !Task.isCancelled else { return true }
            changes += 1
            sleepers[id] = Sleeper(wake: time.addingTimeInterval(seconds), continuation: continuation)
            return false
        }
        if isCancelled {
            continuation.resume(throwing: CancellationError())
        }
    }

    private func cancel(_ id: UUID) {
        let sleeper: Sleeper? = lock.withLock { sleepers.removeValue(forKey: id) }
        sleeper?.continuation.resume(throwing: CancellationError())
    }

    private func wake(after step: Double) -> [CheckedContinuation<Void, any Error>] {
        lock.withLock {
            time.addTimeInterval(step)
            let due = sleepers.filter { $0.value.wake <= time }
            for id in due.keys {
                sleepers[id] = nil
            }
            return due.values.map(\.continuation)
        }
    }

    /// Moves the time in steps of one second at most, and lets the woken work run between the steps.
    func advance(_ seconds: Double) async {
        await settle()
        var rest = seconds
        while rest > 0 {
            let step = min(rest, 1)
            rest -= step
            let woken = wake(after: step)
            for continuation in woken {
                continuation.resume()
            }
            if !woken.isEmpty {
                await settle()
            }
        }
    }
}

/// Each request to a real network is an error in a behavior test.
struct ForbiddenTransport: BambuddyTransport {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        Issue.record("A real network request: \(request.url.host() ?? "")")
        throw APIError.unreachable
    }

    func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
        nil
    }
}

/// The addresses that the app opened outside.
@MainActor
final class OpenedLinks {
    var urls: [URL] = []
}

/// Operates the app through the introspection only, as a person uses the screen.
@MainActor
final class Driver {
    let clock: TestClock
    let server: DemoServer
    let store: MemorySessionStore
    let preferences: MemoryPreferenceStore
    let app: AppModel
    let session: IntrospectionSession
    let opened = OpenedLinks()

    /// `signedIn` starts on the printer list; without it, the test starts on the connection screen.
    init(
        signedIn: Bool = true, saved: SavedSession? = nil, forbidsNetwork: Bool = false,
        preferences: MemoryPreferenceStore = MemoryPreferenceStore(), notifier: (any PrintNotifier)? = nil,
        push: PushService? = nil, reader: (any SearchReader)? = nil,
        account: SavedAccount? = nil, lock: (any DeviceLock)? = nil,
        prepare: (DemoServer) async -> Void = { _ in },
    ) async {
        self.preferences = preferences
        let clock = TestClock()
        self.clock = clock
        server = DemoServer(now: { clock.now() }, sleep: { try await clock.sleep($0) })
        let address = ServerAddress("bambuddy.local:8000")!
        let open = SavedSession(address: address, credential: Credential.none)
        store = MemorySessionStore(saved ?? (signedIn ? open : nil))
        store.saveAccount(account)
        let opened = opened
        await prepare(server)
        var services = AppServices(
            transport: forbidsNetwork ? ForbiddenTransport() : server, store: store,
            preferences: preferences, clock: clock, notifier: notifier, push: push,
            open: { opened.urls.append($0) },
        )
        services.searchReader = reader
        services.lock = lock
        app = AppModel(services: services)
        session = IntrospectionSession(app)
        app.send(.start)
        if signedIn {
            await until("the printers are loaded") { self.state["hasLoaded"]?.boolValue == true }
        }
    }

    var screen: String {
        session.screen().name
    }

    var state: JSONValue {
        session.screen().state
    }

    func state(of name: String) -> JSONValue {
        session.state(of: name) ?? .null
    }

    func perform(_ action: String, _ input: JSONValue? = nil, line: SourceLocation = #_sourceLocation) {
        do {
            try session.perform(action, input: input)
        } catch {
            Issue.record("\(error)", sourceLocation: line)
        }
    }

    func perform(_ action: String, id: Int, line: SourceLocation = #_sourceLocation) {
        perform(action, .object(["id": .number(Double(id))]), line: line)
    }

    func perform(_ action: String, text: String, line: SourceLocation = #_sourceLocation) {
        perform(action, .object(["text": .string(text)]), line: line)
    }

    func open(_ section: String) {
        perform("selectSection", .object(["section": .string(section)]))
    }

    /// Opens the site of MakerWorld in the section "Models".
    func openSite() {
        open("models")
        perform("selectModelsPage", .object(["page": .string("makerWorld")]))
    }

    /// Waits for real asynchronous work, two seconds at most. The simulated time does not move.
    func until(
        _ what: String, line: SourceLocation = #_sourceLocation, _ condition: @MainActor () async -> Bool,
    ) async {
        // At the start, all suites run together, and one step can take more than 2 seconds.
        let deadline = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < deadline {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(3))
        }
        Issue.record("Not in time: \(what). The screen is \(screen): \(state)", sourceLocation: line)
    }

    func requests(_ path: String) async -> [DemoServer.Entry] {
        await server.log.filter { $0.path == path }
    }
}

extension JSONValue {
    func names(_ key: String = "name") -> [String] {
        (arrayValue ?? []).compactMap { $0[key]?.stringValue }
    }
}

/// The simulated servers of the tests take an upload as a usual request.
extension BambuddyTransport {
    func upload(
        _ request: HTTPRequest, from file: URL, progress: @escaping @Sendable (Double) -> Void,
    ) async throws -> HTTPResponse {
        var request = request
        request.body = try Data(contentsOf: file)
        progress(1)
        return try await send(request)
    }
}
