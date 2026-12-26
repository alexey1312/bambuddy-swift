import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Records and care")
    struct RecordTests {
        // MARK: Statistics

        private var calendar: Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "Asia/Almaty") ?? .gmt
            return calendar
        }

        @Test("The numbers of a period, and a stopped print is not a failure")
        func statistics() {
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            func run(_ result: PrintRun.Result, daysAgo: Double, material: String = "PLA") -> PrintRun {
                PrintRun(result: result, date: now - daysAgo * 86400, seconds: 3600, grams: 100, material: material)
            }
            let runs = [
                run(.completed, daysAgo: 0), run(.completed, daysAgo: 1), run(.completed, daysAgo: 1, material: "PETG"),
                run(.failed, daysAgo: 2), run(.stopped, daysAgo: 3), run(.completed, daysAgo: 40),
            ]
            let week = Statistics(runs, period: .week, now: now, calendar: calendar)
            #expect(week.bars.count == 7)
            #expect(week.bars.map(\.prints) == [0, 0, 0, 1, 1, 2, 1])
            #expect(week.prints == 5)
            #expect(week.seconds == 5 * 3600)
            #expect(week.successPart == 0.75)
            #expect(week.materials.map(\.name) == ["PLA", "PETG"])
            #expect((160 ... 175).contains(week.meters))
            let year = Statistics(runs, period: .year, now: now, calendar: calendar)
            #expect(year.bars.count == 12)
            #expect(year.prints == 6)
            #expect(Statistics([], period: .month, now: now, calendar: calendar).successPart == nil)
        }

        @Test("The page reads its period, and a tap on a bar opens and closes it")
        func statisticsPage() async throws {
            let app = await Driver()
            app.open("history")
            app.perform("selectHistoryPage", .object(["page": .string("statistics")]))
            let model = try #require(app.app.main?.statistics)
            await app.until("the month is there") { model.state.statistics?.bars.count == 30 }
            #expect((model.state.statistics?.prints ?? 0) > 20)
            app.perform("selectBar", id: 29)
            #expect(model.state.selectedBar != nil)
            app.perform("selectBar", id: 29)
            #expect(model.state.selectedBar == nil)
            app.perform("selectPeriod", .object(["period": .string("year")]))
            #expect(model.state.statistics == nil)
            await app.until("the year is there") { model.state.statistics?.bars.count == 12 }
            let queries = await app.requests("archives/slim").map(\.query)
            #expect(queries.count == 2)
            #expect(queries.allSatisfy { $0["date_from"]?.count == 10 && $0["tz"] != nil })
        }

        // MARK: Spools

        private func filament() async throws -> (Driver, FilamentModel) {
            let app = await Driver()
            app.open("filament")
            await app.until("the spools are there") { app.state["hasLoaded"] == .bool(true) }
            return try (app, #require(app.app.main?.filament))
        }

        private func body(_ app: Driver, _ path: String) async throws -> JSONValue {
            let data = try #require(await app.requests(path).last { $0.method != "GET" }?.body)
            return try JSONDecoder().decode(JSONValue.self, from: data)
        }

        @Test("A new spool goes to the server with the filament that it used")
        func addSpool() async throws {
            let (app, model) = try await filament()
            app.perform("addSpool")
            var draft = try #require(model.state.draft)
            draft.material = " PETG "
            draft.brand = "Prusament"
            draft.color = "FF853D"
            model.send(.edit(draft))
            draft.remainingGrams = 300
            model.send(.edit(draft))
            app.perform("save")
            await app.until("the form is closed") { model.state.draft == nil }
            #expect(model.state.spools.contains { $0.brand == "Prusament" && $0.remainingGrams == 300 })
            let sent = try await body(app, "inventory/spools")
            #expect(sent["material"] == .string("PETG"))
            #expect(sent["rgba"] == .string("FF853DFF"))
            #expect(sent["label_weight"] == .number(1000))
            #expect(sent["weight_used"] == .number(700))
            #expect(sent["color_name"] == nil)
        }

        @Test("Only the changed values go to the server, and no change sends nothing")
        func changeSpool() async throws {
            let (app, model) = try await filament()
            let spool = try #require(model.state.spools.first { $0.colorName == "Ocean" })
            app.perform("openSpool", id: spool.id)
            app.perform("save")
            #expect(model.state.draft == nil)
            app.perform("openSpool", id: spool.id)
            var draft = try #require(model.state.draft)
            draft.brand = "Sunlu"
            draft.place = ""
            model.send(.edit(draft))
            app.perform("save")
            await app.until("the form is closed") { model.state.draft == nil }
            let path = "inventory/spools/\(spool.id)"
            #expect(await app.requests(path).count == 1)
            #expect(try await body(app, path) == .object(["brand": .string("Sunlu"), "storage_location": .string("")]))
        }

        @Test("A larger spool stays full, and the rest never exceeds the size")
        func weights() async throws {
            let (app, model) = try await filament()
            app.perform("addSpool")
            var draft = try #require(model.state.draft)
            draft.labelGrams = 500
            model.send(.edit(draft))
            #expect(model.state.draft?.remainingGrams == 500)
            draft = try #require(model.state.draft)
            draft.remainingGrams = 900
            model.send(.edit(draft))
            #expect(model.state.draft?.remainingGrams == 500)
        }

        @Test("A refused change keeps the form and shows the reason")
        func refusedSpool() async throws {
            let (app, model) = try await filament()
            await app.server.fail("inventory/spools", status: 400, body: #"{"detail":"Unknown location"}"#)
            app.perform("addSpool")
            app.perform("save")
            await app.until("the reason is visible") { model.state.error?.reason == "Unknown location" }
            #expect(model.state.draft != nil)
            #expect(!model.state.isSaving)
        }

        @Test("The archive needs a confirmation")
        func archiveSpool() async throws {
            let (app, model) = try await filament()
            let id = try #require(model.state.spools.first?.id)
            app.perform("openSpool", id: id)
            app.perform("confirmArchive")
            app.perform("requestArchive")
            app.perform("cancelArchive")
            app.perform("confirmArchive")
            #expect(await app.requests("inventory/spools/\(id)/archive").isEmpty)
            app.perform("requestArchive")
            app.perform("confirmArchive")
            await app.until("the spool is gone") { !model.state.spools.contains { $0.id == id } }
            #expect(model.state.draft == nil)
        }

        // MARK: Care

        private func care(_ printer: Int) async throws -> (Driver, PrinterCareModel) {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.perform("openPrinter", id: printer)
            let model = try #require(app.app.main?.printers.detail?.care)
            await app.until("the tasks are there") { model.state.tasks != nil }
            return (app, model)
        }

        @Test("The late task is first, and its counter starts again after a confirmation")
        func tasks() async throws {
            let (app, model) = try await care(1)
            #expect(model.state.sorted.first?.name == "Clean Build Plate")
            #expect(model.state.dueCount == 1)
            app.perform("openTasks")
            app.perform("requestDone", id: 11)
            app.perform("cancelDone")
            app.perform("confirmDone")
            #expect(await app.requests("maintenance/items/11/perform").isEmpty)
            app.perform("requestDone", id: 11)
            app.perform("confirmDone")
            await app.until("nothing is late") { model.state.dueCount == 0 }
            #expect(model.state.busyTask == nil)
        }

        @Test("The plug stays on during a print, and asks before it goes off")
        func plug() async throws {
            let (app, model) = try await care(1)
            await app.until("the plug is there") { model.state.plug?.watts == 118 }
            #expect(!model.state.canSwitch)
            app.perform("setPower", .object(["isOn": .bool(false)]))
            #expect(!model.state.asksOff)
            app.perform("closePrinter")
            app.perform("openPrinter", id: 2)
            let other = try #require(app.app.main?.printers.detail?.care)
            await app.until("the plug is there") { other.state.plug != nil }
            app.perform("setPower", .object(["isOn": .bool(false)]))
            #expect(other.state.asksOff)
            app.perform("cancelOff")
            app.perform("confirmOff")
            #expect(await app.requests("smart-plugs/102/control").isEmpty)
            app.perform("setPower", .object(["isOn": .bool(false)]))
            app.perform("confirmOff")
            await app.until("the printer has no power") { other.state.status.phase == .offline }
            await app.until("the switch is off") { other.state.plug?.isOn == false && !other.state.isSwitching }
            app.perform("setPower", .object(["isOn": .bool(true)]))
            await app.until("the printer is back") { other.state.status.phase == .idle }
        }

        @Test("A print that starts closes the question about the power")
        func printDuringQuestion() async throws {
            let (app, model) = try await care(2)
            await app.until("the plug is there") { model.state.plug != nil }
            app.perform("setPower", .object(["isOn": .bool(false)]))
            await app.server.change(printer: 2) { $0.activity = .printing }
            await app.until("the question is closed") { !model.state.asksOff }
            app.perform("confirmOff")
            #expect(await app.requests("smart-plugs/102/control").isEmpty)
        }

        @Test("Without a plug or a permission the screen shows no error")
        func noCare() async throws {
            let app = await Driver()
            await app.server.fail("maintenance/printers/3", status: 403)
            app.perform("openPrinter", id: 3)
            let model = try #require(app.app.main?.printers.detail?.care)
            await app.until("the app asked") { await !app.requests("smart-plugs/by-printer/3").isEmpty }
            await app.clock.advance(40)
            #expect(await app.requests("smart-plugs/by-printer/3").count == 1)
            #expect(model.state.plug == nil && model.state.tasks == nil && model.state.error == nil)
            app.perform("openTasks")
            #expect(!model.state.isOpen)
        }

        // MARK: Timelapse

        @Test("The player gets a media token and not the token of the session")
        func timelapse() async throws {
            let server = DemoServer()
            let address = try #require(ServerAddress("bambuddy.local"))
            let open = BambuddyClient(address: address, credential: .none, transport: server)
            #expect(try await open.timelapseURL(print: 5).query() == nil)
            let account = BambuddyClient(address: address, credential: .token("session"), transport: server)
            let url = try await account.timelapseURL(print: 5)
            #expect(url.path() == "/api/v1/archives/5/timelapse")
            #expect(url.query()?.contains("token=media") == true)
            #expect(url.query()?.contains("session") == false)
        }

        @Test("With an API key, the app plays a copy and deletes it when the player closes", arguments: [
            "closeTimelapse", "closePrint",
        ])
        func copy(action: String) async throws {
            let (app, model) = try await withKey()
            app.perform("openTimelapse")
            await app.until("the player is open") { model.state.timelapse != nil }
            let file = try #require(model.state.timelapse)
            #expect(file.isFileURL && file.pathExtension == "mp4")
            #expect(try Data(contentsOf: file) == Self.video)
            let request = try #require(await app.requests("archives/101/timelapse").first)
            #expect(request.query.isEmpty)
            app.perform(action)
            #expect(model.state.timelapse == nil)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }

        @Test("An error of the server opens no player and leaves the session")
        func failedCopy() async throws {
            let (app, model) = try await withKey()
            await app.server.fail("archives/101/timelapse", status: 404)
            app.perform("openTimelapse")
            await app.until("the error is visible") { model.state.error != nil }
            #expect(model.state.timelapse == nil && !model.state.isOpeningTimelapse)
            #expect(app.app.main != nil)
        }

        private static let video = Data("demo video".utf8)

        private func withKey() async throws -> (Driver, ArchiveModel) {
            let saved = try SavedSession(
                address: #require(ServerAddress("bambuddy.local:8000")), credential: .apiKey("bb_key"),
            )
            let app = await Driver(saved: saved) {
                await $0.setVideo(Self.video, print: 101)
                await $0.setAccess(.apiKey("bb_key"))
            }
            app.open("history")
            let model = try #require(app.app.main?.archive)
            await app.until("the prints are there") { model.state.hasLoaded }
            app.perform("openPrint", id: 101)
            return (app, model)
        }

        @Test("A print without a timelapse opens no player")
        func noTimelapse() async {
            let app = await Driver()
            app.open("history")
            await app.until("the prints are there") { app.state["hasLoaded"] == .bool(true) }
            app.perform("openPrint", id: 106)
            app.perform("openTimelapse")
            #expect(app.state["isOpeningTimelapse"] == .bool(false))
            #expect(await app.requests("auth/media-token").isEmpty)
        }
    }
}
