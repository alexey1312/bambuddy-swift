import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("The menu bar of a Mac")
    struct MenuBarTests {
        private func menu(_ prepare: (DemoServer) async -> Void = { _ in }) async throws -> (Driver, MenuBarModel) {
            let app = await Driver(prepare: prepare)
            let menu = try #require(app.app.main?.menuBar)
            await app.until("the menu has the printers") { menu.state.hasLoaded }
            return (app, menu)
        }

        @Test("A printer that needs a person is more important than a print")
        func headline() async throws {
            let (app, menu) = try await menu()
            // The printer "Office" waits for filament.
            #expect(menu.state.headline == .problem)
            await app.server.change(printer: 3) {
                $0.activity = .idle
                $0.job = nil
                $0.problem = nil
            }
            await app.until("the print is the headline") { menu.state.headline == .print(percent: 46) }
        }

        @Test("A pause and a resume change the print")
        func pause() async throws {
            let (app, menu) = try await menu()
            func status() throws -> PrinterStatus {
                try #require(menu.state.printers.first { $0.id == 1 }?.status)
            }
            #expect(try menu.state.button(for: status()) == .pause)
            app.perform("pauseInMenu", id: 1)
            #expect(menu.state.busy == 1)
            await app.until("the print pauses") { (try? menu.state.button(for: status())) == .resume }
            await app.until("the command ends") { menu.state.busy == nil }
            app.perform("resumeInMenu", id: 1)
            await app.until("the print continues") { (try? menu.state.button(for: status())) == .pause }
        }

        @Test("A print without filament needs a person and has no button to continue")
        func filament() async throws {
            let (_, menu) = try await menu()
            let office = try #require(menu.state.printers.first { $0.printer.name == "Office" })
            #expect(menu.state.button(for: office.status) == .open)
            let studio = try #require(menu.state.printers.first { $0.printer.name == "Studio" })
            #expect(menu.state.button(for: studio.status) == nil)
        }

        @Test("A refused command shows its reason")
        func refusal() async throws {
            let (app, menu) = try await menu { await $0.fail("printers/1/print/pause", status: 403) }
            app.perform("pauseInMenu", id: 1)
            await app.until("the reason is there") { menu.state.error?.kind == .forbidden }
            #expect(menu.state.busy == nil)
        }

        @Test("Only a Mac has the switch, and the item is off at first")
        func choice() async {
            let app = await Driver()
            #expect(app.app.main?.settings.state.hasMenuBar == nil)
            var services = AppServices(transport: app.server, store: app.store, preferences: app.preferences)
            services.hasMenuBar = true
            let mac = AppModel(services: services)
            mac.send(.start)
            #expect(mac.state.hasMenuBar == false)
            mac.main?.settings.send(.setMenuBar(true))
            await app.until("the item is on") { mac.state.hasMenuBar }
            #expect(app.preferences.loadMenuBar())
            mac.close()
        }
    }
}
