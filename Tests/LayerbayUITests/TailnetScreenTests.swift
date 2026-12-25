#if os(macOS)
    import BambuddyAPI
    @testable import BambuddyCore
    import Foundation
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        private struct NoTailnet: TailnetAccess {
            var network: TailnetNetwork?

            func join(host _: String, control _: URL?) -> AsyncStream<TailnetStatus> {
                AsyncStream { $0.finish() }
            }

            func leave() async {}
        }

        @Test func tailnet() async throws {
            var services = AppServices(store: MemorySessionStore())
            services.tailnet = NoTailnet()
            let app = AppModel(services: services)
            app.send(.start)
            let connection = try #require(app.connection)
            connection.send(.setAddress("https://home-nas.example.ts.net:8449"))
            connection.tailnet?.send(.setOwnControl(true))
            let size = CGSize(width: 393, height: 1250)
            try await draw(
                "tailnet", size, ConnectionView(store: Store.of(connection), tailnet: connection.tailnet),
            )
            app.close()

            let address = try #require(ServerAddress("https://home-nas.example.ts.net:8449"))
            let session = SavedSession(address: address, credential: Credential.none, name: "Home")
            services.tailnet = NoTailnet(network: TailnetNetwork())
            let client = BambuddyClient(address: address, credential: Credential.none, transport: services.transport)
            let settings = SettingsModel(session: session, client: client, services: services) {}
            try await draw(
                "settings-tailnet", size, SettingsView(store: Store.of(settings), tailnet: settings.tailnet) {},
            )
            settings.close()
        }
    }
#endif
