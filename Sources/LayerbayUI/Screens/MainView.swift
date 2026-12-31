#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI
    #if os(iOS) || os(macOS)
        import StoreKit
    #endif

    typealias AppSection = BambuddyCore.Section

    struct MainView: View {
        let main: MainModel
        let store: MainStore
        let setup: PrinterSetupStore
        #if os(iOS)
            @Environment(\.horizontalSizeClass) var sizeClass
        #endif

        #if !os(Android)
            @Environment(\.dynamicTypeSize) var textSize
        #endif

        init(_ main: MainModel) {
            self.main = main
            store = Store.of(main)
            setup = Store.of(main.setup)
        }

        var body: some View {
            content
                .background { SuccessFeedback(main: main) }
                .sheet(isPresented: Binding(
                    get: { store.state.isSettingsOpen },
                    set: { if !$0 { store.send(.closeSettings) } },
                )) {
                    SettingsView(
                        store: Store.of(main.settings), tailnet: main.settings.tailnet, account: main.setup.account,
                        icon: main.settings.icon, main: store,
                    ) {
                        store.send(.closeSettings)
                    }
                }
                .sheet(isPresented: Binding(
                    get: { setup.state.isOpen }, set: { if !$0 { setup.send(.close) } },
                )) {
                    PrinterSetupView(main.setup)
                }
            #if os(iOS) || os(macOS)
                .modifier(RatingQuestion(store: store))
                .background { FileQuestions(store: Store.of(main.library)) }
            #endif
        }

        @ViewBuilder var content: some View {
            #if os(macOS)
                sidebar
            #elseif os(Android)
                tabs.background { FoldListener() }
            #else
                // A fold changes the size class of an iPhone. The tabs stay, so each section keeps its place.
                if sizeClass == .regular, UIDevice.current.userInterfaceIdiom == .pad {
                    sidebar
                } else {
                    tabs
                }
            #endif
        }

        var selection: Binding<AppSection> {
            Binding(get: { store.state.section }, set: { store.send(.selectSection($0)) })
        }

        var tabs: some View {
            TabView(selection: selection) {
                ForEach(AppSection.allCases) { section in
                    page(section)
                        .tabItem {
                            Label { Text(section.word) } icon: { section.icon.tab }
                        }
                        .badge(section == .printers ? store.state.attention + store.state.waitingFiles : 0)
                        .tag(section)
                }
            }
        }

        func page(_ section: AppSection) -> some View {
            #if os(Android)
                SizedSection(main: main, section: section)
            #else
                SectionScreen(main: main, section: section, isWide: false)
            #endif
        }

        #if !os(Android)
            var sidebar: some View {
                NavigationSplitView {
                    List(selection: Binding(
                        get: { AppSection?.some(store.state.section) },
                        set: { if let section = $0 { store.send(.selectSection(section)) } },
                    )) {
                        ForEach(AppSection.allCases) { section in
                            Label { Text(section.word) } icon: { section.icon.image }
                                .badge(section == .printers ? store.state.attention + store.state.waitingFiles : 0)
                                .tag(section)
                        }
                    }
                    .navigationTitle(Product.name)
                    .safeAreaInset(edge: .top) {
                        if store.state.hasServerMenu {
                            ServerMenu(store: store, isWide: true).padding(.horizontal, Space.regular)
                        }
                    }
                    .navigationSplitViewColumnWidth(min: 180, ideal: textSize.isAccessibilitySize ? 340 : 210)
                    .safeAreaInset(edge: .bottom) {
                        Button { store.send(.openSettings) } label: {
                            HStack(spacing: Space.small) {
                                IconView(.server)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(store.state.isDemo ? L("Demo") : store.state.serverName).role(.label)
                                    Text(L("Settings")).role(.small, .muted)
                                }
                                Spacer()
                            }
                            .padding(Space.regular)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } detail: {
                    // A list next to its detail needs this width. A narrow window shows one of them.
                    GeometryReader { area in
                        SectionScreen(
                            main: main,
                            section: store.state.section,
                            isWide: area.size.width >= WindowShape.wide,
                        )
                        .id(store.state.section)
                    }
                }
                .environment(\.hasSidebar, true)
            }
        #endif
    }

    #if os(Android)
        /// A section that reads the size of the window itself.
        /// On Android a tab keeps the values that it got when it opened. A value from the parent stays old after a
        /// fold.
        struct SizedSection: View {
            let main: MainModel
            let section: AppSection
            @Environment(\.horizontalSizeClass) var sizeClass

            var body: some View {
                SectionScreen(main: main, section: section, isWide: sizeClass == .regular)
            }
        }
    #endif

    struct SectionScreen: View {
        let main: MainModel
        let section: AppSection
        let isWide: Bool

        var body: some View {
            // Each section has a path of the same type. SwiftUI stops the app when a split view gets a different type.
            switch section {
            case .printers: PrinterListView(main: main, isWide: isWide)
            case .queue: QueueView(main: main)
            case .models: ModelsView(main: main, isWide: isWide)
            case .history: ArchiveView(main: main, isWide: isWide)
            case .filament: FilamentView(main: main)
            }
        }
    }

    #if os(iOS) || os(macOS)
        /// Shows the window of the system for a rating. The system decides if the person sees it.
        struct RatingQuestion: ViewModifier {
            let store: MainStore
            @Environment(\.requestReview) var requestReview

            func body(content: Content) -> some View {
                content.task(id: store.state.asksForRating) {
                    guard store.state.asksForRating else { return }
                    // The person sees the finished print first.
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { return }
                    requestReview()
                    store.send(.ratingShown)
                }
            }
        }
    #endif

    #if !os(Android)
        extension EnvironmentValues {
            /// The side bar shows the name of the server.
            @Entry var hasSidebar = false
        }
    #endif

    /// The title, the settings button and the notes that all sections have.
    struct SectionFrame: ViewModifier {
        let store: MainStore
        let section: AppSection
        #if !os(Android)
            @Environment(\.hasSidebar) var hasSidebar
        #endif

        /// A phone has no side bar with the server, so the first section has its name.
        var title: String {
            #if !os(Android)
                if hasSidebar { return section.word }
            #endif
            guard section == .printers else { return section.word }
            return store.state.hasServerMenu && !store.state.isDemo
                ? store.state.serverName : store.state.heading ?? section.word
        }

        var hasMenu: Bool {
            #if !os(Android)
                if hasSidebar { return false }
            #endif
            return section == .printers && store.state.hasServerMenu
        }

        func body(content: Content) -> some View {
            content
                .background(Color.app(.group))
                .navigationTitle(title)
                .toolbar {
                    if hasMenu {
                        ToolbarItem(placement: .navigation) { ServerMenu(store: store) }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button { store.send(.openSettings) } label: { Icon.gear.bar }
                            .accessibilityLabel(Text(L("Settings")))
                    }
                    #if os(macOS)
                        ToolbarItem(placement: .primaryAction) {
                            Button { store.send(.refresh) } label: { Icon.repeatPrint.bar }
                                .accessibilityLabel(Text(L("Refresh")))
                                .keyboardShortcut("r")
                        }
                    #endif
                }
        }
    }

    /// The slices that ended after their screen closed. A person can be in each section then.
    struct SliceNotes: View {
        let store: MainStore

        var body: some View {
            ForEach(store.state.slices) { slice in
                VStack(spacing: Space.tiny) {
                    Banner(text: text(slice), tone: slice.error == nil ? .active : .danger) {
                        store.send(.dismissSlice(slice.id))
                    }
                    if slice.sliced != nil {
                        QuietButton(L("Show in the library")) { store.send(.showSlice(slice.id)) }
                    }
                }
            }
        }

        func text(_ slice: SliceResult) -> String {
            if let error = slice.error {
                return L("“%1” is not sliced. %2", slice.title, error.message)
            }
            return Words.list(
                L("“%1” is sliced", slice.title), slice.seconds.map { Words.duration(seconds: $0) },
                slice.grams.map { Words.grams($0) },
                slice.hasIgnoredProfiles ? L("The slicer used the settings of the file, not your changes.") : nil,
            )
        }
    }

    /// The notes about the connection, at the start of each section.
    struct ConnectionNotes: View {
        let store: MainStore

        var body: some View {
            SliceNotes(store: store)
            if store.state.isStale {
                Banner(text: Words.list(
                    L("The server does not answer. This data is old."),
                    store.state.lastUpdate.map { L("Last update: %1", Words.time($0)) },
                ))
            }
            if store.state.isDemo {
                Text(L("Demo data. No real printer is connected.")).role(.small, .muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// The note about the old data already tells the person that the server does not answer.
    @MainActor
    func isKnown(_ error: UserError, _ main: MainStore) -> Bool {
        main.state.isStale && error.kind == .unreachable
    }

    /// A section before its first data: it loads, or it has a reason and a second try.
    struct LoadNote: View {
        let error: UserError?
        let onRetry: () -> Void

        var body: some View {
            if let error {
                EmptyNote(
                    icon: .server, title: L("No connection"), text: error.message, button: L("Try again"),
                    action: onRetry,
                )
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(Space.section)
            }
        }
    }

    extension View {
        func section(_ section: AppSection, _ store: MainStore) -> some View {
            modifier(SectionFrame(store: store, section: section))
        }

        /// A column with a readable width on a large screen.
        func column() -> some View {
            padding(Space.regular).readable(760)
        }
    }
#endif
