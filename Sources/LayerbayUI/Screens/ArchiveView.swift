#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct ArchiveView: View {
        let main: MainModel
        /// The layout before the first measurement.
        let startsWide: Bool
        let store: ArchiveStore
        let mainStore: MainStore
        #if os(Android)
            let zoom = ZoomSpace()
        #else
            @Namespace var zoom
        #endif

        init(main: MainModel, isWide: Bool) {
            self.main = main
            startsWide = isWide
            store = Store.of(main.archive)
            mainStore = Store.of(main)
        }

        @State var shape: WindowShape?
        @State var places = ScrollPlaces()

        var isWide: Bool {
            shape?.isWide ?? startsWide
        }

        var state: ArchiveState {
            store.state
        }

        var body: some View {
            content
                .readsWindow { shape = $0 }
                .onChange(of: state.opened) { places.offsets["print"] = nil }
            #if os(iOS) || os(macOS)
                // A fold makes the page again and would close its dialogs.
                .background { Color.clear.modifier(PrintDialogs(store: store, project: Store.of(main.printProject))) }
            #endif
        }

        @ViewBuilder var content: some View {
            if mainStore.state.historyPage == .statistics {
                NavigationStack(path: .constant([Int]())) {
                    VStack(spacing: 0) {
                        pages
                        StatisticsView(main: main)
                    }
                    .section(.history, mainStore)
                }
            } else {
                prints
            }
        }

        var pages: some View {
            Picker(L("History"), selection: Binding(
                get: { mainStore.state.historyPage }, set: { mainStore.send(.selectHistoryPage($0)) },
            )) {
                ForEach(HistoryPage.allCases) { page in
                    Text(page.word).tag(page)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, Space.regular)
            .padding(.vertical, Space.small)
            .readable(480)
        }

        /// One stack for each width, so a fold does not make the navigation again.
        var prints: some View {
            NavigationStack(path: Binding(
                get: { isWide ? [] : state.chosen.map { [$0] } ?? [] },
                set: { if $0.isEmpty, !isWide, !state.isPreselected { store.send(.closePrint) } },
            )) {
                VStack(spacing: 0) {
                    pages
                    if isWide {
                        ListAndDetail(width: 380) { list } second: { detail }
                    } else {
                        list
                    }
                }
                .section(.history, mainStore)
                .navigationDestination(for: Int.self) { id in detail.zoomTarget(id, in: zoom) }
            }
            .task(id: isWide && state.hasLoaded) {
                if isWide, state.opened == nil, let first = state.prints.first {
                    store.send(.showPrint(first.id))
                }
            }
        }

        @ViewBuilder var detail: some View {
            if let print = state.openedPrint {
                PrintDetailView(
                    print: print, store: store, images: main.images, project: Store.of(main.printProject),
                    places: places,
                )
                .id(print.id)
            } else {
                Color.app(.base)
            }
        }

        var list: some View {
            ScrollView {
                LazyVStack(spacing: Space.medium) {
                    ConnectionNotes(store: mainStore)
                    if let error = state.error, state.printAgain == nil {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                    }
                    if let filter = state.filter {
                        SearchConditions(filter: filter, isPartial: state.isPartial) {
                            store.send(.removeCondition($0))
                        }
                    }
                    if state.hasLoaded, state.prints.isEmpty, !state.isLoading {
                        EmptyNote(
                            icon: .archive, title: L("No prints"),
                            text: state.activeQuery == nil
                                ? L("Your finished prints appear here.") : L("Nothing matches this search."),
                        )
                    }
                    ForEach(state.prints) { print in
                        row(print)
                    }
                    if state.isLoading {
                        ProgressView().padding(Space.regular)
                    } else if state.hasMore {
                        PillButton(title: L("Show more"), kind: .normal) { store.send(.loadMore) }
                    }
                }
                .column()
            }
            .keepsScroll("list", in: places)
            .refreshable { store.send(.refresh) }
            .searchable(
                text: Binding(get: { state.query }, set: { store.send(.search($0)) }),
                prompt: Text(L("Blue PETG under 2 hours")),
            )
        }

        func row(_ print: ArchivedPrint) -> some View {
            Button { store.send(.openPrint(print.id)) } label: {
                HStack(spacing: Space.medium) {
                    PrintPicture(.archive(print.id), images: main.images, size: 64)
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        Text(print.name).role(.label).lines(2).multilineTextAlignment(.leading)
                        Text(Words.list(
                            print.completedAt.map(Words.day),
                            print.seconds.map { Words.duration(seconds: $0) },
                        ))
                        .role(.detail, .muted)
                        if print.result != .completed {
                            StatusLabel(word: print.result.word, tone: print.result.tone)
                        }
                    }
                    Spacer(minLength: 0)
                    if print.isFavorite {
                        IconView(.heartFilled).role(.detail, .accent)
                    }
                    IconView(.chevron).role(.small, .muted)
                }
                .card(padding: Space.medium)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card)
                        .selectionStroke(isWide && state.opened == print.id)
                }
                .spokenAsOne()
            }
            .pressable()
            .zoomSource(print.id, in: zoom)
        }
    }

    struct PrintDetailView: View {
        let print: ArchivedPrint
        let store: ArchiveStore
        let images: ImageLibrary
        let project: PrintProjectStore
        var places: ScrollPlaces?

        var state: ArchiveState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    PrintPicture(.archive(print.id), images: images, size: 240)
                        .frame(maxWidth: .infinity)
                        .padding(Space.regular)
                        .background(Color.app(.group))
                        .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                    HStack(alignment: .top, spacing: Space.medium) {
                        VStack(alignment: .leading, spacing: Space.tiny) {
                            Text(print.name).role(.value).accessibilityAddTraits(.isHeader)
                            StatusLabel(word: print.result.word, tone: print.result.tone)
                        }
                        Spacer(minLength: 0)
                        Button { store.send(.setFavorite(id: print.id, !print.isFavorite)) } label: {
                            IconView(print.isFavorite ? .heartFilled : .heart).role(.heading, .accent)
                                .frame(width: Target.height, height: Target.height)
                        }
                        .pressable()
                        .accessibilityLabel(Text(print.isFavorite ? L("Remove from favorites") : L("Add to favorites")))
                    }
                    if let reason = print.failureReason {
                        Banner(text: reason, tone: .danger)
                    }
                    if let printer = state.sentTo {
                        Banner(text: L("The print is in the queue of %1.", printer), tone: .active)
                    }
                    PillButton(title: L("Print again"), icon: .repeatPrint) { store.send(.requestPrintAgain) }
                        .disabled(state.printers.isEmpty)
                    #if os(iOS) || os(macOS)
                        if print.hasTimelapse {
                            PillButton(
                                title: L("Watch the timelapse"), icon: .video, kind: .normal,
                                isBusy: state.isOpeningTimelapse,
                            ) { store.send(.openTimelapse) }
                        }
                    #endif
                    PillButton(
                        title: print.projectID == nil
                            ? L("Add to a project") : L("Project: %1", print.projectName ?? ""),
                        icon: .layers, kind: .normal,
                    ) { project.send(.choose(print)) }
                    facts
                }
                .column()
            }
            .keepsScroll("print", in: places)
            .background(Color.app(.base))
            .navigationTitle(print.name)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            #if os(Android)
            .modifier(PrintDialogs(store: store, project: project))
            #endif
        }

        var facts: some View {
            VStack(spacing: 0) {
                if let date = print.completedAt {
                    FactRow(name: L("Date"), value: Words.moment(date))
                }
                if let printer = state.printerName(print.printerID) {
                    FactRow(name: L("Printer"), value: printer)
                }
                if let seconds = print.seconds {
                    FactRow(name: L("Print time"), value: Words.duration(seconds: seconds))
                }
                if let grams = print.grams {
                    FactRow(name: L("Filament"), value: Words.list(print.material, Words.grams(grams)))
                }
                if let cost = print.cost, cost > 0 {
                    FactRow(name: L("Cost"), value: Words.money(cost, state.currency))
                }
                if let height = print.layerHeight {
                    FactRow(name: L("Layer height"), value: L("%1 mm", Words.number(height)))
                }
                if let layers = print.totalLayers {
                    FactRow(name: L("Layers"), value: String(layers))
                }
            }
        }
    }

    /// The dialogs of an old print.
    struct PrintDialogs: ViewModifier {
        let store: ArchiveStore
        let project: PrintProjectStore

        var state: ArchiveState {
            store.state
        }

        func body(content: Content) -> some View {
            content
                .sheet(isPresented: Binding(
                    get: { state.printAgain != nil }, set: { if !$0 { store.send(.cancelPrintAgain) } },
                )) {
                    PrintAgainSheet(name: state.openedPrint?.name ?? "", store: store)
                }
                .sheet(isPresented: Binding(
                    get: { project.state.print != nil }, set: { if !$0 { project.send(.close) } },
                )) {
                    PrintProjectSheet(store: project)
                }
            #if os(iOS) || os(macOS)
                .sheet(isPresented: Binding(
                    get: { state.timelapse != nil }, set: { if !$0 { store.send(.closeTimelapse) } },
                )) {
                    if let url = state.timelapse {
                        TimelapsePlayer(url: url) { store.send(.closeTimelapse) }
                    }
                }
            #endif
        }
    }

    struct PrintAgainSheet: View {
        let name: String
        let store: ArchiveStore

        var body: some View {
            PrinterChoice(
                title: L("Print “%1” again", name), printers: store.state.printers,
                selected: store.state.printAgain?.printerID, isSending: store.state.printAgain?.isSending ?? false,
                onSelect: { store.send(.selectPrinter($0)) }, onConfirm: { store.send(.confirmPrintAgain) },
                onCancel: { store.send(.cancelPrintAgain) },
            )
        }
    }

    /// The sheet that sends a print to the queue of one printer.
    struct PrinterChoice: View {
        let title: String
        let printers: [Printer]
        let selected: Int?
        let isSending: Bool
        /// A reason against a printer, for example a file for a different model.
        var note: (Printer) -> String? = { _ in nil }
        let onSelect: (Int) -> Void
        let onConfirm: () -> Void
        let onCancel: () -> Void

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.regular) {
                    Text(title).role(.heading).accessibilityAddTraits(.isHeader)
                    Text(L("The print goes to the end of the queue. Clear the plate before it starts."))
                        .role(.detail, .muted)
                    ForEach(printers) { printer in
                        ChoiceRow(
                            title: printer.name, detail: Words.list(printer.model, note(printer)),
                            isSelected: selected == printer.id,
                        ) { onSelect(printer.id) }
                    }
                    PillButton(title: L("Add to the queue"), isBusy: isSending, action: onConfirm)
                        .disabled(selected == nil)
                    PillButton(title: L("Cancel"), kind: .normal, action: onCancel)
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 420, height: 440)
            #endif
                .presentationDetents([.medium, .large])
        }
    }
#endif
