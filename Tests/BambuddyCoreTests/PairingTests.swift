import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

@MainActor
@Suite("Sign-in on an Apple TV")
struct PairingTests {
    static let key = Data(repeating: 7, count: 32)

    /// Answers and keeps what it got.
    final class Mailbox: PairingSender, @unchecked Sendable {
        private let lock = NSLock()
        private var sent: [SavedSession] = []
        private var answers: [PairingAnswer]

        init(_ answers: PairingAnswer...) {
            self.answers = answers
        }

        var sessions: [SavedSession] {
            lock.withLock { sent }
        }

        func send(_ session: SavedSession, to _: PairingOffer) async -> PairingAnswer {
            lock.withLock {
                sent.append(session)
                return answers.removeFirst()
            }
        }
    }

    func until(_ what: Comment, _ isTrue: () -> Bool) async {
        for _ in 0 ..< 500 where !isTrue() {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(isTrue(), what)
    }

    func session(_ address: String = "http://192.168.1.20:8000") throws -> SavedSession {
        try SavedSession(address: #require(ServerAddress(address)), credential: .apiKey("test-value"), name: "Home")
    }

    @Test("The link of the code gives the same offer")
    func link() throws {
        let offer = PairingOffer(host: "192.168.1.5", port: 51000, key: Self.key)
        let url = try #require(offer.url)
        #expect(PairingOffer(url) == offer)
        #expect(offer.number.count == 7)
        #expect(PrinterLink.printer(in: url) == nil)
    }

    @Test("A link to a different place is not an offer", arguments: [
        "layerbay://tv?h=8.8.8.8&p=51000&k=KEY", "layerbay://tv?h=evil.example&p=51000&k=KEY",
        "layerbay://tv?h=home&p=51000&k=KEY", "layerbay://tv?h=192.168.1.5&p=0&k=KEY",
        "layerbay://tv?h=192.168.1.5&p=51000&k=07", "layerbay://printer/1", "https://tv?h=192.168.1.5&p=51000&k=KEY",
    ])
    func badLink(_ text: String) throws {
        let key = String(repeating: "07", count: 32)
        #expect(try PairingOffer(#require(URL(string: text.replacingOccurrences(of: "KEY", with: key)))) == nil)
    }

    @Test("The phone sends nothing before the confirmation, and it can try a different address")
    func phone() async throws {
        let mailbox = Mailbox(.unreachable, .accepted)
        var services = try AppServices(transport: DemoServer(), store: MemorySessionStore(session()))
        services.pairingSender = mailbox
        let app = AppModel(services: services)
        app.send(.start)
        app.send(.openPairing(PairingOffer(host: "192.168.1.5", port: 51000, key: Self.key)))
        let pairing = try #require(app.pairing)
        #expect(pairing.state.serverName == "Home")
        #expect(!pairing.state.asksAddress)
        #expect(mailbox.sessions.isEmpty)
        pairing.send(.send)
        await until("the phone has the first answer") { pairing.state.answer == .unreachable }
        pairing.send(.setAddress("10.0.0.2:8000"))
        #expect(pairing.state.answer == nil)
        #expect(pairing.state.asksAddress)
        pairing.send(.send)
        await until("the Apple TV accepted") { pairing.state.answer == .accepted }
        #expect(mailbox.sessions.map(\.address.text) == ["http://192.168.1.20:8000", "http://10.0.0.2:8000"])
        #expect(mailbox.sessions.allSatisfy { $0.isShared == true })
        pairing.send(.close)
        await until("the panel is closed") { app.pairing == nil }
        app.close()
    }

    @Test("A phone without a server gives nothing")
    func phoneWithoutServer() throws {
        let mailbox = Mailbox()
        var services = AppServices(store: MemorySessionStore())
        services.pairingSender = mailbox
        let app = AppModel(services: services)
        app.send(.start)
        app.send(.openPairing(PairingOffer(host: "192.168.1.5", port: 51000, key: Self.key)))
        let pairing = try #require(app.pairing)
        #expect(pairing.state.serverName == nil)
        pairing.send(.send)
        #expect(!pairing.state.isBusy)
        #expect(mailbox.sessions.isEmpty)
        app.close()
    }

    @Test("A sign-out ends the session on the server only for the device that made it", arguments: [true, false])
    func signOut(isShared: Bool) async throws {
        let server = DemoServer()
        let session = try SavedSession(
            address: #require(ServerAddress("192.168.1.20:8000")), credential: .token("test-value"),
            isShared: isShared ? true : nil,
        )
        let app = AppModel(services: AppServices(transport: server, store: MemorySessionStore(session)))
        app.send(.start)
        let settings = try #require(app.main?.settings)
        settings.send(.signOut)
        settings.send(.confirmSignOut)
        await until("the connection screen is open") { app.connection != nil }
        var hasEnded = false
        for _ in 0 ..< 30 where !hasEnded {
            try await Task.sleep(for: .milliseconds(10))
            hasEnded = await server.log.contains { $0.path.hasSuffix("auth/logout") }
        }
        #expect(hasEnded != isShared)
        app.close()
    }

    #if os(macOS)
        func television(_ transport: any BambuddyTransport) async throws
            -> (AppModel, MemorySessionStore, PairingOffer)
        {
            let store = MemorySessionStore()
            var services = AppServices(transport: transport, store: store)
            services.pairingHost = LocalPairingHost(address: "127.0.0.1")
            let app = AppModel(services: services)
            app.send(.start)
            app.connection?.send(.showCode(true))
            await until("the code is visible") { app.connection?.state.offer != nil }
            return try (app, store, #require(app.connection?.state.offer))
        }

        @Test("The Apple TV opens the printers with the session of the phone")
        func exchange() async throws {
            let (app, store, offer) = try await television(DemoServer())
            var shared = try session()
            shared.isShared = true
            #expect(await LocalPairingSender().send(shared, to: offer) == .accepted)
            await until("the printers are open") { app.main != nil }
            #expect(store.load() == shared)
            app.close()
        }

        @Test("The Apple TV keeps its code when it does not reach the server")
        func unreachable() async throws {
            struct Dead: BambuddyTransport {
                func send(_: HTTPRequest) async throws -> HTTPResponse {
                    throw APIError.unreachable
                }

                func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
                    AsyncThrowingStream { $0.finish() }
                }

                func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
                    nil
                }
            }
            let (app, store, offer) = try await television(Dead())
            #expect(try await LocalPairingSender().send(session(), to: offer) == .unreachable)
            #expect(app.connection?.state.offer == offer)
            #expect(store.load() == nil)
            app.close()
        }

        @Test("Data with a different key opens nothing")
        func wrongKey() async throws {
            let (app, store, offer) = try await television(DemoServer())
            let other = PairingOffer(host: offer.host, port: offer.port, key: Self.key)
            #expect(try await LocalPairingSender().send(session(), to: other) == .noAnswer)
            #expect(app.main == nil)
            #expect(store.load() == nil)
            app.close()
        }
    #endif
}
