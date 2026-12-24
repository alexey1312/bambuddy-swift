import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Plan and voice")
    struct PlanTests {
        private static let now = Date(timeIntervalSince1970: 1_800_000_000)

        // MARK: Cost

        @Test("The statistics have the cost with the currency of the server")
        func cost() async throws {
            let app = await Driver()
            app.open("history")
            app.perform("selectHistoryPage", .object(["page": .string("statistics")]))
            let model = try #require(app.app.main?.statistics)
            await app.until("the cost is there") { model.state.currency == "EUR" }
            let statistics = try #require(model.state.statistics)
            #expect(statistics.filamentCost > 10)
            #expect(statistics.energyCost > 0)
            #expect(statistics.cost == statistics.filamentCost + statistics.energyCost)
        }

        @Test("A spool sends only a correct price", arguments: [
            ("19,90", 19.9), ("24.5", 24.5), ("abc", nil), ("-3", nil), ("", 0),
        ] as [(String, Double?)])
        func price(text: String, sent: Double?) async throws {
            let app = await Driver()
            app.open("filament")
            await app.until("the spools are there") { app.state["hasLoaded"] == .bool(true) }
            let model = try #require(app.app.main?.filament)
            app.perform("openSpool", id: 1)
            var draft = try #require(model.state.draft)
            #expect(draft.price == "24")
            draft.price = text
            model.send(.edit(draft))
            model.send(.save)
            await app.until("the form is closed") { model.state.draft == nil }
            let body = await app.requests("inventory/spools/1").last { $0.method == "PATCH" }?.body
            let fields = try body.map { try JSONDecoder().decode(JSONValue.self, from: $0) }
            #expect(fields?["cost_per_kg"]?.numberValue == sent)
        }

        // MARK: Forecast

        private func spool(_ id: Int, _ color: String, left: Double) -> Spool {
            Spool(id: id, material: "PLA", brand: "eSUN", colorName: color, usedGrams: 1000 - left)
        }

        private func uses(_ spool: Int, grams: Double, days: Int) -> [SpoolUse] {
            (0 ..< days).map {
                SpoolUse(spool: spool, grams: grams, date: Self.now.addingTimeInterval(-Double($0) * 86400 - 3600))
            }
        }

        @Test("Two spools of one filament are one stock, and an archived spool counts for the rate")
        func forecast() {
            var archived = spool(9, "RED", left: 50)
            archived.isArchived = true
            let spools = [
                spool(1, "Red", left: 100),
                spool(2, " red", left: 200),
                spool(3, "Blue", left: 900),
                archived,
            ]
            let found = Shortage.find(
                uses: uses(1, grams: 5, days: 30) + uses(9, grams: 10, days: 30) + uses(3, grams: 1, days: 30),
                spools: spools, now: Self.now,
            )
            #expect(found.map(\.kind.colorName) == ["Red"])
            #expect(found.first?.grams == 300)
            // The first use was 29 days ago, so one day has 450 / 29 grams.
            #expect(found.first?.days == 19)
        }

        @Test("A short history uses one week, and an old use does not count")
        func shortHistory() {
            let stock = [spool(1, "Red", left: 100)]
            let first = uses(1, grams: 70, days: 1)
            #expect(Shortage.find(uses: first, spools: stock, now: Self.now).map(\.days) == [10])
            let old = [SpoolUse(spool: 1, grams: 900, date: Self.now.addingTimeInterval(-40 * 86400))]
            #expect(Shortage.find(uses: old, spools: stock, now: Self.now).isEmpty)
        }

        @Test("A filament goes from the forecast to the shopping list and back")
        func shoppingList() async throws {
            let app = await Driver()
            app.open("filament")
            let stock = try #require(app.app.main?.stock)
            await app.until("the forecast is there") { !stock.state.open.isEmpty && stock.state.hasList }
            // Tangerine ends first, but it is on the list.
            #expect(stock.state.shortages.first?.kind.colorName == "Tangerine")
            #expect(stock.state.open.map(\.kind.colorName) == ["Graphite", "Lagoon"])
            let item = try #require(stock.state.open.first)
            app.perform("addToList", text: item.id)
            await app.until("the item is on the list") { stock.state.items.count == 2 }
            #expect(stock.state.open.map(\.kind.colorName) == ["Lagoon"])
            let new = try #require(stock.state.items.first)
            app.perform("buy", id: new.id)
            await app.until("the item is bought") { stock.state.items.first?.isBought == true }
            app.perform("removeItem", id: new.id)
            await app.until("the item is gone") { stock.state.items.count == 1 }
            #expect(stock.state.open.count == 2)
        }

        @Test("An account without the permission sees no forecast and no error")
        func noPermission() async throws {
            let app = await Driver()
            await app.server.fail("inventory/usage", status: 403)
            await app.server.fail("inventory/shopping-list", status: 403)
            app.open("filament")
            await app.until("the spools are there") { app.state["hasLoaded"] == .bool(true) }
            let stock = try #require(app.app.main?.stock)
            #expect(stock.state == StockState())
        }

        // MARK: Drying

        @Test("The drying starts at a later time, and a person can cancel it")
        func drying() async throws {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            let detail = try #require(app.app.main?.printers.detail)
            detail.send(.openPanel(.dryer(0)))
            await app.until("the plan is ready") { detail.state.drying.isReady }
            app.perform("setDryingDelay", .object(["hours": .number(6)]))
            app.perform("startDrying")
            await app.until("the drying is planned") { detail.state.planned.count == 1 }
            let planned = try #require(detail.state.planned.first)
            #expect(planned.temperature == detail.state.drying.recommended)
            #expect(planned.start == app.clock.now().addingTimeInterval(6 * 3600))
            #expect(detail.state.drying.delay == 0)
            // The dryer itself got no command.
            #expect(await app.requests("printers/1/drying/start").isEmpty)
            app.perform("cancelPlanned", id: planned.id)
            await app.until("the plan is empty") { detail.state.planned.isEmpty }
        }

        @Test("The server refuses a drying, and the panel shows its words")
        func refusedDrying() async throws {
            let app = await Driver()
            app.perform("openPrinter", id: 1)
            let detail = try #require(app.app.main?.printers.detail)
            detail.send(.openPanel(.dryer(0)))
            await app.until("the plan is ready") { detail.state.drying.isReady }
            await app.server.fail("scheduled-dryings", status: 400, body: #"{"detail":"No dryer"}"#)
            app.perform("setDryingDelay", .object(["hours": .number(1)]))
            app.perform("startDrying")
            await app.until("the error is there") { detail.state.error?.reason == "No dryer" }
            #expect(!detail.state.isPlanning)
        }

        // MARK: Quiet hours

        @Test("The quiet hours can go over midnight", arguments: [
            (22, 8, 2, true), (22, 8, 22, true), (22, 8, 8, false), (22, 8, 12, false), (13, 15, 14, true),
            (13, 15, 15, false),
        ])
        func quiet(start: Int, end: Int, hour: Int, isQuiet: Bool) throws {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: hour)))
            #expect(QuietHours(start: start, end: end).contains(date, calendar: calendar) == isQuiet)
        }

        @Test("The settings keep the quiet hours, and they need the messages")
        func quietSettings() async {
            let app = await Driver(notifier: FakeNotifier(isPermitted: true))
            app.perform("openSettings")
            let hours: JSONValue = .object(["hours": .object(["start": .number(23), "end": .number(7)])])
            app.perform("setQuiet", hours)
            #expect(app.preferences.loadQuiet() == nil)
            app.perform("setMessages", .object(["isOn": .bool(true)]))
            app.perform("setQuiet", hours)
            #expect(app.preferences.loadQuiet() == QuietHours(start: 23, end: 7))
            app.perform("endQuiet")
            #expect(app.preferences.loadQuiet() == nil)
        }

        // MARK: Voice

        private func services(_ server: DemoServer, isSignedIn: Bool = true) throws -> AppServices {
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            return AppServices(
                transport: server,
                store: MemorySessionStore(
                    isSignedIn ? SavedSession(address: address, credential: Credential.none) :
                        nil,
                ),
            )
        }

        @Test("A pause without a name goes to the only printer that prints")
        func pause() async throws {
            let server = DemoServer()
            let services = try services(server)
            let result = await PrinterRemote.perform(.pause, printer: nil, services)
            #expect(try result.get().printer.name == "Workshop")
            #expect(await server.log.contains { $0.path == "printers/1/print/pause" })
            // The printer has a pause now, so a second one is not possible.
            #expect(await PrinterRemote.perform(.pause, printer: 1, services)
                == .failure(.notPossible(printer: "Workshop")))
        }

        @Test("An impossible action sends no command")
        func impossible() async throws {
            let server = DemoServer()
            let services = try services(server)
            #expect(await PrinterRemote.perform(.pause, printer: 2, services)
                == .failure(.notPossible(printer: "Studio")))
            #expect(await PrinterRemote.perform(.pause, printer: 9, services) == .failure(.noPrinter))
            #expect(await server.log.allSatisfy { $0.method == "GET" })
            let nobody = try self.services(server, isSignedIn: false)
            #expect(await PrinterRemote.perform(.pause, printer: nil, nobody) == .failure(.noSession))
        }

        @Test("The light without a name changes all printers")
        func light() async throws {
            let server = DemoServer()
            let result = try await PrinterRemote.perform(.light(false), printer: nil, services(server))
            #expect((try? result.get()) != nil)
            let changed = await server.log.filter { $0.method == "POST" }
            #expect(!changed.isEmpty)
            #expect(changed.allSatisfy { $0.path.contains("light") })
        }
    }
}
