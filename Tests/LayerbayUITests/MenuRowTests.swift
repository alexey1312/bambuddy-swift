#if os(macOS)
    import AppKit
    import BambuddyCore
    import LayerbayDesign
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    /// The width of a row in a card on an iPhone with 375 points.
    private let narrow = 311.0

    @MainActor
    @Suite("A row with a menu")
    struct MenuRowTests {
        private func height(_ name: String, _ value: String, width: Double = narrow) -> Double {
            let row = MenuRowParts(name: name, detail: nil, role: .detail) { MenuValue(text: value) }
            return NSHostingController(rootView: row).sizeThatFits(in: CGSize(width: width, height: 1000)).height
        }

        @Test("A short value stays in the line of the name")
        func short() {
            #expect(height("Printer", "1 · Tray") == Target.height)
        }

        @Test(
            "A long value gets its own lines, and the row grows with them",
            arguments: ["Process", "Процесс", "Үдеріс"],
        )
        func long(_ name: String) {
            let long = "0.10mm High Quality @BBL H3C 0.2 nozzle"
            let twice = long + " " + long
            #expect(height(name, twice) > height(name, long))
            // The text alone in this width: the row has all its lines and the name.
            let text = NSHostingController(rootView: MenuValue(text: twice))
                .sizeThatFits(in: CGSize(width: narrow, height: 1000)).height
            #expect(height(name, twice) > text)
            #expect(height(name, long, width: 600) == Target.height)
        }
    }

    extension ScreenTests {
        /// The profiles of the H3C have the longest names.
        @Test func longProfileNames() async throws {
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
            main.importer.send(.selectPreset(.printer, "Bambu Lab H3C 0.2 nozzle"))
            let form = try #require(main.importer.state.slice)
            #expect(form.canSlice && form.process?.name == "0.10mm High Quality @BBL H3C 0.2 nozzle")
            try await draw(
                "slice-long-names", CGSize(width: 480, height: 900),
                ImportView(store: Store.of(main.importer), images: main.images),
            )
        }
    }
#endif
