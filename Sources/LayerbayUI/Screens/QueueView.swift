#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct QueueView: View {
        let main: MainModel
        let store: QueueStore
        let mainStore: MainStore

        init(main: MainModel) {
            self.main = main
            store = Store.of(main.queue)
            mainStore = Store.of(main)
        }

        var state: QueueState {
            store.state
        }

        var body: some View {
            NavigationStack(path: .constant([Int]())) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Space.regular) {
                        ConnectionNotes(store: mainStore)
                        if let error = state.error {
                            Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                        }
                        if !state.hasLoaded {
                            if state.error == nil {
                                ProgressView().frame(maxWidth: .infinity).padding(Space.section)
                            }
                        } else if state.items.isEmpty {
                            EmptyNote(
                                icon: .queue, title: L("The queue is empty"),
                                text: L("Open a model or an old print and add it to the queue."),
                            )
                        }
                        if !state.printing.isEmpty {
                            Text(L("Now printing")).role(.label, .muted).accessibilityAddTraits(.isHeader)
                            ForEach(state.printing) { row($0, place: nil) }
                        }
                        if !state.waiting.isEmpty {
                            Text(L("Next")).role(.label, .muted).accessibilityAddTraits(.isHeader)
                            ForEach(state.waiting) { item in
                                row(item, place: state.waiting.firstIndex(of: item))
                            }
                        }
                    }
                    .column()
                    .animation(.easeOut(duration: Motion.change), value: state.items)
                }
                .refreshable { store.send(.refresh) }
                .section(.queue, mainStore)
                .confirmationDialog(
                    L("Remove “%1” from the queue?", state.removalItem?.name ?? ""), isPresented: Binding(
                        get: { state.removal != nil }, set: { if !$0 { store.send(.cancelRemoval) } },
                    ), titleVisibility: .visible,
                ) {
                    Button(L("Remove"), role: .destructive) { store.send(.confirmRemoval) }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelRemoval) }
                }
            }
        }

        func row(_ item: QueueItem, place: Int?) -> some View {
            HStack(alignment: .center, spacing: Space.medium) {
                PrintPicture(picture(of: item), images: main.images, size: 56)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(item.name).role(.label).lineLimit(2)
                    Text(Words.list(
                        item.printerName, item.seconds.map { Words.duration(seconds: $0) }, item.grams.map(Words.grams),
                    ))
                    .role(.detail, .muted)
                    if item.lacksFilament {
                        StatusLabel(word: L("Not enough filament"), tone: .warning)
                    } else if let reason = item.waitingReason {
                        Text(reason).role(.detail, .muted)
                    }
                    if place != nil, item.needsManualStart {
                        Button { store.send(.start(item.id)) } label: {
                            HStack(spacing: Space.tiny) {
                                if state.busyItem == item.id {
                                    ProgressView()
                                } else {
                                    IconView(.play)
                                }
                                Text(L("Start"))
                            }
                            .role(.label, .accent)
                            .frame(minHeight: 44)
                        }
                        .pressable()
                        .disabled(state.busyItem != nil)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let place {
                    menu(item, place: place)
                }
            }
            .card(padding: Space.medium)
        }

        /// A print that did not start from the history or the library has only the cover of its printer.
        func picture(of item: QueueItem) -> ImageLibrary.Picture? {
            if let id = item.archiveID {
                return .archive(id)
            }
            if let id = item.fileID {
                return .file(id)
            }
            return item.status == .printing ? item.printerID.map { .cover(printer: $0, job: item.name) } : nil
        }

        func menu(_ item: QueueItem, place: Int) -> some View {
            Menu {
                if place > 0 {
                    Button(L("Move to the start")) { store.send(.move(id: item.id, to: 0)) }
                    Button(L("Move up")) { store.send(.move(id: item.id, to: place - 1)) }
                }
                if place < state.waiting.count - 1 {
                    Button(L("Move down")) { store.send(.move(id: item.id, to: place + 1)) }
                }
                Button(L("Remove"), role: .destructive) { store.send(.requestRemoval(item.id)) }
            } label: {
                IconView(.more).role(.label, .muted).frame(width: Target.height, height: Target.height)
            }
            .disabled(state.busyItem != nil)
            .accessibilityLabel(Text(L("Actions for %1", item.name)))
            #if os(macOS)
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            #endif
        }
    }
#endif
