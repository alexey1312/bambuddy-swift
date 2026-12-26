#if os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import BambuddyDemo
    import LayerbayDesign
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        /// The failure detection sees a problem on the first printer.
        @Test func alarm() async throws {
            let server = DemoServer()
            await server.setVerdict(.failure, printer: 1)
            await server.setVerdict(.error, printer: 3)
            let app = AppModel(services: AppServices(store: MemorySessionStore(), makeDemo: { server }))
            app.send(.start)
            app.connection?.send(.startDemo)
            for _ in 0 ..< 200 where app.main?.watch.state.hasAlarm(1) != true {
                try await Task.sleep(for: .milliseconds(20))
            }
            let main = try #require(app.main)
            try #require(main.watch.state.hasAlarm(1))
            try await draw("alarm-list", Self.phone, PrinterListView(main: main, isWide: false).list)
            main.printers.send(.openPrinter(1))
            let detail = try #require(main.printers.detail)
            try await draw("alarm", Self.phone, PrinterDetailView(main: main, detail: detail))
            detail.send(.openPanel(.watch))
            main.watch.send(.loadEvents)
            for _ in 0 ..< 200 where main.watch.state.events == nil {
                try await Task.sleep(for: .milliseconds(20))
            }
            try await draw(
                "alarm-panel", CGSize(width: 440, height: 620),
                PrinterPanelView(store: Store.of(detail), watch: Store.of(main.watch), slots: Store.of(main.slots)),
            )
            app.close()
        }

        @Test func checks() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            main.printers.send(.openPrinter(1))
            let detail = try #require(main.printers.detail)
            for _ in 0 ..< 200 where detail.state.status.checks == nil || main.watch.state.verdict(1) == nil {
                try await Task.sleep(for: .milliseconds(20))
            }
            detail.send(.openPanel(.checks))
            let panel = PrinterPanelView(
                store: Store.of(detail), watch: Store.of(main.watch), slots: Store.of(main.slots),
            )
            try await draw("checks", CGSize(width: 402, height: 720), panel)
            try await draw(
                "checks-large", CGSize(width: 402, height: 1100), panel.environment(\.dynamicTypeSize, .accessibility2),
            )
            try await draw(
                "checks-row", CGSize(width: 402, height: 80), ChecksRow(store: Store.of(detail)).padding(Space.regular),
            )
            app.close()
        }

        @Test func search() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            main.send(.selectSection(.history))
            main.archive.send(.search("синие pla до 2 часов"))
            for _ in 0 ..< 200 where main.archive.state.isLoading || !main.archive.state.hasLoaded {
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(main.archive.state.prints.allSatisfy { $0.name == "Ribbed planter" })
            try await draw("search", Self.phone, ArchiveView(main: main, isWide: false).list)
            app.close()
        }
    }
#endif
