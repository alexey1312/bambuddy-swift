#if os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    @MainActor
    @Suite("Words for a color")
    struct ColorWordTests {
        @Test("Each color of the list has its own word")
        func own() {
            for color in ColorChoice.colors {
                #expect(ColorChoice.nearest(color) == ColorChoice.word(color))
            }
        }

        @Test("A color that is not in the list gets the nearest word")
        func nearest() {
            #expect(ColorChoice.nearest("2F5FA8") == L("Blue"))
            #expect(ColorChoice.nearest("000000") == L("Black"))
            #expect(ColorChoice.nearest(nil) == L("Filament"))
        }
    }

    extension ScreenTests {
        @Test func printStart() async throws {
            let main = try #require(try await demo().main)
            func settle(_ isDone: () -> Bool) async throws {
                for _ in 0 ..< 200 where !isDone() {
                    try await Task.sleep(for: .milliseconds(20))
                }
                try #require(isDone())
            }
            main.send(.selectSection(.models))
            try await settle { main.library.state.hasLoaded }
            let model = main.printStart
            main.library.send(.openFile(207))
            main.library.send(.requestQueue)
            try await settle { model.state.plates != nil }
            let view = PrintStartView(store: Store.of(model), images: main.images)
            try await draw("print-start", CGSize(width: 480, height: 852), view)
            model.send(.setOwnSlots(true))
            model.send(.setStart(.atTime))
            model.send(.setCopies(3))
            try await draw("print-start-slots", CGSize(width: 480, height: 1220), view)
            model.send(.openColor(3))
            model.send(.selectSlot(filament: 3, slot: 1))
            try await draw("print-start-wide", CGSize(width: 951, height: 669), view)
            model.send(.setDate(.distantPast))
            model.send(.confirm)
            model.send(.selectPrinter(2))
            try await draw("print-start-missing", CGSize(width: 480, height: 1220), view)
            var options = PrintOptions()
            options.hasTimelapse = true
            model.send(.setOptions(options))
            try await draw(
                "print-options", CGSize(width: 393, height: 620),
                PrintOptionList(store: Store.of(model), isOpen: true).padding(Space.regular),
            )
        }

        @Test func sliceColors() async throws {
            let main = try #require(try await demo().main)
            func settle(_ isDone: () -> Bool) async throws {
                for _ in 0 ..< 200 where !isDone() {
                    try await Task.sleep(for: .milliseconds(20))
                }
                try #require(isDone())
            }
            main.send(.selectSection(.models))
            try await settle { main.library.state.hasLoaded }
            main.library.send(.openFile(204))
            main.library.send(.slice)
            try await settle { main.importer.state.hasSlicer == true }
            main.importer.send(.slice)
            try await settle { main.importer.state.slice?.canSlice == true }
            try await draw(
                "slice-colors", CGSize(width: 480, height: 900),
                ImportView(store: Store.of(main.importer), images: main.images),
            )
        }
    }
#endif
