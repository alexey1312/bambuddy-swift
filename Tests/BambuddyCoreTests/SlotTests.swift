import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Spools in slots")
    struct SlotTests {
        private func start(
            _ section: String = "printers", prepare: (DemoServer) async -> Void = { _ in },
        ) async throws -> (Driver, SlotModel) {
            let app = await Driver(prepare: prepare)
            app.open(section)
            let slots = try #require(app.app.main?.slots)
            await app.until("the slots are there") { slots.state.assignments != nil && !slots.state.printers.isEmpty }
            return (app, slots)
        }

        private func place(_ printer: Int, _ slot: Int) -> SlotPlace {
            SlotPlace(printer: printer, unit: 0, slot: slot)
        }

        private func input(_ place: SlotPlace) -> JSONValue {
            .object(["place": .object([
                "printer": .number(Double(place.printer)), "unit": .number(Double(place.unit)),
                "slot": .number(Double(place.slot)),
            ])])
        }

        private func select(_ app: Driver, _ slots: SlotModel, spool: Int, for place: SlotPlace) async {
            app.perform("chooseSpool", input(place))
            await app.until("the spools are there") { slots.state.spools != nil }
            app.perform("selectSpool", id: spool)
        }

        private func changes(_ app: Driver) async -> [DemoServer.Entry] {
            await app.server.log.filter { $0.path.hasPrefix("inventory/assignments") && $0.method != "GET" }
        }

        @Test("The person selects a spool for a slot without a question")
        func selectSpool() async throws {
            let (app, slots) = try await start()
            #expect(slots.state.spool(at: place(1, 0))?.colorName == "Lagoon")
            await select(app, slots, spool: 5, for: place(2, 0))
            await app.until("the slot has the spool") { slots.state.spool(at: place(2, 0))?.id == 5 }
            #expect(slots.state.result?.place == place(2, 0))
            #expect(slots.state.result?.delivery == .sent)
            #expect(slots.state.choice == nil)
            #expect(slots.state.successes == 1)
            let sent = await changes(app)
            #expect(sent.count == 1)
            let body = try JSONDecoder().decode(JSONValue.self, from: #require(sent.first?.body))
            #expect(body == .object([
                "spool_id": .number(5), "printer_id": .number(2), "ams_id": .number(0), "tray_id": .number(0),
                "move": .bool(true),
            ]))
        }

        @Test("The spools that fit the slot come first, and the spool of the slot is not in the list")
        func order() async throws {
            let (app, slots) = try await start()
            app.perform("chooseSpool", input(place(2, 0)))
            await app.until("the spools are there") { slots.state.spools != nil }
            // The slot has a blue PLA.
            let spools = slots.state.candidates(for: place(2, 0))
            #expect(spools.first?.colorName == "Ocean")
            #expect(spools.prefix(5).allSatisfy { $0.material == "PLA" })
            #expect(spools.count == 8)
            #expect(!slots.state.candidates(for: place(1, 0)).contains { $0.id == 1 })
        }

        @Test("A spool of a different slot moves only after a question")
        func move() async throws {
            let (app, slots) = try await start()
            await select(app, slots, spool: 7, for: place(2, 1))
            #expect(slots.state.question?.from == place(3, 0))
            #expect(slots.state.question?.isPrinting == false)
            app.perform("cancelSlot")
            #expect(await changes(app).isEmpty)
            app.perform("selectSpool", id: 7)
            app.perform("confirmSlot")
            await app.until("the spool moved") { slots.state.place(of: 7) == place(2, 1) }
            #expect(slots.state.spool(at: place(3, 0)) == nil)
        }

        @Test("The slot of a print asks first")
        func slotOfPrint() async throws {
            let (app, slots) = try await start()
            await select(app, slots, spool: 5, for: place(1, 0))
            #expect(slots.state.question?.isPrinting == true)
            #expect(await changes(app).isEmpty)
            app.perform("confirmSlot")
            await app.until("the slot has the new spool") { slots.state.spool(at: place(1, 0))?.id == 5 }
            // The old spool stays in the inventory.
            #expect(slots.state.place(of: 1) == nil)
            #expect(slots.state.spools?.contains { $0.id == 1 } == true)
        }

        @Test("An empty slot gets its values later")
        func emptySlot() async throws {
            let (app, slots) = try await start()
            await select(app, slots, spool: 5, for: place(2, 2))
            await app.until("the spool is saved") { slots.state.result?.delivery == .waitsForSpool }
        }

        @Test("An offline printer keeps the assignment")
        func offlinePrinter() async throws {
            let (app, slots) = try await start("filament") { server in
                await server.change(printer: 2) { $0.activity = .offline }
            }
            app.perform("chooseSlot", .object(["spool": .number(5)]))
            await app.until("the spools are there") { slots.state.spools != nil }
            app.perform("selectSlot", input(place(2, 0)))
            await app.until("the spool is saved") { slots.state.result?.delivery == .waitsForPrinter }
            #expect(slots.state.place(of: 5) == place(2, 0))
        }

        @Test("The person removes a spool, and the inventory keeps it")
        func remove() async throws {
            let (app, slots) = try await start("filament")
            app.perform("removeSpool", input(place(3, 0)))
            await app.until("the slot is free") { slots.state.assignments?.count == 4 }
            #expect(slots.state.error == nil)
            #expect(await changes(app).map(\.path) == ["inventory/assignments/3/0/0"])
            #expect(app.app.main?.filament.state.spools.contains { $0.id == 7 } == true)
        }

        @Test("Somebody removed the spool first")
        func alreadyRemoved() async throws {
            let (app, slots) = try await start()
            await app.server.clearPlace(printer: 3, unit: 0, slot: 0)
            app.perform("removeSpool", input(place(3, 0)))
            await app.until("the list is new") { slots.state.assignments?.count == 4 && !slots.state.isSaving }
            #expect(slots.state.error == nil)
        }

        @Test("With Spoolman, the app sends no assignment")
        func spoolman() async throws {
            let (app, slots) = try await start { await $0.setUsesSpoolman(true) }
            #expect(slots.state.usesSpoolman)
            app.perform("chooseSpool", input(place(2, 0)))
            #expect(slots.state.choice == nil)
            app.perform("removeSpool", input(place(3, 0)))
            #expect(await changes(app).isEmpty)
        }

        @Test("A key without the right for the inventory still shows the assignments")
        func noRight() async throws {
            let (app, slots) = try await start()
            await app.server.fail("inventory/assignments", status: 403)
            await select(app, slots, spool: 5, for: place(2, 0))
            await app.until("the app knows the reason") { slots.state.lacksRight }
            #expect(slots.state.assignments?.count == 5)
            #expect(!slots.state.canChange)
        }

        @Test("A failure keeps the list open for a second try")
        func failure() async throws {
            let (app, slots) = try await start()
            await app.server.fail("inventory/assignments", status: 500)
            await select(app, slots, spool: 5, for: place(2, 0))
            await app.until("the error is there") { slots.state.error != nil && !slots.state.isSaving }
            #expect(slots.state.choice == .spool(for: place(2, 0)))
            await app.server.heal()
            app.perform("selectSpool", id: 5)
            await app.until("the slot has the spool") { slots.state.place(of: 5) == place(2, 0) }
            #expect(slots.state.error == nil)
        }

        @Test("A change by a different person appears without a refresh")
        func liveChange() async throws {
            let (app, slots) = try await start()
            await app.until("the socket is open") { await app.server.openSockets > 0 }
            await app.server.clearPlace(printer: 1, unit: 0, slot: 1)
            await app.server.broadcast(#"{"type":"spool_assignment_changed"}"#)
            await app.until("the slot is free") { slots.state.spool(at: place(1, 1)) == nil }
        }
    }
}
