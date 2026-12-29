import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    /// File 207 is the sliced desk organizer for the X1C: two plates, PLA and PETG.
    @MainActor
    @Suite("Print start")
    struct PrintStartTests {
        private func open(prepare: (DemoServer) async -> Void = { _ in }) async -> Driver {
            let app = await Driver(prepare: prepare)
            app.open("models")
            await app.until("the library is loaded") { app.state["hasLoaded"] == .bool(true) }
            app.perform("openFile", id: 207)
            app.perform("requestQueue")
            await app.until("the start screen is ready") {
                app.screen == "printStart" && app.state["isLoading"] == .bool(false)
            }
            return app
        }

        private func start(_ app: Driver) -> PrintStartState {
            app.app.main?.printStart.state ?? PrintStartState()
        }

        private func send(_ app: Driver) async throws -> JSONValue {
            app.perform("confirm")
            await app.until("the screen is closed") { start(app).job == nil }
            return try JSONDecoder().decode(JSONValue.self, from: #require(await app.requests("queue/").last?.body))
        }

        @Test("The server selects the slots and the options until the person takes over")
        func automatic() async throws {
            let app = await open()
            #expect(start(app).printer == 1)
            #expect(start(app).plates?.map(\.name) == ["Tray", "Lid"])
            let sent = try await send(app)
            #expect(sent["library_file_id"] == .number(207))
            #expect(sent["plate_id"] == .number(1))
            #expect(sent["ams_mapping"] == nil && sent["timelapse"] == nil && sent["scheduled_time"] == nil)
            #expect(app.state["sentTo"] == .string("Workshop"))
        }

        @Test("Cancel sends nothing")
        func cancel() async {
            let app = await open()
            app.perform("cancel")
            #expect(app.screen != "printStart")
            #expect(await app.requests("queue/").allSatisfy { $0.method == "GET" })
        }

        @Test("The second plate has its own colors and number")
        func plate() async throws {
            let app = await open()
            #expect(start(app).colors.map(\.id) == [1, 3])
            app.perform("selectPlate", id: 2)
            #expect(start(app).colors.map(\.id) == [3])
            #expect(try await send(app)["plate_id"] == .number(2))
        }

        @Test("Each color gets the slot with its material and the nearest color")
        func slots() async throws {
            let app = await open()
            app.perform("setOwnSlots", .object(["isOn": .bool(true)]))
            #expect(start(app).slots == [1: 0, 3: 3])
            app.perform("selectSlot", .object(["pick": .object(["filament": .number(3), "slot": .number(1)])]))
            #expect(try await send(app)["ams_mapping"] == .array([.number(0), .number(-1), .number(1)]))
        }

        @Test("A color without a slot stops the print, and a different printer gets its own slots")
        func missingSlot() async {
            let app = await open()
            app.perform("setOwnSlots", .object(["isOn": .bool(true)]))
            app.perform("selectPrinter", id: 2)
            // The printer "Studio" has only PLA.
            #expect(start(app).slots == [1: 0])
            #expect(!start(app).canConfirm)
            app.perform("confirm")
            #expect(await app.requests("queue/").allSatisfy { $0.method == "GET" })
        }

        @Test("An AMS of the other nozzle is not in the choice")
        func nozzles() async throws {
            let app = await open()
            var state = start(app)
            state.printers[0].status.units[0].nozzle = 1
            let color = try #require(state.colors.first)
            #expect(state.choices(for: color).count == 4)
            var left = color
            left.nozzle = 0
            #expect(state.choices(for: left).isEmpty)
        }

        @Test("Copies, time and options are in the request, and the queue has each copy")
        func copies() async throws {
            let app = await open()
            app.perform("setCopies", .object(["count": .number(200)]))
            #expect(start(app).copies == PrintStartState.mostCopies)
            app.perform("setCopies", .object(["count": .number(2)]))
            app.perform("setStart", .object(["start": .string("atTime")]))
            app.perform("setDelay", .object(["minutes": .number(1440)]))
            app.perform("setOptions", .object(["options": .object(["hasTimelapse": .bool(true)])]))
            let sent = try await send(app)
            #expect(sent["quantity"] == .number(2))
            #expect(sent["scheduled_time"] == .string("2027-01-16T08:00:00Z"))
            #expect(sent["timelapse"] == .bool(true))
            #expect(sent["bed_levelling"] == nil)
            app.open("queue")
            await app.until("the queue has the copies") {
                app.app.main?.queue.state.items.count { $0.scheduledAt != nil } == 2
            }
        }

        @Test("A time that is over sends nothing")
        func past() async {
            let app = await open()
            app.perform("setStart", .object(["start": .string("atTime")]))
            app.perform("setDelay", .object(["minutes": .number(-5)]))
            app.perform("confirm")
            #expect(start(app).isDateOver)
            #expect(await app.requests("queue/").allSatisfy { $0.method == "GET" })
        }

        @Test("By hand waits for a person")
        func byHand() async throws {
            let app = await open()
            app.perform("setStart", .object(["start": .string("byHand")]))
            #expect(try await send(app)["manual_start"] == .bool(true))
        }

        @Test("Without the plates the print still goes to the queue")
        func noPlates() async throws {
            let app = await open { await $0.fail("library/files/207/plates", status: 500) }
            #expect(start(app).platesError != nil && start(app).plates == nil)
            #expect(try await send(app)["plate_id"] == nil)
        }

        @Test("The slots of one color are open, and a choice opens the next color without a slot")
        func openColor() async {
            let app = await open()
            app.perform("openColor", id: 1)
            #expect(start(app).openColor == nil)
            app.perform("setOwnSlots", .object(["isOn": .bool(true)]))
            #expect(start(app).openColor == nil && start(app).colorWithoutSlot == nil)
            app.perform("openColor", id: 1)
            #expect(start(app).openColor == 1)
            app.perform("openColor", id: 1)
            #expect(start(app).openColor == nil)
            app.perform("selectPrinter", id: 2)
            #expect(start(app).openColor == 3)
        }

        @Test("The first time is the next evening, and the short choices are in the future")
        func dates() async throws {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
            let noon = Date(timeIntervalSince1970: 1_800_014_400)
            let night = noon.addingTimeInterval(11.5 * 3600)
            func hours(_ now: Date) -> [Double] {
                PrintStartState.quickDates(after: now, calendar: calendar).map { $0.timeIntervalSince(now) / 3600 }
            }
            #expect(hours(noon) == [11, 19])
            #expect(hours(night) == [7.5, 23.5])
            let app = await open()
            app.perform("setStart", .object(["start": .string("atTime")]))
            #expect(try #require(start(app).date) > app.clock.now())
        }

        @Test("The time and the weight are for all copies")
        func totals() async throws {
            let app = await open()
            let plate = try #require(start(app).selectedPlate)
            app.perform("setCopies", .object(["count": .number(3)]))
            #expect(start(app).totalSeconds == plate.seconds.map { $0 * 3 })
            #expect(start(app).totalGrams == plate.grams.map { $0 * 3 })
        }

        @Test("Without an answer, the print can be in the queue")
        func noAnswer() async {
            let app = await open()
            await app.server.setOffline(true)
            app.perform("confirm")
            await app.until("the warning is visible") { start(app).canBeInQueue }
            #expect(start(app).error?.kind == .unreachable)
            app.perform("dismissError")
            #expect(!start(app).canBeInQueue && start(app).error == nil)
        }

        /// The sheet can go away for a moment, so the "Print" button under it works before the answer.
        @Test("A second print does not start while the server takes the first one")
        func secondWhileSending() async throws {
            let app = await open()
            let main = try #require(app.app.main)
            app.perform("confirm")
            #expect(start(app).isSending)
            main.library.send(.requestQueue)
            #expect(start(app).isSending)
            app.perform("confirm")
            await app.until("the answer closes the screen") { start(app).job == nil }
            #expect(app.state["sentTo"] == .string("Workshop"))
            #expect(await app.requests("queue/").count { $0.method == "POST" } == 1)
        }

        @Test("The reason of a refused print is visible, and the screen stays")
        func refused() async {
            let app = await open()
            await app.server.fail("queue/", status: 400, body: #"{"detail":"Sliced for a different model"}"#)
            app.perform("confirm")
            await app.until("the reason is visible") {
                app.state["error"]?["reason"] == .string("Sliced for a different model")
            }
            #expect(app.screen == "printStart")
        }
    }
}
