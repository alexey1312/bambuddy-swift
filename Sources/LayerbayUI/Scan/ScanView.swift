#if os(iOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension ScanProblem {
        var message: String {
            switch self {
            case .noCamera: L("This device has no camera for the code.")
            case .noPermission: L("Layerbay cannot use the camera.")
            case .noReader: L("This device cannot read NFC tags.")
            case .readerIsOff: L("NFC is off in the settings of the phone.")
            case .otherCode: L("This is not the code of a spool. Find the label that Bambuddy printed.")
            }
        }
    }

    extension View {
        /// The camera, and then what it found.
        func scanner(_ store: ScanStore, _ slots: SlotStore) -> some View {
            #if os(Android)
                // The camera is a screen of its own. This cover has only the answer.
                fullScreenCover(isPresented: Binding(
                    get: { store.state.isOpen && !store.state.isScanning }, set: { _ in },
                )) {
                    ScanView(store: store, slots: slots)
                }
                .onChange(of: store.state.isScanning) { _, isScanning in
                    if isScanning {
                        AndroidScan.start()
                    }
                }
            #else
                fullScreenCover(isPresented: Binding(
                    get: { store.state.isOpen }, set: { if !$0 { store.send(.close) } },
                )) {
                    ScanView(store: store, slots: slots)
                }
            #endif
        }
    }

    struct ScanView: View {
        let store: ScanStore
        let slots: SlotStore

        var state: ScanState {
            store.state
        }

        var body: some View {
            VStack(spacing: 0) {
                if let spool = state.spool {
                    if slots.state.choice == .slot(for: spool.id) {
                        ScanSlots(spool: spool, store: slots)
                    } else {
                        ScannedSpool(spool: spool, store: store, slots: slots)
                    }
                } else if case .newTag = state.result {
                    NewTag(store: store, slots: slots)
                } else if case let .noSpool(number) = state.result {
                    ScanNote(
                        store: store, title: L("No spool with the number %1", String(number)),
                        text: L("The server does not have this spool. It can be in the archive, or the label is old."),
                    )
                } else if let error = state.error {
                    ScanNote(store: store, title: error.message, text: nil)
                } else {
                    camera
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.app(.base))
        }

        var camera: some View {
            #if os(iOS)
                ScanCamera(store: store)
            #else
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            #endif
        }
    }

    /// The bar, the content and the buttons at the bottom, near the thumb.
    struct ScanPage<Content: View, Buttons: View>: View {
        let title: String
        var detail: String?
        var icon = Icon.close
        var name = L("Close")
        @ViewBuilder let content: Content
        @ViewBuilder let buttons: Buttons
        let onLeave: () -> Void

        var body: some View {
            VStack(spacing: 0) {
                SheetBar(title: title, detail: detail, icon: icon, name: name, onLeave: onLeave)
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.regular) { content }
                        .padding(Space.regular)
                        .readable(560)
                }
                VStack(spacing: Space.small) { buttons }
                    .padding(Space.regular)
                    .readable(560)
            }
        }
    }

    /// What is left, large enough for a look from the shelf.
    struct SpoolGauge: View {
        static let size = 208.0
        static let line = 26.0

        let spool: Spool
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @State var shown = 0.0

        var body: some View {
            ZStack {
                Circle().stroke(Color.app(.well), lineWidth: Self.line).padding(Self.line / 2)
                Circle().trim(from: 0, to: shown)
                    .stroke(Color(filament: spool.color), style: StrokeStyle(lineWidth: Self.line))
                    .rotationEffect(.degrees(-90))
                    .padding(Self.line / 2)
                // A white filament needs an edge on a white page.
                Circle().stroke(Color.app(.muted), lineWidth: 1)
                Circle().stroke(Color.app(.muted), lineWidth: 1).padding(Self.line)
                VStack(spacing: 0) {
                    Text(Words.grams(spool.remainingGrams)).role(.value).steadyDigits()
                    Text(L("%1 left", "\(Int((spool.remainingPart * 100).rounded()))%")).role(.small, .muted)
                }
                .padding(Self.line * 1.5)
            }
            .frame(width: Self.size, height: Self.size)
            .onAppear {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) { shown = spool.remainingPart }
            }
            .spokenAsOne()
        }
    }

    struct ScannedSpool: View {
        let spool: Spool
        let store: ScanStore
        let slots: SlotStore

        var place: SlotPlace? {
            slots.state.place(of: spool.id)
        }

        var body: some View {
            ScanPage(title: L("Spool")) {
                SlotNote(store: slots)
                VStack(spacing: Space.small) {
                    SpoolGauge(spool: spool)
                    Text(Words.list(
                        [spool.material, spool.subtype].compactMap(\.self).joined(separator: " "), spool.colorName,
                    )).role(.heading).multilineTextAlignment(.center)
                    if let brand = spool.brand {
                        Text(brand).role(.detail, .muted)
                    }
                }
                .frame(maxWidth: .infinity)
                if let host = store.state.otherHost {
                    Banner(text: L("The label has a different address: %1. Compare the spool with this page.", host))
                }
                if let place {
                    inSlot(place)
                }
                if let shelf = spool.place {
                    HStack {
                        Text(L("Place")).role(.body, .muted)
                        Spacer(minLength: Space.small)
                        Text(shelf).role(.label)
                    }
                    .slotBox()
                    .spokenAsOne()
                }
            } buttons: {
                if place == nil, slots.state.assignments != nil, slots.state.obstacle == nil {
                    PillButton(title: L("Put into a slot"), icon: .printers, isBusy: slots.state.isSaving) {
                        slots.send(.choose(.slot(for: spool.id)))
                    }
                    .disabled(!slots.state.canChange)
                    PillButton(title: L("Open the spool"), kind: .normal) { store.send(.openSpool) }
                    QuietButton(L("Scan the next one")) { store.send(.again) }
                } else {
                    PillButton(title: L("Scan the next one"), icon: .scan) { store.send(.again) }
                    PillButton(title: L("Open the spool"), kind: .normal) { store.send(.openSpool) }
                }
            } onLeave: {
                store.send(.close)
            }
            .slotQuestion(slots)
            .onDisappear {
                // The list of slots takes this place.
                if slots.state.choice == nil {
                    slots.send(.close)
                }
            }
        }

        func inSlot(_ place: SlotPlace) -> some View {
            VStack(alignment: .leading, spacing: Space.small) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("In the slot now")).role(.small, .muted)
                    Text(slots.state.name(place)).role(.label)
                }
                .spokenAsOne()
                if slots.state.obstacle == nil {
                    HStack(spacing: Space.small) {
                        QuietButton(L("Change")) { slots.send(.choose(.slot(for: spool.id))) }
                        QuietButton(L("Remove")) { slots.send(.remove(place)) }
                    }
                    .disabled(!slots.state.canChange)
                }
            }
            .slotBox()
        }
    }

    /// The slots of all printers. A tap puts the spool there.
    struct ScanSlots: View {
        let spool: Spool
        let store: SlotStore
        #if !os(Android)
            @Environment(\.dynamicTypeSize) var textSize
        #endif

        /// Large text needs wide cells.
        var isLargeText: Bool {
            #if os(Android)
                AndroidText.isLarge
            #else
                textSize.isAccessibilitySize
            #endif
        }

        var state: SlotState {
            store.state
        }

        var body: some View {
            ScanPage(
                title: L("Select a slot"),
                detail: Words.list(spool.material, spool.colorName, Words.grams(spool.remainingGrams)),
                icon: .back, name: L("Back"),
            ) {
                SlotNote(store: store)
                ForEach(state.printers) { snapshot in
                    if !snapshot.status.slots.isEmpty {
                        VStack(alignment: .leading, spacing: Space.small) {
                            Text(snapshot.printer.name).role(.label).accessibilityAddTraits(.isHeader)
                            cellGrid(
                                snapshot.status.slots, minimum: isLargeText ? 140 : 76, spacing: Space.small,
                                androidColumns: isLargeText ? 2 : 4,
                            ) { cell(snapshot, $0) }
                        }
                        .slotBox()
                    }
                }
            } buttons: {
                if state.isSaving || state.spools == nil {
                    ProgressView().frame(maxWidth: .infinity, minHeight: Target.height)
                }
            } onLeave: {
                store.send(.close)
            }
            .slotQuestion(store)
        }

        @ViewBuilder func cell(_ snapshot: PrinterSnapshot, _ slot: FilamentSlot) -> some View {
            if let place = snapshot.status.place(of: slot.id, printer: snapshot.id) {
                let isHere = state.spool(at: place)?.id == spool.id
                Button { store.send(.selectSlot(place)) } label: {
                    VStack(spacing: Space.tiny) {
                        SpoolRing(color: slot.isEmpty ? nil : slot.color, part: slot.isEmpty ? 0 : nil, size: 36)
                        Text(snapshot.status.name(of: slot.id)).role(.label)
                        Text(slot.isEmpty ? L("Empty") : slot.material ?? slot.name ?? "").role(.small, .muted).lines(1)
                        if let color = state.spool(at: place)?.colorName {
                            Text(color).role(.small, .muted).lines(1)
                        }
                    }
                    .padding(Space.small)
                    .frame(maxWidth: .infinity, minHeight: 104, alignment: .top)
                    .choiceSurface(isHere, .base)
                }
                .pressable()
                .disabled(state.isSaving || state.spools == nil || isHere)
            }
        }
    }

    /// A tag that no spool has. The person selects the spool in the hand.
    struct NewTag: View {
        let store: ScanStore
        let slots: SlotStore

        var state: ScanState {
            store.state
        }

        var body: some View {
            ScanPage(title: L("New tag")) {
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(L("No spool has this tag")).role(.label)
                    Text(L("Select the spool in your hand. The next scan of the tag opens it.")).role(.detail, .muted)
                }
                .slotBox()
                .spokenAsOne()
                if let error = state.error {
                    Banner(text: error.message, tone: .danger)
                }
                InputField(L("Material, color or brand"), text: state.text, kind: .text) { store.send(.search($0)) }
                if state.visible.isEmpty {
                    Text(L("Nothing matches this filter.")).role(.body, .muted)
                }
                ForEach(state.visible) { spool in
                    Button { store.send(.select(spool.id)) } label: {
                        SpoolRow(
                            spool: spool, detail: slots.state.place(of: spool.id).map(slots.state.name) ?? spool.place,
                        )
                        .padding(Space.medium)
                        .choiceSurface(state.selected == spool.id)
                    }
                    .pressable()
                    .accessibilityAddTraits(state.selected == spool.id ? .isSelected : [])
                }
            } buttons: {
                PillButton(title: L("Link the tag"), icon: .tag, isBusy: state.isBusy) { store.send(.link) }
                    .disabled(state.selected == nil || state.isBusy)
                QuietButton(L("Scan a different one")) { store.send(.again) }
            } onLeave: {
                store.send(.close)
            }
            .alert(
                L("The tag has a spool"),
                isPresented: question(state.question != nil) { store.send(.cancelMove) },
            ) {
                Button(L("Move")) { store.send(.confirmMove) }
                Button(L("Cancel"), role: .cancel) { store.send(.cancelMove) }
            } message: {
                Text(moveQuestion)
            }
        }

        var moveQuestion: String {
            let owner = state.question.flatMap { question in state.spools.first { $0.id == question.owner } }
            guard let owner else { return L("The tag belongs to a different spool. Move it to the selected spool?") }
            return L(
                "The tag belongs to “%1”. Move it to the selected spool?",
                Words.list(owner.material, owner.colorName),
            )
        }
    }

    /// The scan has no spool: the server has no answer, or it does not know the number.
    struct ScanNote: View {
        let store: ScanStore
        let title: String
        let text: String?

        var body: some View {
            ScanPage(title: L("Spool")) {
                Banner(text: title, tone: store.state.error == nil ? .warning : .danger)
                if let text {
                    Text(text).role(.body, .muted)
                }
            } buttons: {
                if store.state.error != nil {
                    PillButton(title: L("Try again"), icon: .repeatPrint) { store.send(.retry) }
                    QuietButton(L("Scan a different one")) { store.send(.again) }
                } else {
                    PillButton(title: L("Scan a different one"), icon: .scan) { store.send(.again) }
                }
            } onLeave: {
                store.send(.close)
            }
        }
    }
#endif
