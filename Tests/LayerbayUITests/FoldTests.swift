#if os(macOS)
    import AppKit
    import BambuddyAPI
    import BambuddyCore
    import BambuddyDemo
    import LayerbayDesign
    @testable import LayerbayUI
    import SwiftUI
    import Testing
    import WebKit

    /// The layouts of a foldable phone. The sizes are those of the iPhone Duo inside its safe area.
    @MainActor
    @Suite(.serialized)
    struct FoldTests {
        static let open = CGSize(width: 867, height: 635)
        static let standing = CGSize(width: 669, height: 771)
        static let closed = CGSize(width: 382, height: 644)
        static let lying = CGSize(width: 594, height: 432)

        static func book(isActive: Bool = true) -> Fold {
            Fold(frame: CGRect(x: 455.5, y: 0, width: 40, height: 635), isActive: isActive)
        }

        static func table(isActive: Bool = true) -> Fold {
            Fold(frame: CGRect(x: 0, y: 373.5, width: 669, height: 40), isActive: isActive)
        }

        // MARK: Rules

        @Test func verticalFoldIsBetweenTwoParts() {
            let flat = WindowShape(size: Self.open, fold: Self.book(isActive: false))
            let folded = WindowShape(size: Self.open, fold: Self.book())
            #expect(folded.page == .sides(first: 455.5, gap: 40))
            #expect(flat.page == folded.page, "a fold must not move the parts")
            #expect(flat.isWide && folded.isWide)
        }

        @Test func horizontalFoldDividesOnlyAFoldedPhone() {
            #expect(WindowShape(size: Self.standing, fold: Self.table()).page == .stacked(first: 373.5, gap: 40))
            #expect(WindowShape(size: Self.standing, fold: Self.table(isActive: false)).page == .column)
            #expect(!WindowShape(size: Self.standing, fold: Self.table()).isWide)
        }

        @Test func sizesWithoutAFold() {
            #expect(WindowShape(size: Self.closed).page == .column)
            #expect(WindowShape(size: Self.lying).page == .low)
            // The page next to a list on an Android tablet pose has room for one column only.
            #expect(WindowShape(size: CGSize(width: 500, height: 428)).page == .column)
            #expect(!WindowShape(size: CGSize(width: 800, height: 380)).isWide, "a low window has no room for a list")
            #expect(WindowShape(size: CGSize(width: 760, height: 800)).isWide)
            #expect(!WindowShape(size: CGSize(width: 759, height: 800)).isWide)
        }

        @Test func tabletOnItsSideHasTwoPartsNextToTheList() {
            #expect(WindowShape(size: CGSize(width: 940, height: 571)).page == .sides(first: 470, gap: 1))
            #expect(WindowShape(size: CGSize(width: 940, height: 571)).sides == nil, "there is no fold")
            #expect(WindowShape(size: CGSize(width: 940, height: 700)).page == .column)
            #expect(WindowShape(size: CGSize(width: 700, height: 571)).page == .column)
        }

        @Test func aTabletHasMoreCellsInARow() {
            #expect(columnCount(width: 380, minimum: 150, spacing: 12, phone: 2) == 2)
            #expect(columnCount(width: 968, minimum: 150, spacing: 12, phone: 2) == 6)
            #expect(columnCount(width: 728, minimum: 300, spacing: 12, phone: 1) == 2)
            #expect(columnCount(width: 600, minimum: 600, spacing: 16, phone: 1) == 1)
        }

        @Test func foldOutsideAPartHasNoEffect() {
            // The page at the second side of the fold.
            let second = WindowShape(CGRect(x: 495.5, y: 0, width: 371.5, height: 635), fold: Self.book())
            #expect(second.page == .column)
            // A view that starts lower gets the fold in its own coordinates.
            let page = WindowShape(CGRect(x: 0, y: 50, width: 669, height: 721), fold: Self.table())
            #expect(page.page == .stacked(first: 323.5, gap: 40))
        }

        @Test func tabletopOfAnAndroidPhoneHasBothParts() {
            let fold = Fold(frame: CGRect(x: 0, y: 317, width: 841, height: 40), isActive: true)
            let page = WindowShape(CGRect(x: 341, y: 109, width: 500, height: 428), fold: fold)
            #expect(page.page == .stacked(first: 208, gap: 40))
        }

        // MARK: A fold with an open app

        @Test func foldKeepsThePlace() async throws {
            let app = try await ScreenTests().demo()
            let main = try #require(app.main)
            main.printers.send(.openPrinter(1))
            let detail = try #require(main.printers.detail)
            let window = Window(PrinterListView(main: main, isWide: false), Self.closed)
            defer { window.close() }
            try await window.settle()
            let page = try #require(window.scrolls.max { $0.height < $1.height })
            page.view.contentView.scroll(to: CGPoint(x: 0, y: 200))
            page.view.reflectScrolledClipView(page.view.contentView)
            try await window.settle()

            window.fold = Self.book()
            window.size = Self.open
            try await window.settle()
            #expect(window.scrolls.contains { abs($0.y - 200) < 2 && $0.view.frame.width < 380 }, "\(window.scrolls)")

            window.fold = nil
            window.size = Self.closed
            try await window.settle()
            #expect(window.scrolls.contains { abs($0.y - 200) < 2 }, "\(window.scrolls)")
            #expect(main.printers.detail === detail)
            app.close()
        }

        @Test func layoutDoesNotOpenAPrinterForThePerson() async throws {
            let app = try await ScreenTests().demo()
            let main = try #require(app.main)
            let window = Window(PrinterListView(main: main, isWide: false), Self.closed)
            defer { window.close() }
            try await window.settle()
            #expect(main.printers.state.opened == nil)
            window.fold = Self.book()
            window.size = Self.open
            try await window.settle()
            #expect(main.printers.state.opened != nil)
            #expect(main.printers.state.isPreselected)
            window.fold = nil
            window.size = Self.closed
            try await window.settle()
            // The list is the only scroll view: no page is above it.
            #expect(window.scrolls.count == 1, "\(window.scrolls)")
            app.close()
        }

        @Test func foldKeepsAnOpenPanel() async throws {
            let app = try await ScreenTests().demo()
            let main = try #require(app.main)
            main.printers.send(.openPrinter(1))
            let detail = try #require(main.printers.detail)
            let window = Window(PrinterListView(main: main, isWide: false), Self.closed)
            defer { window.close() }
            try await window.settle()
            detail.send(.openPanel(.heater(.bed)))
            try await window.settle()
            #expect(window.panels == 1)
            window.fold = Self.book()
            window.size = Self.open
            try await window.settle()
            #expect(window.panels == 1)
            #expect(detail.state.panel == .heater(.bed))
            detail.send(.closePanel)
            try await window.settle()
            app.close()
        }

        /// A new web view loads the page again. This test opens the site, so CI does not run it.
        @Test(.enabled(if: ProcessInfo.processInfo.environment["LOAD_SITE"] != nil))
        func foldKeepsTheWebPage() async throws {
            let session = try SavedSession(
                address: #require(ServerAddress("bambuddy.local")), credential: Credential.none,
            )
            let app = AppModel(services: AppServices(transport: DemoServer(), store: MemorySessionStore(session)))
            app.send(.start)
            let main = try #require(app.main)
            main.send(.selectSection(.models))
            main.send(.selectModelsPage(.makerWorld))
            let window = Window(ModelsView(main: main, isWide: false), Self.closed)
            defer { window.close() }
            try await window.settle()
            let page = try #require(window.webView)
            window.fold = Self.book()
            window.size = Self.open
            try await window.settle()
            #expect(window.webView === page)
            window.fold = nil
            window.size = Self.closed
            try await window.settle()
            #expect(window.webView === page)
            app.close()
        }

        @Test func aListHasTheTitleOfItsSection() async throws {
            let app = try await ScreenTests().demo()
            let main = try #require(app.main)
            let window = Window(PrinterListView(main: main, isWide: false), Self.closed)
            defer { window.close() }
            try await window.settle()
            let title = window.title
            #expect(!title.isEmpty)
            window.fold = Self.book()
            window.size = Self.open
            try await window.settle()
            #expect(main.printers.state.opened != nil)
            #expect(window.title == title, "the printer next to the list has no title")
            app.close()
        }

        @Test func controlsDoNotCoverAProblemWithButtons() {
            var status = PrinterStatus()
            status.phase = .paused
            #expect(PrinterDetailView.floatsControls(status, isLargeText: false))
            #expect(!PrinterDetailView.floatsControls(status, isLargeText: true))
            var problem = PrinterProblem(code: "05008051", severity: .warning, text: "A problem.", hasAction: true)
            status.problems = [problem]
            #expect(PrinterDetailView.floatsControls(status, isLargeText: false))
            problem.answers = [.retrySolved]
            status.problems = [problem]
            #expect(!PrinterDetailView.floatsControls(status, isLargeText: false))
        }

        // MARK: Pictures

        @Test(arguments: ["closed", "lying", "open", "book", "standing", "table"])
        func printer(pose: String) async throws {
            let app = try await ScreenTests().demo()
            let main = try #require(app.main)
            main.printers.send(.openPrinter(1))
            let (size, fold): (CGSize, Fold?) = switch pose {
            case "closed": (Self.closed, nil)
            case "lying": (Self.lying, nil)
            case "open": (Self.open, Self.book(isActive: false))
            case "book": (Self.open, Self.book())
            case "standing": (Self.standing, Self.table(isActive: false))
            default: (Self.standing, Self.table())
            }
            if size == Self.open {
                let view = PrinterListView(main: main, isWide: true).environment(\.drawnFold, fold)
                try await ScreenTests().draw("fold-list-\(pose)", size, view)
            }
            let detail = try PrinterDetailView(main: main, detail: #require(main.printers.detail))
            try await ScreenTests().draw("fold-page-\(pose)", size, detail.environment(\.drawnFold, fold))
            app.close()
        }

        @Test(arguments: ["lying", "book", "table"])
        func tour(pose: String) async throws {
            let app = AppModel(services: AppServices(store: MemorySessionStore()))
            app.send(.start)
            app.send(.openTour)
            let tour = try #require(app.tour)
            for _ in 0 ..< 3 {
                tour.send(.next)
            }
            let size = pose == "lying" ? Self.lying : pose == "book" ? Self.open : Self.standing
            let fold = pose == "lying" ? nil : pose == "book" ? Self.book() : Self.table()
            try await ScreenTests().draw(
                "fold-tour-\(pose)", size, TourView(store: Store.of(tour)).environment(\.drawnFold, fold),
            )
        }

        @Test func sections() async throws {
            let app = try await ScreenTests().demo()
            let main = try #require(app.main)
            main.send(.selectSection(.models))
            for _ in 0 ..< 200 where !main.library.state.hasLoaded {
                try await Task.sleep(for: .milliseconds(20))
            }
            try main.library.send(.openFile(#require(main.library.state.files.first).id))
            try await ScreenTests().draw(
                "fold-models", Self.open, ModelsView(main: main, isWide: true).environment(\.drawnFold, Self.book()),
            )
            main.send(.selectSection(.history))
            for _ in 0 ..< 200 where !main.archive.state.hasLoaded {
                try await Task.sleep(for: .milliseconds(20))
            }
            try await ScreenTests().draw(
                "fold-history", Self.open, ArchiveView(main: main, isWide: true).environment(\.drawnFold, Self.book()),
            )
            app.close()
        }
    }

    /// A window that changes its size and its fold while a view is open.
    @MainActor
    final class Window {
        private let state = WindowState()
        private let window: NSWindow
        private let host: NSView

        init(_ view: some View, _ size: CGSize) {
            state.size = size
            let host = NSHostingView(rootView: FoldingView(state: state, content: view))
            host.sceneBridgingOptions = .all
            self.host = host
            window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled],
                backing: .buffered, defer: false,
            )
            window.isReleasedWhenClosed = false
            window.contentView = host
            // A sheet needs a window on the screen list. This place is outside each screen.
            window.setFrameOrigin(CGPoint(x: -20000, y: -20000))
            window.orderBack(nil)
        }

        var title: String {
            window.title
        }

        var size: CGSize {
            get { state.size }
            set { state.size = newValue }
        }

        var fold: Fold? {
            get { state.fold }
            set { state.fold = newValue }
        }

        func settle() async throws {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(900))
            host.layoutSubtreeIfNeeded()
        }

        func close() {
            window.sheets.forEach { window.endSheet($0) }
            window.orderOut(nil)
            window.contentView = nil
        }

        var webView: WKWebView? {
            func find(_ view: NSView) -> WKWebView? {
                view as? WKWebView ?? view.subviews.lazy.compactMap(find).first
            }
            return find(host)
        }

        /// The sheets above the window.
        var panels: Int {
            window.sheets.count
        }

        /// The scroll views with more content than room.
        var scrolls: [Scroll] {
            func all(_ view: NSView) -> [NSScrollView] {
                ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(all)
            }
            return all(host).map(Scroll.init).filter { $0.height > $0.view.contentView.bounds.height + 50 }
        }

        @MainActor
        struct Scroll: @preconcurrency CustomStringConvertible {
            let view: NSScrollView

            var y: Double {
                view.contentView.bounds.minY
            }

            var height: Double {
                Double(view.documentView?.frame.height ?? 0)
            }

            var description: String {
                "width \(view.frame.width), y \(y) of \(height)"
            }
        }
    }

    @MainActor
    @Observable
    final class WindowState {
        var size = CGSize.zero
        var fold: Fold?
    }

    struct FoldingView<Content: View>: View {
        let state: WindowState
        let content: Content

        var body: some View {
            content.frame(width: state.size.width, height: state.size.height)
                .environment(\.drawnFold, state.fold)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
#endif
