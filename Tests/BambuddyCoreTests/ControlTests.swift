import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Control")
    struct ControlTests {
        /// Works on the typed model, so a panel needs no JSON.
        private func open(_ id: Int, _ panel: PrinterPanel? = nil) async throws -> (Driver, PrinterDetailModel) {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.perform("openPrinter", id: id)
            let model = try #require(app.app.main?.printers.detail)
            if let panel {
                model.send(.openPanel(panel))
            }
            return (app, model)
        }

        private func query(_ app: Driver, _ path: String) async -> [[String: String]] {
            await app.requests(path).map(\.query)
        }

        // MARK: Filament

        @Test("A load shows the change and then the loaded slot; unload ends without a loaded slot")
        func load() async throws {
            let (app, model) = try await open(2, .slot(1))
            app.perform("load", id: 1)
            await app.until("the change is visible") { model.state.status.isChangingFilament }
            #expect(model.state.command == nil)
            app.perform("load", id: 0)
            app.perform("unload", id: 1)
            #expect(await query(app, "printers/2/ams/load") == [["tray_id": "1"]])
            await app.clock.advance(12)
            await app.until("the slot is loaded") { model.state.status.isLoaded(1) }
            #expect(!model.state.status.isChangingFilament)
            app.perform("unload", id: 1)
            await app.until("the change is visible") { model.state.status.isChangingFilament }
            await app.clock.advance(12)
            await app.until("no slot is loaded") { !model.state.status.slots.contains(where: \.isLoaded) }
            #expect(await app.requests("printers/2/ams/unload").count == 1)
        }

        @Test("An empty slot and a printer with a print load nothing")
        func noLoad() async throws {
            let (app, model) = try await open(2, .slot(2))
            app.perform("load", id: 2)
            #expect(model.state.command == nil)
            app.perform("closePrinter")
            app.perform("openPrinter", id: 1)
            app.perform("load", id: 1)
            app.perform("unload", id: 0)
            #expect(await app.requests("printers/2/ams/load").isEmpty)
            #expect(await app.requests("printers/1/ams/load").isEmpty)
            #expect(await app.requests("printers/1/ams/unload").isEmpty)
        }

        @Test("The slots of an AMS 3H have their own numbers")
        func rack() async throws {
            let (app, model) = try await open(2)
            await app.server.change(printer: 2) { $0.unitType = 6 }
            await app.until("the unit is a rack") { model.state.status.hasRack }
            app.perform("load", id: 28)
            await app
                .until("the server has the command") { await query(app, "printers/2/ams/load") == [["tray_id": "28"]] }
        }

        @Test("The dryer takes the safe values of the server, and a person changes, starts and stops it")
        func dry() async throws {
            let (app, model) = try await open(1, .dryer(0))
            app.perform("startDrying")
            await app.until("the plan is there") { model.state.drying.isReady }
            #expect(model.state.drying.temperature == 50)
            #expect(model.state.drying.hours == 12)
            #expect(await app.requests("printers/1/drying/start").isEmpty)
            model.send(.setDrying(temperature: 90, hours: 30))
            #expect(model.state.drying.temperature == 65)
            #expect(model.state.drying.hours == 24)
            model.send(.setDrying(temperature: 50, hours: 6))
            app.perform("startDrying")
            await app.until("the dryer works") { model.state.status.dryer(0)?.minutes == 360 }
            #expect(await query(app, "printers/1/drying/start") == [["ams_id": "0", "temp": "50", "duration": "6"]])
            app.perform("stopDrying")
            await app.until("the dryer is off") { model.state.status.dryer(0)?.isOn == false }
        }

        @Test("Without a plan the dryer starts with the lowest temperature")
        func noPlan() async throws {
            let (app, model) = try await open(1)
            await app.server.fail("printers/1/ams/0/drying-plan", status: 404)
            model.send(.openPanel(.dryer(0)))
            await app.until("the panel is ready") { model.state.drying.isReady }
            #expect(model.state.drying.temperature == 45)
            #expect(model.state.error == nil)
        }

        @Test("A reason against the dryer and a dryer that works only from the display send nothing")
        func cannotDry() async throws {
            let (app, model) = try await open(1, .dryer(0))
            await app.server.change(printer: 1) { $0.dryReasons = [2, 8] }
            await app.until("the reason is there") { model.state.status.dryer(0)?.obstacle == .power }
            await app.until("the plan is there") { model.state.drying.isReady }
            app.perform("startDrying")
            #expect(await app.requests("printers/1/drying/start").isEmpty)
            app.perform("closePrinter")
            app.perform("openPrinter", id: 3)
            let other = try #require(app.app.main?.printers.detail)
            #expect(other.state.status.driesFromDisplayOnly)
            #expect(!other.state.canSend(.dry(unit: 0, temperature: 45, hours: 8)))
        }

        // MARK: Fans and heaters

        @Test("A near value of the fan completes the command, and a missing fan has no control")
        func fan() async throws {
            let (app, model) = try await open(2)
            model.send(.setFan(.part, 50))
            await app.until("the fan turns") { model.state.status.fans[.part] == 53 }
            #expect(model.state.command == nil)
            #expect(await query(app, "printers/2/fan-speed") == [["fan": "part", "speed": "50"]])
            model.send(.setFan(.chamber, 50))
            model.send(.setFan(.part, 120))
            #expect(await app.requests("printers/2/fan-speed").count == 1)
            #expect(model.state.error?.kind == .limit)
        }

        @Test("Only a printer with a chamber heater heats it, up to 65 °C")
        func chamber() async throws {
            let (app, model) = try await open(2)
            await app.server.change(printer: 2) { $0.hasChamber = true }
            await app.until("the chamber is visible") { model.state.status.chamber != nil }
            model.send(.setTemperature(.chamber, 40))
            #expect(model.state.command == nil)
            await app.server.change(printer: 2) { $0.hasChamberHeater = true }
            await app.until("the heater is there") { model.state.status.hasChamberHeater }
            model.send(.setTemperature(.chamber, 70))
            #expect(model.state.error?.reason == "65")
            model.send(.setTemperature(.chamber, 40))
            await app.until("the chamber has its target") { model.state.status.chamber?.target == 40 }
            #expect(await app.requests("printers/2/temperature/chamber").count == 1)
        }

        @Test("The left nozzle of two has the number 1")
        func twoNozzles() async throws {
            let (app, model) = try await open(2)
            model.send(.setTemperature(.nozzle, 200))
            await app.until("the nozzle has its target") { model.state.status.nozzle?.target == 200 }
            await app.server.change(printer: 2) { $0.hasTwoNozzles = true }
            await app.until("there are two") { model.state.status.secondNozzle != nil }
            model.send(.setTemperature(.nozzle, 0))
            await app.until("the nozzle is off") { model.state.status.nozzle?.target == 0 }
            #expect(await query(app, "printers/2/temperature/nozzle").map { $0["nozzle"] } == ["0", "1"])
        }

        // MARK: Objects

        @Test("A person skips an object after a confirmation, but not the last one")
        func skip() async throws {
            let (app, model) = try await open(3, .objects)
            await app.until("the objects are there") { model.state.skip.objects?.count == 4 }
            app.perform("confirmSkip")
            app.perform("toggleObject", id: 501)
            app.perform("confirmSkip")
            #expect(await app.requests("printers/3/print/skip-objects").isEmpty)
            app.perform("requestSkip")
            app.perform("confirmSkip")
            await app.until("the object is skipped") { model.state.skip.rest.map(\.id) == [502, 503, 504] }
            let body = try #require(await app.requests("printers/3/print/skip-objects").first?.body)
            #expect(try JSONDecoder().decode([Int].self, from: body) == [501])
            for id in [501, 502, 503, 504] {
                app.perform("toggleObject", id: id)
            }
            #expect(model.state.skip.selected == [502, 503, 504])
            app.perform("requestSkip")
            #expect(!model.state.skip.asksConfirmation)
        }

        @Test("The first layer has no skip")
        func firstLayer() async throws {
            let (app, model) = try await open(3)
            #expect(model.state.status.canSkip)
            await app.server.change(printer: 3) { $0.doneBefore = 0 }
            await app.until("the print is new") { model.state.status.layer == 0 }
            #expect(!model.state.status.canSkip)
        }

        // MARK: Movement

        @Test("A movement needs the start position, and the nozzle comes to the bed only by the opened distance")
        func movement() async throws {
            let (app, model) = try await open(2, .movement)
            func move(_ move: PrinterMove) async {
                model.send(.move(move))
                await app.until("the move ended") { model.state.command == nil }
            }
            await move(.right(10))
            await move(.close(1))
            #expect(await app.requests("printers/2/xy-jog").isEmpty)
            await move(.start)
            await move(.right(10))
            await move(.front(1))
            #expect(await query(app, "printers/2/xy-jog") == [["x": "10.0", "y": "0.0"], ["x": "0.0", "y": "-1.0"]])
            await move(.close(10))
            await move(.right(200))
            await move(.open(10))
            await move(.close(10))
            await move(.close(10))
            await move(.close(1))
            #expect(await query(app, "printers/2/bed-jog").map { $0["distance"] } == ["10.0", "-10.0", "-1.0"])
            #expect(await app.requests("printers/2/xy-jog").count == 2)
            model.send(.closePanel)
            model.send(.openPanel(.movement))
            #expect(!model.state.movement.isAtStart)
        }

        @Test("A print closes the movement panel")
        func printStarts() async throws {
            let (app, model) = try await open(2, .movement)
            await app.server.change(printer: 2) {
                $0.activity = .printing
            }
            await app.until("the panel is closed") { model.state.panel == nil }
            model.send(.move(.start))
            #expect(await app.requests("printers/2/home-axes").isEmpty)
        }

        @Test("The introspection sends the same commands")
        func introspection() async {
            let app = await Driver()
            app.perform("openPrinter", id: 2)
            app.perform("setFan", .object(["wind": .object(["fan": .string("part"), "speed": .number(80)])]))
            await app.until("the fan turns") { app.state["snapshot"]?["status"]?["fans"]?["part"] == .number(80) }
            app.perform("closePanel")
        }
    }
}
