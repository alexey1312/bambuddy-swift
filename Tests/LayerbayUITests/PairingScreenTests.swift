#if os(macOS)
    import BambuddyAPI
    @testable import BambuddyCore
    import Foundation
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        private struct FarTelevision: PairingSender {
            func send(_: SavedSession, to _: PairingOffer) async -> PairingAnswer {
                .unreachable
            }
        }

        private struct Television: PairingHost {
            let offer: PairingOffer

            func listen(
                check _: @escaping @Sendable (SavedSession) async -> PairingAnswer,
            ) -> AsyncStream<PairingEvent> {
                AsyncStream { $0.yield(.offer(offer)) }
            }
        }

        @Test func pairing() async throws {
            let offer = PairingOffer(host: "192.168.1.5", port: 51000, key: Data(repeating: 7, count: 32))
            let address = try #require(ServerAddress("https://home-nas.example.ts.net:8449"))
            let session = SavedSession(address: address, credential: Credential.none, name: "Home")
            let size = CGSize(width: 480, height: 760)
            let model = PairingModel(offer: offer, session: session, sender: FarTelevision()) {}
            try await draw("pairing", size, PairingView(store: Store.of(model)))
            model.close()
            let empty = PairingModel(offer: offer, session: nil, sender: FarTelevision()) {}
            try await draw("pairing-empty", size, PairingView(store: Store.of(empty)))
            empty.close()

            var services = AppServices(store: MemorySessionStore())
            services.pairingHost = Television(offer: offer)
            let app = AppModel(services: services)
            app.send(.start)
            let connection = try #require(app.connection)
            connection.send(.showCode(true))
            try await draw("pairing-tv", CGSize(width: 1920, height: 1080), ConnectionView(store: Store.of(connection)))
            #expect(connection.state.offer == offer)
            app.close()
        }
    }
#endif
