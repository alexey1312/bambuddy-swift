#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension SlotState {
        /// The printer and the slot, for example "Workshop · A2".
        func name(_ place: SlotPlace) -> String {
            guard let snapshot = printers.first(where: { $0.id == place.printer }) else { return L("A slot") }
            let slot = snapshot.status.slot(at: place).map { snapshot.status.name(of: $0.id) }
            return Words.list(snapshot.printer.name, slot)
        }

        /// Why the person cannot change the slots.
        var obstacle: String? {
            if usesSpoolman {
                L("The server keeps its spools in Spoolman. Layerbay cannot assign them.")
            } else if lacksRight {
                L("This sign-in cannot change the inventory. An API key needs the permission “Manage Inventory”.")
            } else {
                nil
            }
        }
    }

    extension SlotDelivery {
        var word: String {
            switch self {
            case .sent: L("The server sent the material and the color to the printer.")
            case .waitsForSpool: L("The printer gets the values when you insert the spool.")
            case .waitsForPrinter: L("The printer gets the values when it is online again.")
            case .notSent: L("The spool is saved, but the printer did not get its values.")
            }
        }

        var tone: PrinterStatus.Tone {
            self == .notSent ? .warning : .active
        }
    }

    /// One spool in a row: the ring, the name and what is left.
    struct SpoolRow: View {
        let spool: Spool
        var detail: String?

        var body: some View {
            AdaptiveRow(spacing: Space.medium) {
                SpoolRing(color: spool.color, part: spool.remainingPart, size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(spool.colorName ?? spool.material).role(.label).lines(1)
                    Text(Words.list(
                        [spool.material, spool.subtype].compactMap(\.self).joined(separator: " "), spool.brand,
                    )).role(.small, .muted).lines(2)
                    if let detail {
                        Text(detail).role(.small, .muted).lines(1)
                    }
                }
                Spacer(minLength: 0)
                Text(Words.grams(spool.remainingGrams)).role(.label).steadyDigits()
            }
            .spokenAsOne()
        }
    }

    extension View {
        func slotBox() -> some View {
            padding(Space.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.app(.group))
                .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }

        /// Asks before a spool moves, and before the slot of a print changes.
        func slotQuestion(_ store: SlotStore) -> some View {
            let asked = store.state.question
            let button = asked?.spool == nil ? L("Remove the spool") : asked?.from == nil ? L("Assign") : L("Move")
            return confirmationDialog(
                asked?.title(store.state) ?? "",
                isPresented: question(asked != nil) { store.send(.cancel) },
                titleVisibility: .visible,
            ) {
                Button(button) { store.send(.confirm) }
                Button(L("Cancel"), role: .cancel) { store.send(.cancel) }
            } message: {
                if asked?.isPrinting == true {
                    if asked?.from == nil {
                        Text(L("A print uses this slot now. The change can disturb the print."))
                    } else {
                        Text(L("A print uses one of these slots now. The change can disturb the print."))
                    }
                }
            }
        }
    }

    extension SlotQuestion {
        func title(_ state: SlotState) -> String {
            guard spool != nil else { return L("Remove the spool from %1?", state.name(place)) }
            guard let from else { return L("Assign the spool to %1?", state.name(place)) }
            return L("Move the spool from %1 to %2?", state.name(from), state.name(place))
        }
    }

    /// The result, the error or the obstacle of the last change.
    struct SlotNote: View {
        let store: SlotStore

        var body: some View {
            if let error = store.state.error {
                Banner(text: error.message, tone: .danger)
            } else if let result = store.state.result {
                Banner(text: result.delivery.word, tone: result.delivery.tone)
            } else if let obstacle = store.state.obstacle {
                Text(obstacle).role(.small, .muted)
            }
        }
    }

    /// The spool of the inventory in a slot, on the panel of this slot.
    struct SlotSpool: View {
        let place: SlotPlace
        let store: SlotStore

        var state: SlotState {
            store.state
        }

        var body: some View {
            if state.assignments != nil {
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(L("Spool from the inventory")).role(.label)
                    if let spool = state.spool(at: place) {
                        VStack(spacing: Space.small) {
                            SpoolRow(spool: spool)
                            if state.obstacle == nil {
                                HStack(spacing: Space.small) {
                                    QuietButton(L("Change")) { store.send(.choose(.spool(for: place))) }
                                    QuietButton(L("Remove")) { store.send(.remove(place)) }
                                }
                                .disabled(!state.canChange)
                            }
                        }
                        .slotBox()
                    } else if state.obstacle == nil {
                        PillButton(title: L("Select a spool"), icon: .filament, kind: .normal, isBusy: state.isSaving) {
                            store.send(.choose(.spool(for: place)))
                        }
                        .disabled(!state.canChange)
                    }
                    SlotNote(store: store)
                }
                .slotQuestion(store)
                .onDisappear {
                    // The list of spools takes this place on the same panel.
                    if store.state.choice == nil {
                        store.send(.close)
                    }
                }
            }
        }
    }

    /// The list of spools for one slot.
    struct SpoolChoice: View {
        let place: SlotPlace
        let store: SlotStore

        var state: SlotState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                AdaptiveRow(spacing: Space.medium) {
                    Text(L("Select a spool")).role(.heading).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    // The list can be long, so the way back is above it.
                    Button { store.send(.close) } label: {
                        Text(L("Back to the slot")).role(.label, .accent).frame(minHeight: Target.height).wholeArea()
                    }
                    .pressable()
                }
                SlotNote(store: store)
                if state.spools == nil {
                    ProgressView().frame(maxWidth: .infinity, minHeight: Target.height)
                } else if state.candidates(for: place).isEmpty {
                    Text(L("The inventory has no other spool.")).role(.body, .muted)
                }
                ForEach(state.candidates(for: place)) { spool in
                    Button { store.send(.selectSpool(spool.id)) } label: {
                        SpoolRow(spool: spool, detail: state.place(of: spool.id).map(state.name) ?? spool.place)
                            .slotBox()
                    }
                    .pressable()
                    .disabled(state.isSaving)
                }
            }
            .slotQuestion(store)
            .onDisappear {
                // After an assignment, the panel of the slot shows the result.
                if store.state.choice != nil {
                    store.send(.close)
                }
            }
        }
    }

    /// The slot of a spool, on the form of this spool.
    struct SpoolPlace: View {
        let spool: Int
        let store: SlotStore

        var state: SlotState {
            store.state
        }

        var body: some View {
            if state.assignments != nil {
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(L("Slot of a printer")).role(.label)
                    if state.choice == .slot(for: spool) {
                        slots
                    } else if let place = state.place(of: spool) {
                        VStack(alignment: .leading, spacing: Space.small) {
                            Text(state.name(place)).role(.body)
                            if state.obstacle == nil {
                                HStack(spacing: Space.small) {
                                    QuietButton(L("Change")) { store.send(.choose(.slot(for: spool))) }
                                    QuietButton(L("Remove")) { store.send(.remove(place)) }
                                }
                                .disabled(!state.canChange)
                            }
                        }
                        .slotBox()
                    } else if state.obstacle == nil {
                        PillButton(title: L("Select a slot"), icon: .printers, kind: .normal, isBusy: state.isSaving) {
                            store.send(.choose(.slot(for: spool)))
                        }
                        .disabled(!state.canChange)
                    }
                    SlotNote(store: store)
                }
                .slotQuestion(store)
                .onDisappear { store.send(.close) }
            }
        }

        @ViewBuilder var slots: some View {
            ForEach(state.printers) { snapshot in
                if !snapshot.status.slots.isEmpty {
                    Text(snapshot.printer.name).role(.detail, .muted)
                    ForEach(snapshot.status.slots) { slot in
                        if let place = snapshot.status.place(of: slot.id, printer: snapshot.id) {
                            Button { store.send(.selectSlot(place)) } label: { row(snapshot.status, slot, place) }
                                .pressable()
                                .disabled(state.isSaving || state.spools == nil || state.spool(at: place)?.id == spool)
                        }
                    }
                }
            }
            QuietButton(L("Cancel")) { store.send(.close) }
        }

        func row(_ status: PrinterStatus, _ slot: FilamentSlot, _ place: SlotPlace) -> some View {
            HStack(spacing: Space.medium) {
                SpoolRing(color: slot.isEmpty ? nil : slot.color, part: slot.isEmpty ? 0 : nil, size: 36)
                Text(status.name(of: slot.id)).role(.label)
                Text(Words.list(
                    slot.isEmpty ? L("Empty") : slot.name ?? slot.material ?? "", state.spool(at: place)?.colorName,
                )).role(.small, .muted).lines(2)
                Spacer(minLength: 0)
            }
            .slotBox()
            .spokenAsOne()
        }
    }
#endif
