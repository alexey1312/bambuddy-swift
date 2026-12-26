#if os(macOS)
    import AppKit
    import BambuddyAPI
    import BambuddyCore
    import BambuddyDemo
    import LayerbayDesign
    @testable import LayerbayUI
    @testable import LayerbayWidget
    import SwiftUI
    import Testing
    import WebKit
    import WidgetKit

    /// Draws each screen with the demo data. `RENDER_SCREENS=folder` also saves the pictures.
    /// `RENDER_LANGUAGE=ru` draws the texts in a different language.
    @MainActor
    @Suite(.serialized)
    struct ScreenTests {
        static let phone = CGSize(width: 393, height: 852)
        static let wide = CGSize(width: 1180, height: 780)

        init() throws {
            if let language = ProcessInfo.processInfo.environment["RENDER_LANGUAGE"] {
                try Texts.select(#require(Language(rawValue: language)))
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
                let bitmap = try #require(Self.bitmap(host))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                // A widget is small, so its picture is small too.
                #expect(png.count > (size.width < 200 ? 1500 : 5000), "\(name) is empty")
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
            try await draw("history", Self.phone, ArchiveView(main: main, isWide: false).list)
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

        @Test func records() async throws {
            let main = try #require(try await demo().main)
            main.send(.selectSection(.history))
            main.send(.selectHistoryPage(.statistics))
            for _ in 0 ..< 200 where main.statistics.state.statistics == nil {
                try await Task.sleep(for: .milliseconds(20))
            }
            try await draw("statistics", CGSize(width: 393, height: 1100), ArchiveView(main: main, isWide: false))
            main.statistics.send(.selectBar(28))
            try await draw("statistics-wide", Self.wide, ArchiveView(main: main, isWide: true))
            main.send(.selectSection(.filament))
            for _ in 0 ..< 200 where !main.filament.state.hasLoaded {
                try await Task.sleep(for: .milliseconds(20))
            }
            main.filament.send(.openSpool(main.filament.state.spools[1].id))
            try await draw(
                "spool", CGSize(width: 440, height: 680), SpoolForm(
                    store: Store.of(main.filament),
                    slots: Store.of(main.slots),
                ),
            )
        }

        @Test func care() async throws {
            let main = try #require(try await demo().main)
            main.printers.send(.openPrinter(1))
            let detail = try #require(main.printers.detail)
            for _ in 0 ..< 200 where detail.care.state.tasks == nil || detail.care.state.plug == nil {
                try await Task.sleep(for: .milliseconds(20))
            }
            detail.send(.openPanel(.dryer(0)))
            for _ in 0 ..< 200 where !detail.state.drying.isReady {
                try await Task.sleep(for: .milliseconds(20))
            }
            detail.send(.setDryingDelay(6))
            detail.send(.startDrying)
            for _ in 0 ..< 200 where detail.state.planned.isEmpty {
                try await Task.sleep(for: .milliseconds(20))
            }
            detail.send(.setDryingDelay(3))
            try await draw(
                "dryer-later",
                CGSize(width: 440, height: 760),
                PrinterPanelView(store: Store.of(detail), watch: Store.of(main.watch), slots: Store.of(main.slots)),
            )
            let store = Store.of(detail.care)
            try await draw("care", CGSize(width: 393, height: 220), CareSection(store: store).padding(Space.regular))
            detail.care.send(.openTasks)
            try await draw("care-tasks", CGSize(width: 460, height: 620), CareTasksView(store: store))
        }

        @Test func library() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            main.send(.selectSection(.models))
            func settle(_ isDone: () -> Bool) async throws {
                for _ in 0 ..< 200 where !isDone() {
                    try await Task.sleep(for: .milliseconds(20))
                }
                try #require(isDone())
            }
            let library = main.library
            try await settle { library.state.hasLoaded }
            try await draw("library", Self.phone, ModelsView(main: main, isWide: false))
            library.send(.openFolder(2))
            try await draw("library-folder", Self.phone, ModelsView(main: main, isWide: false))
            library.send(.closeFolder)
            let file = try #require(library.state.files.first)
            library.send(.openFile(file.id))
            try await draw(
                "file", CGSize(width: 393, height: 960),
                FileDetailView(file: file, store: Store.of(library), images: main.images),
            )
            try await draw("library-wide", Self.wide, ModelsView(main: main, isWide: true))
            library.send(.requestQueue)
            try await draw(
                "file-queue", CGSize(width: 393, height: 600),
                FileDialogs(file: file, store: Store.of(library)).order,
            )
            app.close()
        }

        /// The panels of the printer. The size of a phone shows if a text is too long.
        @Test(arguments: [
            ("slot", 2, PrinterPanel.slot(0)), ("slot-loaded", 1, .slot(0)), ("dryer", 1, .dryer(0)),
            ("fan", 1, .fan(.aux)), ("heater", 2, .heater(.bed)), ("objects", 3, .objects), ("movement", 2, .movement),
        ])
        func panel(name: String, printer: Int, panel: PrinterPanel) async throws {
            let app = try await demo()
            let main = try #require(app.main)
            main.printers.send(.openPrinter(printer))
            let detail = try #require(main.printers.detail)
            detail.send(.openPanel(panel))
            for _ in 0 ..< 50 where !detail.state.drying.isReady && detail.state.skip.objects == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
            if panel == .objects {
                detail.send(.toggleObject(502))
            }
            if panel == .movement {
                detail.send(.move(.start))
                for _ in 0 ..< 100 where !detail.state.movement.isAtStart {
                    try await Task.sleep(for: .milliseconds(10))
                }
            }
            #expect(detail.state.panel == panel)
            try await draw(
                "panel-" + name,
                CGSize(width: 440, height: 900),
                PrinterPanelView(store: Store.of(detail), watch: Store.of(main.watch), slots: Store.of(main.slots)),
            )
            app.close()
        }

        @Test func widgets() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            let printers = main.printers.state.printers
            let address = try #require(ServerAddress("demo.local"))
            let session = SavedSession(address: address, credential: Credential.none, isDemo: true)
            let services = AppServices(store: MemorySessionStore(session))
            var covers: [Int: Data] = [:]
            for printer in printers {
                covers[printer.id] = await PrinterReader.cover(of: printer.id, services).flatMap(PrintersProvider.small)
            }
            let language = Texts.language
            func entry(_ content: WidgetContent) -> PrintersEntry {
                PrintersEntry(date: Date(), language: language, content: content)
            }
            let printing = printers.filter { $0.status.phase == .printing }
            let full = entry(.printers(printers, covers: covers))
            let small = CGSize(width: 170, height: 170)
            let medium = CGSize(width: 364, height: 170)
            for (name, size, entry, family) in [
                ("small", small, entry(.printers(printing, covers: covers)), WidgetFamily.systemSmall),
                (
                    "small-idle",
                    small,
                    entry(.printers(printers.filter { $0.status.phase == .idle }, covers: [:])),
                    .systemSmall
                ),
                ("medium", medium, full, .systemMedium),
                ("note", small, entry(.noSession), .systemSmall),
            ] {
                try await draw("widget-" + name, size, PrintersWidgetView(entry: entry, family: family).padding(16))
            }
            let print = try #require(printing.first.flatMap { LivePrint($0, now: Date()) })
            try await draw(
                "activity", CGSize(width: 370, height: 260), VStack(spacing: 12) {
                    LivePrintView(print: print, date: Date(), isStale: false)
                    LivePrintView(print: print, date: Date(), isStale: true)
                },
            )
            app.close()
        }

        @Test func virtualPrinter() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            let model = main.virtualPrinters
            for _ in 0 ..< 200 where model.state.content.printers.isEmpty {
                try await Task.sleep(for: .milliseconds(20))
            }
            let printer = try #require(model.state.content.printers.first)
            let store = Store.of(model)
            try await draw(
                "virtual-card", CGSize(width: 393, height: 340),
                VirtualPrinterList(store: store, images: main.images).padding(16).background(Color.app(.group)),
            )
            let queue = [11, 12, 13, 14, 15].map { TrayItem(id: "queue-\($0)", name: "", archiveID: 100 + $0 - 10) }
            try await draw(
                "virtual-queue", CGSize(width: 393, height: 340),
                VirtualPrinterCard(
                    printer: VirtualPrinter(id: 1, name: printer.name, mode: .queue), items: queue, images: main.images,
                ).padding(16).background(Color.app(.group)),
            )
            model.send(.open(printer.id))
            try await draw("virtual-review", Self.phone, VirtualPrinterView(store: store, images: main.images))
            app.close()
        }

        /// The names of the languages do not change, the other texts do.
        @Test func languages() {
            let before = Texts.language
            defer { Texts.select(before) }
            Texts.select(.english)
            let english = AppSection.allCases.map(\.word)
            #expect(english.last == "Filament")
            for language in [Language.russian, .kazakh] {
                Texts.select(language)
                #expect(AppSection.allCases.map(\.word) != english)
                #expect(Texts.locale.language.languageCode?.identifier == language.rawValue)
                #expect(Words.weight(3240).contains("3,2"))
                #expect(Words.weight(2000).contains("2 "))
                #expect(Words.number(0.28) == "0,28")
            }
            Texts.select(.system)
            #expect(Texts.bundle == Texts.module)
        }

        /// The demo does not load the site, so these pictures need no network.
        @Test func makerWorld() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            func settle(_ isDone: () -> Bool) async throws {
                for _ in 0 ..< 200 where !isDone() {
                    try await Task.sleep(for: .milliseconds(20))
                }
                try #require(isDone())
            }
            main.send(.selectSection(.models))
            main.send(.selectModelsPage(.makerWorld))
            try await draw("makerworld", Self.phone, ModelsView(main: main, isWide: false))
            let importer = main.importer
            main.browse.send(.save)
            try await settle { importer.state.step == .card }
            let sheet = CGSize(width: 480, height: 1100)
            let view = ImportView(store: Store.of(importer), images: main.images)
            try await draw("import-card", sheet, view)
            importer.send(.save)
            try await settle { importer.state.hasSlicer != nil }
            try await draw("import-saved", CGSize(width: 480, height: 680), view)
            importer.send(.slice)
            try await settle { importer.state.slice?.presets != nil }
            try await draw("import-slice", sheet, view)
            importer.send(.close)
            main.browse.send(.enterLink)
            try await settle { importer.state.isOpen && !importer.state.recent.isEmpty }
            try await draw("import-link", CGSize(width: 480, height: 680), view)
            let form = CloudForm(reason: .missing)
            try await draw(
                "import-cloud", Self.phone,
                VStack(alignment: .leading, spacing: 20) {
                    CloudSignInView(form: form, isExposed: true, store: Store.of(importer))
                }.padding(24),
            )
            app.close()
        }

        /// This test needs a network, so it runs only on demand: `LOAD_SITE=1 swift test --filter realSite`.
        @Test(.enabled(if: ProcessInfo.processInfo.environment["LOAD_SITE"] != nil), .timeLimit(.minutes(1)))
        func realSite() async throws {
            let server = DemoServer()
            let session = try SavedSession(
                address: #require(ServerAddress("bambuddy.local")),
                credential: Credential.none,
            )
            var opened: [URL] = []
            let app = AppModel(services: AppServices(
                transport: server, store: MemorySessionStore(session), open: { opened.append($0) },
            ))
            app.send(.start)
            let main = try #require(app.main)
            main.send(.selectSection(.models))
            main.send(.selectModelsPage(.makerWorld))
            let browse = main.browse
            let host = NSHostingView(rootView: ModelsView(main: main, isWide: false).frame(width: 430, height: 860))
            let window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 430, height: 860), styleMask: [.titled], backing: .buffered,
                defer: false,
            )
            window.isReleasedWhenClosed = false
            window.contentView = host
            func until(_ isDone: () -> Bool) async throws {
                for _ in 0 ..< 300 where !isDone() {
                    try await Task.sleep(for: .milliseconds(50))
                }
                try #require(isDone(), "\(browse.state)")
            }
            func web(_ view: NSView) -> WKWebView? {
                view as? WKWebView ?? view.subviews.lazy.compactMap { web($0) }.first
            }
            try await until { browse.state.address != nil }
            try await Task.sleep(for: .seconds(4))
            #expect(browse.state.link == nil)
            let page = try #require(web(host))
            try page.load(URLRequest(url: #require(URL(string: "https://makerworld.com/en/models/40146"))))
            try await until { browse.state.link?.model == 40146 }
            try await until { !page.isLoading && !browse.state.isLoading }
            // The site changes the address in this way without a page load.
            _ = try await page.evaluateJavaScript("history.pushState({}, '', '/en/models/40147#profileId-5'); 1")
            try await until { browse.state.link == ModelLink(model: 40147, profile: 5) }
            _ = try await page.evaluateJavaScript("location.href = 'https://example.com/'; 1")
            try await until { opened.map(\.absoluteString) == ["https://example.com/"] }
            #expect(browse.state.link?.model == 40147)
            #expect(!browse.state.hasFailed)
            if let folder = ProcessInfo.processInfo.environment["RENDER_SCREENS"] {
                try await Task.sleep(for: .seconds(3))
                let image = try await page.takeSnapshot(configuration: nil)
                try #require(image.tiffRepresentation).write(to: URL(filePath: folder).appending(path: "site.tiff"))
            }
            window.contentView = nil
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
            for section in [AppSection.queue, .models, .history, .filament, .printers] {
                main.send(.selectSection(section))
                try await settle()
                #expect(main.state.section == section)
            }
            window.contentView = nil
            app.close()
        }
    }

    private extension ScreenTests {
        /// `RENDER_SCALE=2` gives sharp pictures for the README.
        static func bitmap(_ view: NSView) -> NSBitmapImageRep? {
            guard let scale = ProcessInfo.processInfo.environment["RENDER_SCALE"].flatMap(Int.init) else {
                return view.bitmapImageRepForCachingDisplay(in: view.bounds)
            }
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * scale,
                pixelsHigh: Int(view.bounds.height) * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0,
            )
            bitmap?.size = view.bounds.size
            return bitmap
        }
    }
#endif
