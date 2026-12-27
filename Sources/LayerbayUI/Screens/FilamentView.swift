#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct FilamentView: View {
        let store: FilamentStore
        let stock: StockStore
        let mainStore: MainStore
        let slots: SlotStore
        #if os(iOS) || os(Android)
            let scan: ScanStore
        #endif

        init(main: MainModel) {
            store = Store.of(main.filament)
            stock = Store.of(main.stock)
            mainStore = Store.of(main)
            slots = Store.of(main.slots)
            #if os(iOS) || os(Android)
                scan = Store.of(main.scan)
            #endif
        }

        var state: FilamentState {
            store.state
        }

        /// "Back" on Android hides a sheet before the app can refuse. The page then asks, and the form opens again with
        /// the changes.
        var isFormOpen: Bool {
            #if os(Android)
                state.draft != nil && !state.asksDiscard
            #else
                state.draft != nil
            #endif
        }

        var body: some View {
            NavigationStack(path: .constant([Int]())) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Space.regular) {
                        ConnectionNotes(store: mainStore)
                        if let error = state.error, state.hasLoaded, state.draft == nil, !isKnown(error, mainStore) {
                            Banner(text: error.message, tone: .danger)
                        }
                        if state.hasLoaded, !state.spools.isEmpty {
                            Picker(L("Filter"), selection: Binding(
                                get: { state.isLowOnly }, set: { store.send(.showLowOnly($0)) },
                            )) {
                                Text(L("All")).tag(false)
                                Text(L("Ends soon: %1", String(state.lowCount))).tag(true)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(maxWidth: 360)
                        }
                        if state.hasLoaded, state.query.isEmpty {
                            StockSection(store: stock)
                        }
                        if state.hasLoaded, state.visible.isEmpty {
                            EmptyNote(
                                icon: .filament, title: L("No spools"),
                                text: state.spools.isEmpty
                                    ? L("Add your first spool with the plus button.")
                                    : L("Nothing matches this filter."),
                            )
                        } else if !state.hasLoaded {
                            LoadNote(error: state.error) { store.send(.refresh) }
                        }
                        cellGrid(state.visible, minimum: 300, spacing: Space.medium) { spool in
                            Button { store.send(.openSpool(spool.id)) } label: {
                                SpoolCard(
                                    spool: spool, warning: state.warning(spool),
                                    slot: slots.state.place(of: spool.id).map(slots.state.name),
                                )
                            }
                            .pressable()
                        }
                    }
                    .padding(Space.regular)
                    .readable(1000)
                }
                .refreshable { mainStore.send(.refresh) }
                .searchable(
                    text: Binding(get: { state.query }, set: { store.send(.search($0)) }),
                    prompt: Text(L("Search spools")),
                )
                .section(.filament, mainStore)
                .toolbar {
                    #if os(iOS) || os(Android)
                        ToolbarItem(placement: .primaryAction) {
                            Button { scan.send(.open) } label: { Icon.scan.bar }
                                .accessibilityLabel(Text(L("Scan a spool")))
                        }
                    #endif
                    ToolbarItem(placement: .primaryAction) {
                        Button { store.send(.addSpool) } label: { Icon.plus.bar }
                            .accessibilityLabel(Text(L("New spool")))
                    }
                }
                .sheet(isPresented: Binding(
                    get: { isFormOpen }, set: { if !$0 { store.send(.closeSpool) } },
                )) {
                    SpoolForm(store: store, slots: slots)
                }
                #if os(iOS) || os(Android)
                .scanner(scan, slots)
                #endif
                #if os(Android)
                .discardQuestion(store)
                #endif
            }
        }
    }

    struct SpoolCard: View {
        let spool: Spool
        let warning: FilamentState.Warning?
        /// The printer and the slot of this spool.
        var slot: String?

        var body: some View {
            AdaptiveRow(spacing: Space.regular) {
                SpoolRing(color: spool.color, part: spool.remainingPart, size: 64)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(spool.colorName ?? spool.material).role(.label).lines(1)
                    Text(Words.list(
                        spool.brand,
                        [spool.material, spool.subtype].compactMap(\.self).joined(separator: " "),
                    ))
                    .role(.detail, .muted).lines(1)
                    if slot != nil || spool.place != nil {
                        Text(slot ?? spool.place ?? "").role(.small, .muted).lines(1)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: Space.tiny) {
                    Text(Words.grams(spool.remainingGrams)).role(.heading).steadyDigits()
                    switch warning {
                    case .low: StatusLabel(word: L("Low"), tone: .warning)
                    case let .days(days) where days < Shortage.urgentDays:
                        StatusLabel(word: Words.enough(days), tone: .warning)
                    case let .days(days): Text(Words.enough(days)).role(.detail, .muted).steadyDigits()
                    case nil: Text("\(Int(spool.remainingPart * 100))%").role(.detail, .muted).steadyDigits()
                    }
                }
            }
            .card(padding: Space.medium)
            .spokenAsOne()
        }
    }
#endif
