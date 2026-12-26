import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Calibration")
    struct CalibrationTests {
        private func open(_ id: Int = 2) async throws -> (Driver, PrinterDetailModel, CalibrationModel) {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.perform("openPrinter", id: id)
            let detail = try #require(app.app.main?.printers.detail)
            detail.send(.openPanel(.calibration))
            return (app, detail, detail.calibration)
        }

        private func sent(_ app: Driver, _ id: Int = 2) async -> [[String: String]] {
            await app.requests("printers/\(id)/calibration").map(\.query)
        }

        @Test("The server gets the selected parts after the question, and the page shows each step to the end")
        func complete() async throws {
            let (app, detail, model) = try await open()
            #expect(model.state.parts == [.bedLevel, .vibration, .motorNoise])
            model.send(.confirm)
            #expect(!model.state.isStarting)
            app.perform("requestCalibration")
            #expect(model.state.isAsking)
            app.perform("confirmCalibration")
            #expect(model.state.isStarting)
            await app.until("the server has the command") { await sent(app).count == 1 }
            #expect(await sent(app) == [[
                "bed_leveling": "true", "vibration": "true", "motor_noise": "false", "nozzle_offset": "false",
                "high_temp_heatbed": "false",
            ]])
            await app.until("the calibration is visible") { model.state.isRunning }
            #expect(!model.state.isStarting)
            #expect(model.state.status.calibrationStep == .start)
            // It is not a print of a person.
            #expect(detail.state.status.phase == .busy)
            #expect(detail.state.status.jobName == nil)
            // The socket sends a status each 3 seconds.
            await app.clock.advance(23)
            await app.until("the next step is there") { model.state.status.calibrationStep == .bedLevel }
            await app.clock.advance(20)
            await app.until("the last step is there") { model.state.status.calibrationStep == .vibration }
            await app.clock.advance(22)
            await app.until("it ended") { model.state.hasEnded }
            #expect(detail.state.status.phase == .idle)
            #expect(model.state.error == nil)
        }

        @Test("Without a confirmation or a part, the server gets nothing")
        func cancel() async throws {
            let (app, _, model) = try await open()
            model.send(.request)
            model.send(.cancel)
            model.send(.confirm)
            model.send(.toggle(.bedLevel))
            model.send(.toggle(.vibration))
            // This model has one nozzle.
            model.send(.toggle(.nozzleOffset))
            #expect(model.state.selection.isEmpty)
            model.send(.request)
            #expect(!model.state.isAsking)
            #expect(await sent(app).isEmpty)
        }

        @Test("A printer with a print or a print on its plate does not start")
        func inUse() async throws {
            let (app, _, model) = try await open(1)
            #expect(model.state.obstacle == .inUse)
            model.send(.request)
            #expect(!model.state.isAsking)
            await app.server.change(printer: 1) {
                $0.activity = .finished
                $0.needsClearPlate = true
            }
            await app.until("the print is complete") { model.state.obstacle == .plate }
            model.send(.request)
            #expect(!model.state.isAsking)
            #expect(await sent(app, 1).isEmpty)
        }

        @Test("A print that starts during the question stops the calibration before the command")
        func race() async throws {
            let (app, _, model) = try await open()
            model.send(.request)
            await app.server.change(printer: 2, isSilent: true) { $0.activity = .paused }
            model.send(.confirm)
            await app.until("the app knows the print") { model.state.obstacle == .inUse }
            #expect(!model.state.isStarting)
            #expect(await sent(app).isEmpty)
        }

        @Test("A printer that shows no step in 20 seconds did not confirm the command")
        func silence() async throws {
            let (app, _, model) = try await open()
            await app.server.setIgnoresCommands(true)
            model.send(.request)
            model.send(.confirm)
            await app.until("the server has the command") { await sent(app).count == 1 }
            for _ in 0 ..< 21 {
                await app.clock.advance(1)
            }
            await app.until("the app says so") { model.state.error?.kind == .notConfirmed }
            #expect(!model.state.isStarting)
            #expect(await sent(app).count == 1)
        }

        @Test("A calibration from a different place shows its step")
        func outside() async throws {
            let (app, _, model) = try await open()
            await app.server.startCalibration(printer: 2)
            await app.until("the calibration is visible") { model.state.isRunning }
            model.send(.request)
            #expect(!model.state.isAsking)
        }
    }
}
