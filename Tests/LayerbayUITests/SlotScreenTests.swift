#if os(macOS)
    import BambuddyAPI
    @testable import BambuddyCore
    import BambuddyDemo
    import Foundation
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        private static let slotPanel = CGSize(width: 440, height: 800)

        /// The panel of a slot: its spool, the list of spools, the result, and a server that refuses a change.
        @Test func slotSpools() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            let slots = main.slots
            try await waitForSlots { slots.state.assignments != nil && !slots.state.printers.isEmpty }
            main.printers.send(.openPrinter(2))
            let detail = try #require(main.printers.detail)
            let id = try #require(detail.state.status.slots.first?.id)
            let place = try #require(detail.state.status.place(of: id, printer: 2))
            detail.send(.openPanel(.slot(id)))
            func panel() -> some View {
                PrinterPanelView(store: Store.of(detail), watch: Store.of(main.watch), slots: Store.of(slots))
            }
            try await draw("slot-free", Self.slotPanel, panel())
            slots.send(.choose(.spool(for: place)))
            try await waitForSlots { slots.state.spools != nil }
            try await draw("slot-choice", Self.slotPanel, panel())
            // The picture is complete, so the panel closed the list.
            slots.send(.choose(.spool(for: place)))
            slots.send(.selectSpool(5))
            try await waitForSlots { slots.state.result != nil }
            #expect(slots.state.spool(at: place)?.id == 5)
            try await draw("slot-spool", Self.slotPanel, panel())
            slots.receive(.removed(place, .failure(.forbidden)))
            try await draw("slot-no-right", Self.slotPanel, panel())
            app.close()
        }

        /// The form of a spool: its slot, and the list of slots.
        @Test func spoolSlot() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            let slots = main.slots
            main.send(.selectSection(.filament))
            try await waitForSlots {
                slots.state.assignments != nil && main.filament.state.hasLoaded && !slots.state.printers.isEmpty
            }
            try await draw("filament-slots", CGSize(width: 393, height: 852), FilamentView(main: main))
            main.filament.send(.openSpool(7))
            func form() -> some View {
                SpoolForm(store: Store.of(main.filament), slots: Store.of(slots))
            }
            try await draw("spool-slot", Self.slotPanel, form())
            slots.send(.choose(.slot(for: 7)))
            try await waitForSlots { slots.state.spools != nil }
            try await draw("spool-slots", Self.slotPanel, form())
            app.close()
        }

        private func waitForSlots(_ condition: () -> Bool) async throws {
            for _ in 0 ..< 200 where !condition() {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(condition())
        }
    }
#endif
