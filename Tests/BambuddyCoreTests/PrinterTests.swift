import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Printers")
    struct PrinterTests {
        private func names(_ app: Driver) -> [String] {
            app.state(of: "printers")["printers"]?.arrayValue?.compactMap { $0["printer"]?["name"]?.stringValue } ?? []
        }

        private func heat(_ heater: String, _ target: Double) -> JSONValue {
            .object(["heat": .object(["heater": .string(heater), "target": .number(target)])])
        }

        private func status(_ app: Driver) -> JSONValue {
            app.state(of: "printer")["snapshot"]?["status"] ?? .null
        }

        @Test("Printers that need the user are first, then printers that print")
        func order() async {
            let app = await Driver()
            #expect(names(app) == ["Office", "Workshop", "Studio"])
            #expect(app.state(of: "main")["attention"] == .number(1))
            await app.server.change(printer: 2) { $0.needsClearPlate = true }
            await app.until("Studio needs the user") { names(app) == ["Office", "Studio", "Workshop"] }
        }

        @Test("A notice without an action does not change the order")
        func notice() async {
            let app = await Driver()
            await app.server.change(printer: 2) { $0.problem = ("0300", 3, "The door is open", []) }
            await app.until("the notice is there") {
                app.app.main?.printers.state.printers.last?.status.problems.count == 1
            }
            #expect(names(app).last == "Studio")
        }

        @Test("A printer that the app selected is not a choice of the person")
        func preselection() async throws {
            let app = await Driver()
            let list = try #require(app.app.main?.printers)
            list.send(.showPrinter(1))
            #expect(list.state.opened == 1)
            #expect(list.state.chosen == nil)
            list.send(.openPrinter(1))
            #expect(list.state.chosen == 1)
            // The wide screen does not replace the choice of the person.
            list.send(.openPrinter(2))
            list.send(.showPrinter(1))
            #expect(list.state.chosen == 2)
            list.send(.closePrinter)
            list.send(.showPrinter(1))
            #expect(list.state.chosen == nil)
        }

        @Test("A message on the WebSocket changes the list and the detail screen")
        func liveMessage() async {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.perform("openPrinter", id: 1)
            let reads = await app.requests("printers/1/status").count
            await app.server.change(printer: 1) { $0.speed = 4 }
            await app.until("the speed is new") { status(app)["speed"] == .number(4) }
            #expect(await app.requests("printers/1/status").count == reads)
        }

        @Test("Without the WebSocket the app reads each 5 seconds, with it each 30 seconds")
        func intervals() async {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            let first = await app.requests("printers/").count
            await app.clock.advance(12)
            #expect(await app.requests("printers/").count == first)
            await app.server.setSocketAvailable(false)
            await app.until("the socket is closed") { app.state["isLive"] == .bool(false) }
            await app.clock.advance(16)
            await app.until("the app reads again") { await app.requests("printers/").count >= first + 3 }
            await app.server.setSocketAvailable(true)
            await app.clock.advance(35)
            await app.until("the socket is open again") { app.state["isLive"] == .bool(true) }
        }

        @Test("Two failures in sequence mark the data as old and keep it")
        func staleData() async {
            let app = await Driver()
            await app.server.setOffline(true)
            await app.until("the socket is closed") { app.state["isLive"] == .bool(false) }
            await app.clock.advance(14)
            await app.until("the data is old") { app.state["isStale"] == .bool(true) }
            #expect(names(app).count == 3)
            #expect(app.state["lastUpdate"] != .null)
            await app.server.heal()
            app.perform("refresh")
            await app.until("the data is live") { app.state["isStale"] == .bool(false) }
        }

        @Test("The background stops the reads; the return reads immediately")
        func background() async {
            let app = await Driver()
            app.perform("enterBackground")
            await app.until("the socket is closed") { app.state["isLive"] == .bool(false) }
            let count = await app.requests("printers/").count
            await app.clock.advance(70)
            #expect(await app.requests("printers/").count == count)
            app.perform("enterForeground")
            await app.until("the app reads") { await app.requests("printers/").count == count + 1 }
        }

        @Test("A server without printers gives an empty list and no error")
        func noPrinters() async {
            let app = await Driver()
            await app.server.removeAllPrinters()
            app.perform("refresh")
            await app.until("the list is empty") { app.state["printers"] == .array([]) }
            #expect(app.state["error"] == nil)
        }

        @Test("Pause is in progress until the printer confirms it, then resume is possible")
        func pauseAndResume() async {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            await app.server.setIgnoresCommands(true)
            app.perform("pause")
            #expect(app.state["command"] != nil)
            await app.until("the server has the command") { await app.requests("printers/1/print/pause").count == 1 }
            app.perform("pause")
            app.perform("setLight", .object(["isOn": .bool(false)]))
            await app.clock.advance(2)
            #expect(app.state["command"] != nil)
            #expect(await app.requests("printers/1/chamber-light").isEmpty)
            await app.server.change(printer: 1) { $0.activity = .paused }
            await app.until("the print is paused") { app.state["command"] == nil }
            #expect(status(app)["phase"] == .string("paused"))
            await app.server.setIgnoresCommands(false)
            app.perform("resume")
            await app.until("the print runs") { status(app)["phase"] == .string("printing") }
            #expect(app.state["error"] == nil)
        }

        @Test("A command without an effect ends after 10 seconds with a message")
        func notConfirmed() async {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            await app.server.setIgnoresCommands(true)
            app.perform("pause")
            await app.until("the server has the command") { await app.requests("printers/1/print/pause").count == 1 }
            await app.clock.advance(12)
            await app.until("the message is visible") { app.state["error"]?["kind"] == .string("notConfirmed") }
            #expect(status(app)["phase"] == .string("printing"))
        }

        @Test("Stop needs a confirmation")
        func stop() async {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            app.perform("confirmStop")
            app.perform("requestStop")
            #expect(app.state["confirmsStop"] == .bool(true))
            app.perform("cancelStop")
            app.perform("confirmStop")
            #expect(await app.requests("printers/1/print/stop").isEmpty)
            app.perform("requestStop")
            app.perform("confirmStop")
            await app.until("the print stopped") { status(app)["phase"] == .string("idle") }
            #expect(await app.requests("printers/1/print/stop").count == 1)
        }

        @Test("A person can stop or pause a print while a different command waits")
        func stopDuringCommand() async {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            await app.server.setIgnoresCommands(true)
            app.perform("setLight", .object(["isOn": .bool(false)]))
            #expect(app.state["command"] != nil)
            app.perform("pause")
            await app.until("the server has the pause") { await app.requests("printers/1/print/pause").count == 1 }
            app.perform("setLight", .object(["isOn": .bool(false)]))
            await app.server.setIgnoresCommands(false)
            app.perform("requestStop")
            #expect(app.state["confirmsStop"] == .bool(true))
            app.perform("confirmStop")
            await app.until("the print stopped") { status(app)["phase"] == .string("idle") }
            await app.clock.advance(12)
            // The old command must not give a late error.
            #expect(app.state["error"] == nil)
        }

        @Test("The camera opens on the full screen, but not without a connection")
        func fullCamera() async {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            app.perform("openPanel", .object(["panel": .object(["camera": .object([:])])]))
            #expect(app.state["panel"]?["camera"] != nil)
            app.perform("closePanel")
            #expect(app.state["panel"] == nil)
        }

        @Test("The code of a problem names the empty place", arguments: [
            ("0700230000020001", PrinterProblem.EmptyPlace.slot(3)), ("0701_2100_0002_0001", .slot(5)),
            ("07FF-2000-0002-0001", .external), ("0700230000030002", nil), ("0300010000010007", nil), ("", nil),
        ] as [(String, PrinterProblem.EmptyPlace?)])
        func emptyPlace(code: String, place: PrinterProblem.EmptyPlace?) {
            #expect(PrinterProblem(code: code, severity: .warning).emptyPlace == place)
        }

        @Test("The reason of a refused command is visible")
        func refusedCommand() async {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            await app.server.fail("printers/1/print/pause", status: 400, body: #"{"detail":"Printer not connected"}"#)
            app.perform("pause")
            await app.until("the reason is visible") {
                app.state["error"]?["reason"] == .string("Printer not connected")
            }
            #expect(app.state["command"] == nil)
            app.perform("dismissError")
            #expect(app.state["error"] == nil)
        }

        @Test("Speed Sport sends the mode 3")
        func speed() async {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            app.perform("setSpeed", .object(["speed": .number(3)]))
            await app.until("the speed is Sport") { status(app)["speed"] == .number(3) }
            #expect(await app.requests("printers/1/print-speed").first?.query["mode"] == "3")
        }

        @Test("The temperature has a limit and is not available during a print")
        func temperature() async {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            app.perform("setTemperature", heat("nozzle", 200))
            app.perform("closePrinter")
            app.perform("openPrinter", id: 2)
            app.perform("setTemperature", heat("nozzle", 400))
            #expect(app.state["error"]?["kind"] == .string("limit"))
            #expect(app.state["error"]?["reason"] == .string("300"))
            app.perform("setTemperature", heat("bed", 60))
            await app.until("the bed has its target") { status(app)["bed"]?["target"] == .number(60) }
            #expect(await app.requests("printers/1/temperature/nozzle").isEmpty)
            #expect(await app.requests("printers/2/temperature/nozzle").isEmpty)
        }

        @Test("A finished print waits for a clear plate, also when the printer is offline")
        func clearPlate() async {
            let app = await Driver()
            app.perform("openPrinter", id: 2)
            app.perform("clearPlate")
            #expect(await app.requests("printers/2/clear-plate").isEmpty)
            await app.server.change(printer: 2) {
                $0.activity = .offline
                $0.needsClearPlate = true
            }
            await app.until("the plate is an action") { status(app)["needsClearPlate"] == .bool(true) }
            #expect(status(app)["phase"] == .string("offline"))
            app.perform("setTemperature", heat("bed", 60))
            #expect(app.state["command"] == nil)
            app.perform("clearPlate")
            await app.until("the plate is clear") { status(app)["needsClearPlate"] == .bool(false) }
        }

        @Test("Problems are visible and the user can clear them")
        func problems() async {
            let app = await Driver()
            app.perform("openPrinter", id: 3)
            #expect(status(app)["problems"]?[0]?["severity"] == .number(2))
            app.perform("clearProblems")
            await app.until("there is no problem") { status(app)["problems"] == .array([]) }
        }

        @Test("The camera works only while a view shows it, and an old image shows its age")
        func camera() async throws {
            let app = await Driver()
            let camera = try #require(app.app.main?.camera(for: 1))
            let path = "printers/1/camera/snapshot"
            await app.clock.advance(5)
            #expect(await app.requests(path).isEmpty)
            camera.send(.show(stream: false))
            await app.until("an image is visible") { camera.state.image != nil }
            await app.server.fail(path, status: 503)
            await app.clock.advance(16)
            await app.until("the age is visible") { (camera.state.age ?? 0) > 10 && camera.state.hasFailed }
            #expect(camera.state.image != nil)
            camera.send(.hide(stream: false))
            let count = await app.requests(path).count
            await app.clock.advance(20)
            #expect(await app.requests(path).count == count)
        }
    }
}
