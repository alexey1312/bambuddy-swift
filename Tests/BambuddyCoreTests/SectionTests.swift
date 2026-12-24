import BambuddyAPI
import BambuddyCore
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Queue")
    struct QueueTests {
        private func open() async -> Driver {
            let app = await Driver()
            app.open("queue")
            await app.until("the queue is loaded") { app.state["hasLoaded"] == .bool(true) }
            return app
        }

        private func waiting(_ app: Driver) -> [String] {
            (app.state["items"]?.arrayValue ?? []).filter { $0["status"] == .string("pending") }
                .compactMap { $0["name"]?.stringValue }
        }

        @Test("The queue has the prints that run first, then the items in order")
        func order() async {
            let app = await open()
            #expect(waiting(app) == ["Phone stand", "Desk organizer", "Drive gear", "Ribbed planter", "Mushroom lamp"])
            #expect(app.state["items"]?[0]?["status"] == .string("printing"))
        }

        @Test("A move sends the order of all items that wait")
        func move() async throws {
            let app = await open()
            app.perform("move", .object(["item": .object(["id": .number(14), "to": .number(0)])]))
            #expect(waiting(app).first == "Ribbed planter")
            await app.until("the server confirmed") { app.state["busyItem"] == nil }
            #expect(waiting(app).first == "Ribbed planter")
            let body = try #require(await app.requests("queue/reorder").first?.body)
            #expect(try JSONDecoder().decode(JSONValue.self, from: body)["items"]?.arrayValue?.count == 5)
        }

        @Test("A refused order shows the order of the server")
        func refusedMove() async {
            let app = await open()
            await app.server.fail("queue/reorder", status: 403)
            app.perform("move", .object(["item": .object(["id": .number(14), "to": .number(0)])]))
            await app.until("the error is visible") { app.state["error"]?["kind"] == .string("forbidden") }
            await app.until("the old order is back") { waiting(app).first == "Phone stand" }
            #expect(app.state["error"] != nil)
        }

        @Test("Start works for an item with a manual start, and the reason of a refusal is visible")
        func start() async {
            let app = await open()
            app.perform("requestStart", id: 11)
            app.perform("confirmStart")
            #expect(await app.requests("queue/11/start").isEmpty)
            app.perform("requestStart", id: 12)
            #expect(app.state["start"] == .number(12))
            app.perform("cancelStart")
            app.perform("confirmStart")
            #expect(await app.requests("queue/12/start").isEmpty)
            app.perform("requestStart", id: 12)
            app.perform("confirmStart")
            await app.until("the item starts") {
                app.state["items"]?.arrayValue?.first { $0["id"] == .number(12) }?["needsManualStart"] == .bool(false)
            }
            #expect(app.state["started"] == .array([.number(12)]))
            app.perform("requestStart", id: 13)
            app.perform("confirmStart")
            await app.until("the reason is visible") {
                app.state["error"]?["reason"] == .string("Not enough filament on the spool")
            }
            #expect(await app.requests("queue/13/start").first?.query.isEmpty == true)
        }

        @Test("Remove needs a confirmation and is not possible for a print that runs")
        func remove() async {
            let app = await open()
            app.perform("requestRemoval", id: 901)
            #expect(app.state["removal"] == nil)
            app.perform("requestRemoval", id: 15)
            app.perform("cancelRemoval")
            app.perform("confirmRemoval")
            #expect(waiting(app).count == 5)
            app.perform("requestRemoval", id: 15)
            app.perform("confirmRemoval")
            await app.until("the item is gone") { waiting(app).count == 4 && app.state["busyItem"] == nil }
        }

        @Test("A print message reads the queue again, only while the queue is visible")
        func messages() async {
            let app = await open()
            await app.until("the socket is open") { app.app.main?.printers.state.isLive == true }
            let count = await app.requests("queue/").count
            await app.server.broadcast(#"{"type":"print_start","printer_id":1,"data":{}}"#)
            await app.until("the app reads") { await app.requests("queue/").count == count + 1 }
            app.open("filament")
            await app.server.broadcast(#"{"type":"print_start","printer_id":1,"data":{}}"#)
            await app.clock.advance(40)
            #expect(await app.requests("queue/").count == count + 1)
        }
    }

    @MainActor
    @Suite("Archive")
    struct ArchiveTests {
        private func open() async -> Driver {
            let app = await Driver()
            app.open("history")
            await app.until("the archive is loaded") { app.state["hasLoaded"] == .bool(true) }
            return app
        }

        private func names(_ app: Driver) -> [String] {
            app.state["prints"]?.names() ?? []
        }

        @Test("The next page has no print two times")
        func pages() async {
            let app = await open()
            #expect(names(app).count == 30)
            app.perform("loadMore")
            await app.until("the second page is there") { names(app).count == 42 }
            let ids = app.state["prints"]?.arrayValue?.compactMap { $0["id"]?.numberValue } ?? []
            #expect(Set(ids).count == 42)
            #expect(app.state["hasMore"] == .bool(false))
        }

        @Test("Fast typing gives the result for the last text only")
        func search() async {
            let app = await open()
            app.perform("search", text: "g")
            #expect(app.state["isLoading"] == .bool(false))
            app.perform("search", text: "ge")
            app.perform("search", text: "gear")
            await app.clock.advance(1)
            await app.until("the result is there") { Set(names(app)) == ["Drive gear"] }
            #expect(await app.requests("archives/search").map { $0.query["q"] } == ["gear"])
            app.perform("search", text: "")
            await app.clock.advance(1)
            await app.until("the complete archive is back") { names(app).count == 30 }
        }

        @Test("The favorite mark returns to its old value after an error")
        func favorite() async {
            let app = await open()
            func isFavorite() -> JSONValue? {
                app.state["prints"]?[1]?["isFavorite"]
            }
            let mark: JSONValue = .object(["print": .object(["id": .number(105), "isFavorite": .bool(true)])])
            await app.server.fail("archives/105", status: 500)
            app.perform("setFavorite", mark)
            #expect(isFavorite() == .bool(true))
            await app.until("the old mark is back") { isFavorite() == .bool(false) }
            #expect(app.state["error"] != nil)
            await app.server.heal()
            app.perform("setFavorite", mark)
            await app.until("the server has the mark") { await app.requests("archives/105").count == 2 }
            #expect(isFavorite() == .bool(true))
        }

        @Test("A print that the app selected is not a choice of the person")
        func preselection() async {
            let app = await open()
            app.perform("showPrint", id: 106)
            #expect(app.state["opened"] == .number(106))
            #expect(app.state["isPreselected"] == .bool(true))
            app.perform("openPrint", id: 106)
            #expect(app.state["isPreselected"] == .bool(false))
        }

        @Test("Print again adds the print to the queue of the selected printer")
        func printAgain() async throws {
            let app = await open()
            app.perform("openPrint", id: 106)
            app.perform("requestPrintAgain")
            #expect(app.state["printAgain"]?["printerID"] == .number(2))
            app.perform("selectPrinter", id: 1)
            app.perform("confirmPrintAgain")
            await app.until("the print is in the queue") { app.state["sentTo"] == .string("Workshop") }
            let body = try #require(await app.requests("queue/").last?.body)
            let sent = try JSONDecoder().decode(JSONValue.self, from: body)
            #expect(sent["archive_id"] == .number(106))
            #expect(sent["printer_id"] == .number(1))
            app.open("queue")
            await app.until("the queue has the print") {
                app.state["items"]?.names().count(where: { $0 == "Ribbed planter" }) == 2
            }
        }

        @Test("The server refuses a file for a different model")
        func refusedPrintAgain() async {
            let app = await open()
            await app.server.fail("queue/", status: 400, body: #"{"detail":"Sliced for a different model"}"#)
            app.perform("openPrint", id: 106)
            app.perform("requestPrintAgain")
            app.perform("confirmPrintAgain")
            await app.until("the reason is visible") {
                app.state["error"]?["reason"] == .string("Sliced for a different model")
            }
            #expect(app.state["sentTo"] == nil)
        }
    }

    @MainActor
    @Suite("Filament")
    struct FilamentTests {
        @Test("Only the low spools, with the least filament first")
        func low() async {
            let app = await Driver()
            // Without the forecast, only the limit decides.
            await app.server.fail("inventory/usage", status: 403)
            app.open("filament")
            await app.until("the spools are loaded") { app.state["spools"]?.arrayValue?.count == 8 }
            app.perform("showLowOnly", .object(["isOn": .bool(true)]))
            #expect(app.app.main?.filament.state.visible.map(\.colorName) == ["Tangerine", "Black"])
            app.perform("search", text: "tpu")
            #expect(app.app.main?.filament.state.visible.map(\.colorName) == ["Black"])
        }

        @Test("The list has each spool that ends soon, with the reason")
        func endsSoon() async throws {
            let app = await Driver()
            app.open("filament")
            await app.until("the spools are loaded") { app.state["hasLoaded"] == .bool(true) }
            let main = try #require(app.app.main)
            await app.until("the forecast is there") { !main.stock.state.shortages.isEmpty }
            app.perform("showLowOnly", .object(["isOn": .bool(true)]))
            let state = main.filament.state
            let ends = Set(main.stock.state.shortages.map(\.id))
            // Each filament of the forecast is in the list, and the count of the button is the same.
            #expect(ends.isSubset(of: Set(state.visible.map { FilamentKind($0).key })))
            #expect(state.visible.count == state.lowCount)
            let lagoon = try #require(state.spools.first { $0.colorName == "Lagoon" })
            let days = try #require(main.stock.state.shortages.first { $0.kind.colorName == "Lagoon" }?.days)
            #expect(state.warning(lagoon) == .days(days))
            let black = try #require(state.spools.first { $0.colorName == "Black" })
            #expect(state.warning(black) == .low)
        }

        @Test("A form with changes asks before it closes")
        func keepsChanges() async throws {
            let app = await Driver()
            app.open("filament")
            await app.until("the spools are loaded") { app.state["hasLoaded"] == .bool(true) }
            let model = try #require(app.app.main?.filament)
            app.perform("openSpool", id: 1)
            app.perform("closeSpool")
            #expect(model.state.draft == nil)

            app.perform("openSpool", id: 1)
            var draft = try #require(model.state.draft)
            draft.place = "Shelf 9"
            model.send(.edit(draft))
            app.perform("closeSpool")
            #expect(model.state.asksDiscard && model.state.draft?.place == "Shelf 9")
            app.perform("keepChanges")
            #expect(!model.state.asksDiscard && model.state.draft?.place == "Shelf 9")
            app.perform("closeSpool")
            app.perform("discardChanges")
            #expect(model.state.draft == nil && !model.state.asksDiscard)
            #expect(await app.requests("inventory/spools/1").allSatisfy { $0.method == "GET" })
        }

        @Test("The limit: the spool, then the server; the rest is not below zero")
        func limits() {
            #expect(!Spool(id: 1, material: "PLA", usedGrams: 850, lowPercent: 10).isLow(serverLimit: 20))
            #expect(Spool(id: 1, material: "PLA", usedGrams: 850).isLow(serverLimit: 20))
            #expect(!Spool(id: 1, material: "PLA", usedGrams: 800).isLow(serverLimit: 20))
            #expect(Spool(id: 1, material: "PLA", usedGrams: 1040).remainingGrams == 0)
        }

        @Test("A change message reads the spools again")
        func change() async {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.open("filament")
            await app.until("the spools are loaded") { app.state["hasLoaded"] == .bool(true) }
            await app.server.broadcast(#"{"type":"inventory_changed"}"#)
            await app.until("the app reads") {
                // The forecast reads the archived spools too.
                await app.requests("inventory/spools").filter(\.query.isEmpty).count == 2
            }
        }
    }
}
