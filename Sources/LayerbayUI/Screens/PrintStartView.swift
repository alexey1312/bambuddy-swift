#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension View {
        /// The screen before a print. Each section shows only the prints that it opened.
        func startsPrints(_ store: PrintStartStore, _ origin: PrintJob.Origin, images: ImageLibrary) -> some View {
            sheet(isPresented: Binding(
                get: { store.state.job?.origin == origin }, set: { if !$0 { store.send(.cancel) } },
            )) {
                PrintStartView(store: store, images: images)
            }
        }
    }

    /// Only the form scrolls. The result of the choices and the button stay visible.
    struct PrintStartView: View {
        /// Two columns need this width.
        static let wide = 760.0

        let store: PrintStartStore
        let images: ImageLibrary
        @State var width = 0.0

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            VStack(spacing: 0) {
                SheetBar(title: L("New print"), detail: state.job?.name, icon: .close, name: L("Cancel")) {
                    store.send(.cancel)
                }
                ScrollView {
                    form.padding(.horizontal, Space.regular).padding(.vertical, Space.small)
                }
                .disabled(state.isSending)
                PrintStartBar(store: store)
            }
            .background(Color.app(.base))
            .interactiveDismissDisabled(state.isSending)
            .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { width = $0 }
            #if os(macOS)
                .frame(minWidth: 480).frame(minHeight: 480, idealHeight: 720)
            #endif
        }

        @ViewBuilder var form: some View {
            if width >= Self.wide {
                HStack(alignment: .top, spacing: Space.regular) {
                    VStack(spacing: Space.medium) { what }
                    VStack(spacing: Space.medium) { how }
                }
            } else {
                VStack(spacing: Space.medium) {
                    what
                    how
                }
                .readable(520)
            }
        }

        /// The model and its printer.
        @ViewBuilder var what: some View {
            PlateStage(state: state, images: images)
            if let error = state.platesError {
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(L("The plates did not load")).role(.label)
                    Text(error.message).role(.small, .muted)
                    Text(L("You can print without them. The time, the weight and the colors are unknown."))
                        .role(.small, .muted)
                    QuietButton(L("Read the plates again")) { store.send(.reload) }
                }
                .slotBox()
            }
            if let plates = state.plates, plates.count > 1 {
                cellGrid(plates, minimum: 150, spacing: Space.small, androidColumns: 2) { plate in
                    PlateCard(
                        plate: plate, picture: state.job.map { .plate($0.source, plate.id) }, images: images,
                        isSelected: state.plate == plate.id,
                    ) { store.send(.selectPlate(plate.id)) }
                }
            }
            PrintPrinters(store: store)
        }

        @ViewBuilder var how: some View {
            if !state.colors.isEmpty {
                PrintSlots(store: store)
            }
            VStack(alignment: .leading, spacing: Space.medium) {
                PrintCopies(store: store)
                Divider()
                PrintTime(store: store)
            }
            .slotBox()
            PrintOptionList(store: store)
        }
    }

    /// The top of a sheet: the way out, the title and the name of the file.
    struct SheetBar: View {
        let title: String
        let detail: String?
        let icon: Icon
        let name: String
        let onLeave: () -> Void

        init(title: String, detail: String?, icon: Icon, name: String, onLeave: @escaping () -> Void) {
            self.title = title
            self.detail = detail
            self.icon = icon
            self.name = name
            self.onLeave = onLeave
        }

        var body: some View {
            HStack(spacing: Space.small) {
                RoundButton(icon, name, action: onLeave)
                VStack(spacing: 0) {
                    Text(title).role(.label).accessibilityAddTraits(.isHeader)
                    if let detail {
                        Text(detail).role(.small, .muted).lines(1)
                    }
                }
                .frame(maxWidth: .infinity)
                // The title is in the middle of the sheet.
                Color.clear.frame(width: Target.height, height: 1)
            }
            .padding(Space.small)
        }
    }

    /// The model on the plate of a printer. A new plate grows from its first layer.
    struct PlateStage: View {
        static let height = 184.0

        let state: PrintStartState
        let images: ImageLibrary

        var body: some View {
            ZStack(alignment: .bottom) {
                BedShape().fill(Color(filament: "CDB58A")).frame(height: 72).padding(Space.medium)
                if let job = state.job, let plate = state.selectedPlate, plate.hasImage {
                    PrintPicture(.plate(job.source, plate.id), images: images, part: 1, size: 144)
                        .padding(.bottom, Space.large)
                        .id(plate.id)
                }
            }
            .frame(maxWidth: .infinity).frame(height: Self.height)
            .background(Color(filament: "11161D"))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
            .overlay(alignment: .topLeading) {
                if state.isLoading {
                    CameraNote(icon: .layers, text: L("Reading the plates…")).padding(Space.small)
                } else if let plate = state.selectedPlate, state.plates?.count ?? 0 > 1 || !plate.hasImage {
                    CameraNote(icon: .plate, text: plate.title).padding(Space.small)
                }
            }
            .accessibilityHidden(true)
        }
    }

    /// The plate from the front: the far edge is shorter.
    struct BedShape: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.18, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }

    extension PrintPlate {
        var title: String {
            name ?? L("Plate %1", String(id))
        }
    }

    struct PlateCard: View {
        let plate: PrintPlate
        let picture: ImageLibrary.Picture?
        let images: ImageLibrary
        let isSelected: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: Space.small) {
                    PrintPicture(plate.hasImage ? picture : nil, images: images, size: 48)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(plate.title).role(.label).lines(1)
                        if let seconds = plate.seconds {
                            Text(Words.duration(seconds: seconds)).role(.small, .muted)
                        }
                        if let grams = plate.grams {
                            Text(Words.grams(grams)).role(.small, .muted)
                        }
                    }
                    Spacer(minLength: 0)
                    if isSelected {
                        IconView(.check).role(.detail, .accent)
                    }
                }
                .padding(Space.small)
                .frame(minHeight: 76)
                .choiceSurface(isSelected)
            }
            .pressable()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    extension View {
        /// The selected item has a tint and an outline.
        func choiceSurface(_ isSelected: Bool, _ surface: ColorToken = .group) -> some View {
            background(Color.app(isSelected ? .tint : surface))
                .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                .overlay { RoundedRectangle(cornerRadius: Radius.large).selectionStroke(isSelected) }
                .spokenAsOne()
        }
    }

    /// The selected printer in one row. A tap shows all printers in the same place.
    struct PrintPrinters: View {
        let store: PrintStartStore
        @State var isOpen = false

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Button { isOpen.toggle() } label: {
                    HStack(spacing: Space.medium) {
                        IconView(.printers).role(.heading, .muted)
                        if let selected = state.selectedPrinter {
                            PrinterLine(snapshot: selected, fits: state.fits(selected.printer))
                        } else {
                            Text(L("Select a printer")).role(.label, .warning)
                        }
                        Spacer(minLength: 0)
                        IconView(isOpen ? .up : .down).role(.small, .muted)
                    }
                    .frame(minHeight: Target.height)
                    .wholeArea()
                }
                .pressable()
                .spokenHint(L("Shows all printers"))
                if isOpen || state.selectedPrinter == nil {
                    ForEach(state.printers) { snapshot in
                        let isSelected = snapshot.id == state.printer
                        Button {
                            store.send(.selectPrinter(snapshot.id))
                            isOpen = false
                        } label: {
                            HStack(spacing: Space.small) {
                                PrinterLine(snapshot: snapshot, fits: state.fits(snapshot.printer))
                                Spacer(minLength: 0)
                                if isSelected {
                                    IconView(.check).role(.heading, .accent)
                                }
                            }
                            .padding(Space.medium)
                            .choiceSurface(isSelected, .base)
                        }
                        .pressable()
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .slotBox()
        }
    }

    struct PrinterLine: View {
        let snapshot: PrinterSnapshot
        let fits: Bool?

        var body: some View {
            VStack(alignment: .leading, spacing: Space.hair) {
                Text(snapshot.printer.name).role(.label).lines(1)
                HStack(spacing: Space.small) {
                    if let model = snapshot.printer.model {
                        Text(model).role(.small, .muted)
                    }
                    StatusLabel(
                        word: snapshot.status.endText() ?? snapshot.status.word, tone: snapshot.status.tone,
                        role: .small,
                    )
                }
                if fits == false {
                    StatusLabel(word: L("The file is for a different model"), tone: .warning, role: .small)
                }
            }
            .multilineTextAlignment(.leading)
        }
    }

    /// The result of all choices, the reason why it cannot start, and the button.
    struct PrintStartBar: View {
        let store: PrintStartStore

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            VStack(spacing: 0) {
                Divider()
                VStack(alignment: .leading, spacing: Space.small) {
                    if let error = state.error {
                        Banner(text: message(error), tone: .danger) { store.send(.dismissError) }
                    }
                    if let color = state.colorWithoutSlot {
                        Button {
                            if state.openColor != color.id {
                                store.send(.openColor(color.id))
                            }
                        } label: {
                            Banner(text: L("Color %1 has no slot. Select one.", String(color.id)))
                        }
                        .pressable()
                    }
                    VStack(alignment: .leading, spacing: Space.hair) {
                        AdaptiveRow(alignment: .firstTextBaseline, spacing: Space.small) {
                            Text(what).role(.label).lines(1)
                            Spacer(minLength: 0)
                            Text(amount).role(.detail).steadyDigits()
                        }
                        if state.isDateOver {
                            StatusLabel(word: L("The start time is over"), tone: .danger, role: .small)
                        } else {
                            HStack(spacing: Space.tiny) {
                                IconView(.clock)
                                Text(state.startText)
                            }
                            .role(.small, .muted)
                        }
                    }
                    .spokenAsOne()
                    HStack(spacing: Space.small) {
                        #if os(macOS)
                            PillButton(title: L("Cancel"), kind: .normal) { store.send(.cancel) }.frame(width: 120)
                        #endif
                        PillButton(
                            title: state.copies > 1 ? L("Add copies: %1", String(state.copies)) : L("Add to the queue"),
                            icon: .queue, isBusy: state.isSending,
                        ) { store.send(.confirm) }
                            .disabled(!state.canConfirm)
                    }
                }
                .padding(.horizontal, Space.regular)
                .padding(.vertical, Space.medium)
                .readable(520)
            }
            .background(Color.app(.base))
        }

        var what: String {
            let plate = state.selectedPlate.map(\.title) ?? state.job?.name
            return Words.list(plate, state.selectedPrinter?.printer.name)
        }

        var amount: String {
            guard !state.isLoading else { return "" }
            let text = Words.list(
                state.totalSeconds.map { Words.duration(seconds: $0) }, state.totalGrams.map(Words.grams),
            )
            return text.isEmpty ? L("Time and weight unknown") : text
        }

        func message(_ error: UserError) -> String {
            state.canBeInQueue
                ? L("The server did not answer. Look at the queue before you try again: the print can be there.")
                : error.message
        }
    }

    extension PrintStartState {
        /// When the print starts, as far as the app knows. The queue can have other prints.
        var startText: String {
            switch start {
            case .byHand: return L("Waits in the queue until you tap “Start”")
            case .atTime: return date.map { L("Starts %1", Words.moment($0)) } ?? ""
            case .whenFree:
                guard let status = selectedPrinter?.status else { return L("Select a printer") }
                if status.needsClearPlate {
                    return L("Starts after you clear the plate")
                }
                if status.phase.hasPrint {
                    guard status.phase == .printing, let minutes = status.remainingMinutes else {
                        return L("Starts after the current print")
                    }
                    let end = Date().addingTimeInterval(Double(minutes) * 60)
                    return L("Starts after the current print, not before %1", Words.time(end))
                }
                return status.phase == .offline
                    ? L("Starts when the printer is online") : L("Starts when it is first in the queue")
            }
        }
    }
#endif
