#if os(macOS)
    import AppKit
    import BambuddyCore
    import BambuddyDemo
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    /// Draws each screen with the demo data. `RENDER_SCREENS=folder` also saves the pictures.
    /// `RENDER_LANGUAGE=ru` draws the texts in a different language.
    @MainActor
    @Suite(.serialized)
    struct ScreenTests {
        static let phone = CGSize(width: 393, height: 852)
        static let wide = CGSize(width: 1180, height: 780)

        init() throws {
            if let language = ProcessInfo.processInfo.environment["RENDER_LANGUAGE"] {
                let folder = try #require(Texts.module.path(forResource: language, ofType: "lproj"))
                Texts.bundle = try #require(Bundle(path: folder))
            }
        }

        func demo() async throws -> AppModel {
            let app = AppModel(services: AppServices(store: MemorySessionStore()))
            app.send(.start)
            app.connection?.send(.startDemo)
            for _ in 0 ..< 200 where app.main?.printers.state.hasLoaded != true {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(app.main?.printers.state.hasLoaded == true)
            return app
        }

        func draw(_ name: String, _ size: CGSize, _ view: some View) async throws {
            for scheme in [ColorScheme.light, .dark] {
                let host = NSHostingView(
                    rootView: view.frame(width: size.width, height: size.height)
                        .background(Color.app(.base)).environment(\.colorScheme, scheme),
                )
                let window = NSWindow(
                    contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered,
                    defer: false,
                )
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                window.contentView = host
                // The window stays out of the screen: only its content is drawn.
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(name == "connection" ? 3000 : 1200))
                host.layoutSubtreeIfNeeded()
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                #expect(png.count > 5000, "\(name) is empty")
                if let folder = ProcessInfo.processInfo.environment["RENDER_SCREENS"] {
                    let suffix = scheme == .dark ? "dark" : "light"
                    try png.write(to: URL(filePath: folder).appending(path: "\(name)-\(suffix).png"))
                }
                window.contentView = nil
            }
        }

        @Test func connection() async throws {
            let app = AppModel(services: AppServices(store: MemorySessionStore()))
            app.send(.start)
            try await draw("connection", Self.phone, ConnectionView(store: Store.of(#require(app.connection))))
        }

        @Test func printers() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            try await draw("printers", Self.phone, PrinterListView(main: main, isWide: false).list)
            for id in main.printers.state.printers.map(\.id) {
                main.printers.send(.openPrinter(id))
                let detail = try #require(main.printers.detail)
                try await draw(
                    "printer-\(id)",
                    CGSize(width: 393, height: 1100),
                    PrinterDetailView(main: main, detail: detail),
                )
            }
            app.close()
        }

        @Test func sections() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            for section in AppSection.allCases {
                main.send(.selectSection(section))
                try await Task.sleep(for: .milliseconds(300))
            }
            try await draw("queue", Self.phone, QueueView(main: main))
            try await draw("archive", Self.phone, ArchiveView(main: main, isWide: false).list)
            try await draw("filament", Self.phone, FilamentView(main: main))
            let print = try #require(main.archive.state.prints.first)
            main.archive.send(.openPrint(print.id))
            try await draw(
                "print", Self.phone, PrintDetailView(print: print, store: Store.of(main.archive), images: main.images),
            )
            main.archive.send(.requestPrintAgain)
            try await draw(
                "print-again",
                CGSize(width: 393, height: 500),
                PrintAgainSheet(name: print.name, store: Store.of(main.archive)),
            )
            try await draw("settings", Self.phone, SettingsView(store: Store.of(main.settings)) {})
            app.close()
        }

        @Test func wideWindow() async throws {
            let app = try await demo()
            try await draw("mac", Self.wide, RootView(app))
            app.close()
        }

        /// An iPad in portrait shows one column. A change of section with an open printer stopped the app there.
        @Test func sectionsInANarrowWindow() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            let size = CGSize(width: 834, height: 900)
            let host = NSHostingView(rootView: RootView(app).frame(width: size.width, height: size.height))
            let window = NSWindow(
                contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false,
            )
            window.isReleasedWhenClosed = false
            window.contentView = host
            func settle() async throws {
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(500))
            }
            try await settle()
            main.printers.send(.openPrinter(1))
            try await settle()
            for section in [AppSection.queue, .archive, .filament, .printers] {
                main.send(.selectSection(section))
                try await settle()
                #expect(main.state.section == section)
            }
            window.contentView = nil
            app.close()
        }
    }
#endif
