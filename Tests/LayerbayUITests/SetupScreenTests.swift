#if os(macOS)
    import BambuddyAPI
    @testable import BambuddyCore
    import BambuddyDemo
    import Foundation
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        private static let form = CGSize(width: 440, height: 760)

        /// The parts of "Add a printer": search, form, sign-in, missing right, result.
        @Test func printerSetup() async throws {
            let app = try await demo()
            let setup = try #require(app.main?.setup)
            setup.send(.open)
            try await wait { setup.state.isSearching }
            try await wait { !setup.state.found.isEmpty }
            try await draw("setup-search", Self.form, PrinterSetupView(setup))
            let printer = try #require(setup.state.found.first { !$0.isAdded })
            setup.send(.select(printer.id))
            setup.send(.setCode("12345678"))
            try await draw("setup-form", Self.form, PrinterSetupView(setup))
            setup.receive(.result(.problem(.wrongCode)))
            try await draw("setup-code", Self.form, PrinterSetupView(setup))
            setup.send(.setCode("12345678"))
            setup.receive(.result(.problem(.noAnswer)))
            try await draw("setup-no-answer", Self.form, PrinterSetupView(setup))
            setup.send(.submit)
            setup.receive(.second(8))
            try await draw("setup-check", Self.form, PrinterSetupView(setup))
            app.close()
        }

        /// The form with large text and by hand, the result and the missing right.
        @Test func printerSetupResult() async throws {
            let app = try await demo()
            let setup = try #require(app.main?.setup)
            setup.send(.open)
            try await wait { setup.state.found.contains { !$0.isAdded } }
            try setup.send(.select(#require(setup.state.found.first { !$0.isAdded }).id))
            setup.send(.setCode("12345678"))
            try await draw(
                "setup-large", CGSize(width: 393, height: 852),
                PrinterSetupView(setup).environment(\.dynamicTypeSize, .accessibility2),
            )
            setup.send(.editDetails)
            try await draw("setup-by-hand", Self.form, PrinterSetupView(setup))
            setup.receive(.result(.added(id: 4, warnings: [])))
            try await draw("setup-done", Self.form, PrinterSetupView(setup))
            setup.receive(.result(.added(id: 4, warnings: [.files, .camera])))
            try await draw("setup-added", Self.form, PrinterSetupView(setup))
            setup.receive(.account(.noRight))
            try await draw("setup-no-right", Self.form, PrinterSetupView(setup))
            app.close()
        }

        /// A server in a container: the subnet, an incorrect one, and a search without a printer.
        @Test func printerSetupInContainer() async throws {
            let app = try await demo()
            let setup = try #require(app.main?.setup)
            setup.send(.open)
            try await wait { setup.state.isSearching }
            setup.send(.stopSearch)
            setup.receive(.place(.success(SearchPlace(isContainer: true, networks: ["192.168.1.0/24"]))))
            try await draw("setup-container", Self.form, PrinterSetupView(setup))
            setup.send(.setSubnet("192.168"))
            setup.send(.search)
            try await draw("setup-subnet", Self.form, PrinterSetupView(setup))
            setup.receive(.place(.success(SearchPlace(isContainer: true, networks: ["192.168.1.0/24"]))))
            setup.send(.search)
            setup.receive(.searchEnded(nil))
            setup.receive(.found([]))
            try await draw("setup-nothing", Self.form, PrinterSetupView(setup))
            app.close()
        }

        /// The sign-in next to an API key, and the account in the settings.
        @Test func accountNextToKey() async throws {
            let address = try #require(ServerAddress("192.168.1.20:8000"))
            let services = AppServices(store: MemorySessionStore())
            services.store.saveAccount(
                SavedAccount(address: address, username: "admin", token: nil, isLocked: true),
            )
            let account = AccountModel(address: address, services: services)
            try await draw(
                "setup-account", CGSize(width: 393, height: 300), AccountSection(store: Store.of(account)).padding(24),
            )
            account.receive(.expired)
            try await draw(
                "setup-sign-in", CGSize(width: 393, height: 560),
                AccountForm(store: Store.of(account), server: "192.168.1.20:8000").padding(24),
            )
            account.close()
        }

        private func wait(_ condition: () -> Bool) async throws {
            for _ in 0 ..< 200 where !condition() {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(condition())
        }
    }
#endif
