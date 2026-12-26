import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

#if os(macOS)
    /// The first sign-in on an Apple TV must pass, also with a slow network or an interruption.
    @MainActor
    @Suite("First sign-in on an Apple TV")
    struct PairingRepeatTests {
        /// The first requests get no answer.
        final class SleepyServer: BambuddyTransport, @unchecked Sendable {
            private let lock = NSLock()
            private var failures: Int
            private let error: APIError
            private let delay: Double
            private(set) var requests = 0
            private let server = DemoServer()

            init(failures: Int, error: APIError = .unreachable, delay: Double = 0) {
                self.failures = failures
                self.error = error
                self.delay = delay
            }

            func send(_ request: HTTPRequest) async throws -> HTTPResponse {
                let fails = lock.withLock {
                    requests += 1
                    failures -= 1
                    return failures >= 0
                }
                try await Task.sleep(for: .seconds(delay))
                if fails { throw error }
                return try await server.send(request)
            }

            func webSocket(_ url: URL) -> AsyncThrowingStream<String, any Error> {
                server.webSocket(url)
            }

            func imageStream(_ request: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
                server.imageStream(request)
            }
        }

        /// A clock without a wait. A long sleep stays, because it is the limit of a request.
        struct QuickClock: AppClock {
            func now() -> Date {
                Date()
            }

            func sleep(_ seconds: Double) async throws {
                try await Task.sleep(for: .seconds(seconds > 5 ? seconds : 0))
            }
        }

        /// The address of the Apple TV in its network. It can come later.
        final class Network: @unchecked Sendable {
            private let lock = NSLock()
            private var value: String?

            init(_ value: String?) {
                self.value = value
            }

            var address: String? {
                get { lock.withLock { value } }
                set { lock.withLock { value = newValue } }
            }
        }

        func until(_ what: Comment, _ isTrue: () -> Bool) async {
            for _ in 0 ..< 500 where !isTrue() {
                try? await Task.sleep(for: .milliseconds(10))
            }
            #expect(isTrue(), what)
        }

        func television(
            _ transport: any BambuddyTransport = DemoServer(), network: Network = Network("127.0.0.1"),
        ) throws -> (AppModel, ConnectionModel) {
            var services = AppServices(transport: transport, store: MemorySessionStore(), clock: QuickClock())
            services.pairingHost = LocalPairingHost(pause: 0.02) { network.address }
            let app = AppModel(services: services)
            app.send(.start)
            let connection = try #require(app.connection)
            connection.send(.showCode(true))
            return (app, connection)
        }

        func code(_ connection: ConnectionModel) async throws -> PairingOffer {
            await until("the code is visible") { connection.state.offer != nil }
            return try #require(connection.state.offer)
        }

        func session() throws -> SavedSession {
            try SavedSession(
                address: #require(ServerAddress("http://home-nas.example.ts.net:8000")),
                credential: .apiKey("test-value"), name: "Home",
            )
        }

        @Test("The code from before an interruption still works")
        func interruption() async throws {
            let (app, connection) = try television()
            let offer = try await code(connection)
            connection.send(.showCode(false))
            try await Task.sleep(for: .milliseconds(100))
            connection.send(.showCode(true))
            try await Task.sleep(for: .milliseconds(200))
            #expect(connection.state.offer == offer)
            #expect(try await LocalPairingSender().send(session(), to: offer) == .accepted)
            await until("the printers are open") { app.main != nil }
            app.close()
        }

        @Test("A second start of the same code changes nothing")
        func sameCode() async throws {
            let (app, connection) = try television()
            let offer = try await code(connection)
            connection.send(.showCode(true))
            try await Task.sleep(for: .milliseconds(100))
            #expect(connection.state.offer == offer)
            app.close()
        }

        @Test("The first try passes when a tunnel starts slowly")
        func slowTunnel() async throws {
            let (app, connection) = try television(SleepyServer(failures: 2))
            #expect(try await LocalPairingSender().send(session(), to: code(connection)) == .accepted)
            await until("the printers are open") { app.main != nil }
            app.close()
        }

        @Test("After three tries the Apple TV does not reach the server, and it keeps its code")
        func threeTries() async throws {
            let server = SleepyServer(failures: 10)
            let (app, connection) = try television(server)
            let offer = try await code(connection)
            #expect(try await LocalPairingSender().send(session(), to: offer) == .unreachable)
            #expect(server.requests == 3)
            await until("the screen shows the answer") { connection.state.pairingAnswer == .unreachable }
            #expect(!connection.state.isChecking)
            #expect(connection.state.offer == offer)
            app.close()
        }

        @Test("A refused sign-in gets no second try")
        func refused() async throws {
            let server = SleepyServer(failures: 10, error: .unauthorized)
            let (app, connection) = try television(server)
            #expect(try await LocalPairingSender().send(session(), to: code(connection)) == .refused)
            #expect(server.requests == 1)
            app.close()
        }

        @Test("The phone gets no “accepted” when the Apple TV stopped during the check")
        func stopDuringCheck() async throws {
            let (app, connection) = try television(SleepyServer(failures: 0, delay: 0.3))
            let offer = try await code(connection)
            let session = try session()
            async let answer = LocalPairingSender().send(session, to: offer)
            await until("the check is visible") { connection.state.isChecking }
            connection.send(.showCode(false))
            #expect(await answer == .noAnswer)
            #expect(app.main == nil)
            #expect(!connection.state.isChecking)
            app.close()
        }

        @Test("The code appears when the network comes")
        func network() async throws {
            let network = Network(nil)
            let (app, connection) = try television(network: network)
            await until("the screen says that there is no network") { !connection.state.hasNetwork }
            #expect(connection.state.offer == nil)
            network.address = "127.0.0.1"
            _ = try await code(connection)
            #expect(connection.state.hasNetwork)
            app.close()
        }

        @Test("The next sign-in has a new code")
        func newCode() async throws {
            let host = LocalPairingHost(pause: 0.02) { "127.0.0.1" }
            func next() async -> PairingOffer? {
                for await event in host.listen(check: { _ in .accepted }) {
                    guard case let .offer(offer) = event else { continue }
                    return offer
                }
                return nil
            }
            let first = try #require(await next())
            #expect(await next()?.key == first.key)
            let events = host.listen { _ in .accepted }
            var isSignedIn = false
            for await event in events {
                if case let .offer(offer) = event {
                    let session = try session()
                    Task { await LocalPairingSender().send(session, to: offer) }
                } else if case .signedIn = event {
                    isSignedIn = true
                    break
                }
            }
            #expect(isSignedIn)
            #expect(await next()?.key != first.key)
        }

        @Test("A closed port gives an answer soon")
        func closedPort() async throws {
            let (app, connection) = try television()
            let offer = try await code(connection)
            app.close()
            try await Task.sleep(for: .milliseconds(100))
            let start = ContinuousClock.now
            #expect(try await LocalPairingSender().send(session(), to: offer) == .noAnswer)
            #expect(ContinuousClock.now - start < .seconds(3))
        }

        @Test("The form for an address is a second page, and “Back” closes it")
        func form() throws {
            let (app, connection) = try television()
            #expect(!connection.state.isFormOpen)
            connection.send(.showForm(true))
            #expect(connection.state.isFormOpen)
            connection.send(.back)
            #expect(!connection.state.isFormOpen)
            app.close()
        }
    }
#endif
