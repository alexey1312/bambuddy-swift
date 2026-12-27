#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct QueueView: View {
        let main: MainModel
        let store: QueueStore
        let mainStore: MainStore
        let project: PrintProjectStore

        init(main: MainModel) {
            self.main = main
            store = Store.of(main.queue)
            mainStore = Store.of(main)
            project = Store.of(main.printProject)
        }

        var state: QueueState {
            store.state
        }

        var body: some View {
            NavigationStack(path: .constant([Int]())) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Space.regular) {
                        ConnectionNotes(store: mainStore)
                        if let error = state.error, state.hasLoaded, !isKnown(error, mainStore) {
                            Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                        }
                        if !state.hasLoaded {
                            LoadNote(error: state.error) { store.send(.refresh) }
                        } else if state.items.isEmpty {
                            EmptyNote(
                                icon: .queue, title: L("The queue is empty"),
                                text: L("Open a model or an old print and add it to the queue."),
                            )
                        }
                        if state.hasLoaded, !state.todo.isEmpty {
                            TodoList(main: main)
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
                    .animation(.easeOut(duration: Motion.change), value: state.todo)
                }
                .refreshable { store.send(.refresh) }
                .section(.queue, mainStore)
                .confirmationDialog(
                    L("Remove “%1” from the queue?", state.removalItem?.name ?? ""),
                    isPresented: question(state.removal != nil) { store.send(.cancelRemoval) },
                    titleVisibility: .visible,
                ) {
                    Button(L("Remove"), role: .destructive) { store.send(.confirmRemoval) }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelRemoval) }
                }
            }
            .confirmationDialog(
                startQuestion, isPresented: question(state.start != nil) { store.send(.cancelStart) },
                titleVisibility: .visible,
            ) {
                Button(state.startItem?.lacksFilament == true ? L("Check and start") : L("Start the print")) {
                    store.send(.confirmStart)
                }
                Button(L("Cancel"), role: .cancel) { store.send(.cancelStart) }
            } message: {
                Text(startAdvice)
            }
            .sheet(isPresented: Binding(
                get: { project.state.item != nil }, set: { if !$0 { project.send(.close) } },
            )) {
                PrintProjectSheet(store: project)
            }
        }

        var startQuestion: String {
            state.startItem?.printerName.map { L("Is the plate of %1 clear?", $0) } ?? L("Is the plate clear?")
        }

        var startAdvice: String {
            state.startItem?.lacksFilament == true
                ? L("The spool does not have enough filament. Change it first: the server checks it again.")
                : L("The print starts immediately. An old print on the plate can damage the printer.")
        }

        /// The place of the button after the start: the server gives the print to the printer.
        func isStarting(_ item: QueueItem) -> Bool {
            state.started.contains(item.id)
        }

        func row(_ item: QueueItem, place: Int?) -> some View {
            HStack(alignment: .center, spacing: Space.medium) {
                PrintPicture(picture(of: item), images: main.images, size: 56)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(item.name).role(.label).lines(2)
                    Text(Words.list(
                        item.printerName, item.seconds.map { Words.duration(seconds: $0) }, item.grams.map(Words.grams),
                    ))
                    .role(.detail, .muted)
                    if isStarting(item) {
                        StatusLabel(word: L("The print starts"), tone: .active)
                    } else if item.lacksFilament {
                        StatusLabel(word: L("Not enough filament"), tone: .warning)
                    } else if let reason = item.waitingReason {
                        Text(reason).role(.detail, .muted)
                    }
                    if place != nil, let date = item.scheduledAt, date > .now {
                        Text(L("Not before %1", Words.moment(date))).role(.detail, .muted)
                    }
                    if place != nil, item.needsManualStart {
                        Button { store.send(.requestStart(item.id)) } label: {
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
            if let source = item.source {
                return source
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
                Button(L("Add to a project")) { project.send(.chooseQueued(item)) }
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
