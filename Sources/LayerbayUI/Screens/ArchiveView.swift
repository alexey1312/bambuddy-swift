#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct ArchiveView: View {
        let main: MainModel
        let isWide: Bool
        let store: ArchiveStore
        let mainStore: MainStore
        #if os(Android)
            let zoom = ZoomSpace()
        #else
            @Namespace var zoom
        #endif

        init(main: MainModel, isWide: Bool) {
            self.main = main
            self.isWide = isWide
            store = Store.of(main.archive)
            mainStore = Store.of(main)
        }

        var state: ArchiveState {
            store.state
        }

        var body: some View {
            if isWide {
                NavigationStack(path: .constant([Int]())) {
                    HStack(spacing: 0) {
                        list.frame(width: 380)
                        Divider()
                        detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .section(.archive, mainStore)
                }
                .task(id: state.hasLoaded) {
                    if state.opened == nil, let first = state.prints.first {
                        store.send(.openPrint(first.id))
                    }
                }
            } else {
                NavigationStack(path: Binding(
                    get: { state.opened.map { [$0] } ?? [] },
                    set: { if $0.isEmpty { store.send(.closePrint) } },
                )) {
                    list
                        .section(.archive, mainStore)
                        .navigationDestination(for: Int.self) { id in detail.zoomTarget(id, in: zoom) }
                }
            }
        }

        @ViewBuilder var detail: some View {
            if let print = state.openedPrint {
                PrintDetailView(print: print, store: store, images: main.images).id(print.id)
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
            .refreshable { store.send(.refresh) }
            .searchable(
                text: Binding(get: { state.query }, set: { store.send(.search($0)) }), prompt: Text(L("Search prints")),
            )
        }

        func row(_ print: ArchivedPrint) -> some View {
            Button { store.send(.openPrint(print.id)) } label: {
                HStack(spacing: Space.medium) {
                    PrintPicture(.archive(print.id), images: main.images, size: 64)
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        Text(print.name).role(.label).lineLimit(2).multilineTextAlignment(.leading)
                        Text(Words.list(
                            print.completedAt?.formatted(date: .abbreviated, time: .omitted),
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
                        .stroke(Color.app(.accent), lineWidth: isWide && state.opened == print.id ? 2 : 0)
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
                    facts
                }
                .column()
            }
            .background(Color.app(.base))
            .navigationTitle(print.name)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .sheet(isPresented: Binding(
                    get: { state.printAgain != nil }, set: { if !$0 { store.send(.cancelPrintAgain) } },
                )) {
                    PrintAgainSheet(name: print.name, store: store)
                }
        }

        var facts: some View {
            VStack(spacing: 0) {
                if let date = print.completedAt {
                    FactRow(name: L("Date"), value: date.formatted(date: .abbreviated, time: .shortened))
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
                if let height = print.layerHeight {
                    FactRow(name: L("Layer height"), value: L("%1 mm", height.formatted()))
                }
                if let layers = print.totalLayers {
                    FactRow(name: L("Layers"), value: String(layers))
                }
            }
        }
    }

    struct PrintAgainSheet: View {
        let name: String
        let store: ArchiveStore

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.regular) {
                    Text(L("Print “%1” again", name)).role(.heading).accessibilityAddTraits(.isHeader)
                    Text(L("The print goes to the end of the queue. Clear the plate before it starts."))
                        .role(.detail, .muted)
                    ForEach(store.state.printers) { printer in
                        let isSelected = store.state.printAgain?.printerID == printer.id
                        Button { store.send(.selectPrinter(printer.id)) } label: {
                            HStack(spacing: Space.medium) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(printer.name).role(.label)
                                    Text(printer.model ?? "").role(.small, .muted)
                                }
                                Spacer()
                                if isSelected {
                                    IconView(.check).role(.heading, .accent)
                                }
                            }
                            .padding(Space.medium)
                            .frame(minHeight: Target.height)
                            .background(Color.app(isSelected ? .tint : .group))
                            .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                        }
                        .pressable()
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                    PillButton(title: L("Add to the queue"), isBusy: store.state.printAgain?.isSending ?? false) {
                        store.send(.confirmPrintAgain)
                    }
                    .disabled(store.state.printAgain?.printerID == nil)
                    PillButton(title: L("Cancel"), kind: .normal) { store.send(.cancelPrintAgain) }
                }
                .padding(Space.huge)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 420, height: 440)
            #endif
                .presentationDetents([.medium, .large])
        }
    }
#endif
