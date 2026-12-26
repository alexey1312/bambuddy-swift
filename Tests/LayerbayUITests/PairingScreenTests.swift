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
            // After the answer "unreachable" the phone asks for a different address.
            let far = PairingModel(offer: offer, session: session, sender: FarTelevision()) {}
            far.send(.send)
            while far.state.answer == nil {
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(far.state.asksAddress)
            try await draw("pairing-address", size, PairingView(store: Store.of(far)))
            far.close()
        }
    }
#endif
