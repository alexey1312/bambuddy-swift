import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Checks of the printer")
    struct PrintCheckTests {
        private func open(_ id: Int = 1) async throws -> (Driver, PrinterDetailModel) {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.perform("openPrinter", id: id)
            let model = try #require(app.app.main?.printers.detail)
            model.send(.openPanel(.checks))
            return (app, model)
        }

        /// The app reads the status of all printers, as it does each 30 seconds.
        private func read(_ app: Driver) {
            app.app.main?.printers.send(.refresh)
        }

        private func sent(_ app: Driver) async -> [[String: String]] {
            await app.requests("printers/1/print-options").map(\.query)
        }

        @Test("A check goes off with the sensitivity of the person, and only a later status confirms it")
        func off() async throws {
            let (app, model) = try await open()
            await app.server.change(printer: 1) { $0.checks.set(sensitivity: "high") }
            read(app)
            await app.until("the sensitivity is there") { model.state.status.checks?.sensitivity == .high }
            model.send(.setCheck(.spaghetti, false))
            #expect(!model.state.isOn(.spaghetti))
            await app.until("the server has the command") { await sent(app).count == 1 }
            #expect(await sent(app) == [
                ["module_name": "spaghetti_detector", "enabled": "false", "sensitivity": "high"],
            ])
            read(app)
            await app.until("the wish is in the status") { model.state.status.checks?.spaghetti == false }
            #expect(model.state.isChanging(.spaghetti))
            #expect(model.state.successes == 0)
            await app.clock.advance(4)
            await app.until("the printer reports") { await app.requests("printers/1/refresh-status").count == 1 }
            #expect(model.state.isChanging(.spaghetti))
            await app.clock.advance(2)
            await app.until("the change is complete") { model.state.command == nil }
            #expect(model.state.successes == 1)
            #expect(model.state.error == nil)
            #expect(model.state.status.checks?.spaghetti == false)
        }

        @Test("The sensitivity goes with the check, and a check that is off has none")
        func sensitivity() async throws {
            let (app, model) = try await open()
            await app.until("the checks are there") { model.state.status.checks != nil }
            model.send(.setSensitivity(.low))
            #expect(model.state.sensitivity == .low)
            await app.until("the server has the command") { await sent(app).count == 1 }
            #expect(await sent(app) == [["module_name": "spaghetti_detector", "enabled": "true", "sensitivity": "low"]])
            await app.clock.advance(4)
            await app.clock.advance(2)
            await app.until("the change is complete") { model.state.command == nil }
            model.send(.setSensitivity(.low))
            #expect(model.state.command == nil)
            await app.server.change(printer: 1) { $0.checks.set(spaghetti: false) }
            read(app)
            await app.until("the check is off") { model.state.status.checks?.spaghetti == false }
            model.send(.setSensitivity(.high))
            #expect(model.state.command == nil)
            #expect(await sent(app).count == 1)
        }

        @Test("The printer goes back to its value, and the app says so")
        func refused() async throws {
            let (app, model) = try await open()
            await app.server.change(printer: 1) { $0.checks.refuses = true }
            await app.until("the checks are there") { model.state.status.checks != nil }
            model.send(.setCheck(.firstLayer, false))
            await app.until("the server has the command") { await sent(app).count == 1 }
            read(app)
            await app.until("the wish is in the status") { model.state.status.checks?.firstLayer == false }
            await app.clock.advance(4)
            await app.clock.advance(2)
            await app.until("the app gives the reason") { model.state.error?.kind == .checkRefused }
            #expect(model.state.isOn(.firstLayer))
            #expect(model.state.command == nil)
            #expect(model.state.successes == 0)
        }

        @Test("A pause does not wait for a check")
        func pause() async throws {
            let (app, model) = try await open()
            await app.until("the checks are there") { model.state.status.checks != nil }
            model.send(.setCheck(.firstLayer, false))
            app.perform("pause")
            await app.until("the print pauses") { model.state.status.phase == .paused }
            await app.clock.advance(4)
            await app.clock.advance(2)
            #expect(model.state.error == nil)
            #expect(model.state.command == nil)
        }

        @Test("A message without the checks keeps the known ones")
        func messages() async throws {
            let (app, model) = try await open()
            await app.until("the checks are there") { model.state.status.checks != nil }
            await app.server.change(printer: 1) { $0.isLightOn = false }
            await app.until("the message is there") { model.state.status.isLightOn == false }
            #expect(model.state.status.checks?.firstLayer == true)
        }

        @Test("An offline printer takes no change")
        func offline() async throws {
            let (app, model) = try await open()
            await app.server.change(printer: 1) { $0.activity = .offline }
            await app.until("the printer is offline") { model.state.status.phase == .offline }
            #expect(model.state.panel == nil)
            model.send(.openPanel(.checks))
            #expect(model.state.panel == nil)
            model.send(.setCheck(.firstLayer, false))
            #expect(model.state.command == nil)
            #expect(await sent(app).isEmpty)
        }
    }
}
