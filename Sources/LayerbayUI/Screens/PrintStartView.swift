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

    struct PrintStartView: View {
        let store: PrintStartStore
        let images: ImageLibrary
        @State var showsOptions = false

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    Text(L("Print “%1”", state.job?.name ?? "")).role(.heading).accessibilityAddTraits(.isHeader)
                    printers
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                    }
                    if state.isLoading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if state.plates == nil {
                        QuietButton(L("Read the plates again")) { store.send(.reload) }
                    }
                    if let plates = state.plates, plates.count > 1 {
                        self.plates(plates)
                    }
                    if !state.colors.isEmpty {
                        PrintSlots(store: store)
                    }
                    copies
                    PrintTime(store: store)
                    options
                    VStack(spacing: Space.small) {
                        PillButton(title: L("Add to the queue"), icon: .queue, isBusy: state.isSending) {
                            store.send(.confirm)
                        }
                        .disabled(!state.canConfirm)
                        PillButton(title: L("Cancel"), kind: .normal) { store.send(.cancel) }
                    }
                }
                .padding(Space.huge)
                .readable(520)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 480).frame(minHeight: 480, idealHeight: 720)
            #endif
        }

        var printers: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Printer")).role(.label).accessibilityAddTraits(.isHeader)
                ForEach(state.printers) { snapshot in
                    ChoiceRow(
                        title: snapshot.printer.name,
                        detail: Words.list(
                            snapshot.printer.model, snapshot.status.word,
                            state.fits(snapshot.printer) == false ? L("The file is for a different model") : nil,
                        ),
                        isSelected: state.printer == snapshot.id,
                    ) { store.send(.selectPrinter(snapshot.id)) }
                }
            }
        }

        func plates(_ plates: [PrintPlate]) -> some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Plate")).role(.label).accessibilityAddTraits(.isHeader)
                cellGrid(plates, minimum: 130, spacing: Space.medium, androidColumns: 2) { plate in
                    PlateCard(
                        plate: plate, picture: state.job.map { .plate($0.source, plate.id) }, images: images,
                        isSelected: state.plate == plate.id,
                    ) { store.send(.selectPlate(plate.id)) }
                }
            }
        }

        var copies: some View {
            HStack(spacing: Space.small) {
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(L("Copies")).role(.label)
                    if state.copies > 1 {
                        Text(L("Each copy is a separate print in the queue.")).role(.small, .muted)
                    }
                }
                Spacer(minLength: 0)
                step(.minus, L("One copy less"), to: state.copies - 1).disabled(state.copies <= 1)
                Text(String(state.copies)).role(.heading).steadyDigits().frame(minWidth: 36)
                step(.plus, L("One copy more"), to: state.copies + 1)
                    .disabled(state.copies >= PrintStartState.mostCopies)
            }
            .frame(minHeight: Target.height)
        }

        func step(_ icon: Icon, _ name: String, to count: Int) -> some View {
            Button { store.send(.setCopies(count)) } label: {
                IconView(icon).role(.label)
                    .frame(width: Target.height, height: Target.height)
                    .background(Color.app(.well))
                    .clipShape(Circle())
            }
            .pressable()
            .accessibilityLabel(Text(name))
        }

        @ViewBuilder var options: some View {
            Button { showsOptions.toggle() } label: {
                HStack {
                    Text(L("Print options")).role(.label)
                    Spacer(minLength: 0)
                    IconView(showsOptions ? .up : .down).role(.small, .muted)
                }
                .frame(minHeight: Target.height)
                .wholeArea()
            }
            .pressable()
            if showsOptions {
                PrintOptionList(store: store)
            }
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
                VStack(alignment: .leading, spacing: Space.small) {
                    PrintPicture(plate.hasImage ? picture : nil, images: images, size: 96).frame(maxWidth: .infinity)
                    Text(plate.name ?? L("Plate %1", String(plate.id))).role(.label).lines(1)
                    Text(Words.list(
                        plate.seconds.map { Words.duration(seconds: $0) }, plate.grams.map(Words.grams),
                    ))
                    .role(.small, .muted).lines(2)
                }
                .card(padding: Space.medium)
                .overlay { RoundedRectangle(cornerRadius: Radius.card).selectionStroke(isSelected) }
                .spokenAsOne()
            }
            .pressable()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    /// The colors of the plate, and the slot for each one.
    struct PrintSlots: View {
        let store: PrintStartStore

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                Text(L("Filament")).role(.label).accessibilityAddTraits(.isHeader)
                SwitchRow(
                    name: L("The server selects the slots"),
                    detail: L("It compares the material and the color when the print starts."),
                    isOn: !state.hasOwnSlots,
                ) { store.send(.setOwnSlots(!$0)) }
                    .disabled(state.printer == nil)
                ForEach(state.colors) { color in
                    VStack(alignment: .leading, spacing: Space.small) {
                        HStack(spacing: Space.medium) {
                            Swatch(color: color.color)
                            Text(Words.list(color.material ?? L("Filament"), color.grams.map(Words.grams)))
                                .role(.detail)
                            Spacer(minLength: 0)
                            if state.hasOwnSlots {
                                note(color)
                            }
                        }
                        .spokenAsOne()
                        if state.hasOwnSlots {
                            slots(for: color)
                        }
                    }
                }
            }
        }

        @ViewBuilder func note(_ color: PlateFilament) -> some View {
            if let slot = state.choices(for: color).first(where: { $0.id == state.slots[color.id] }) {
                if !PrintStartState.isSame(slot.material, color.material) {
                    StatusLabel(word: L("Different material"), tone: .warning, role: .small)
                }
            } else {
                StatusLabel(word: L("Select a slot"), tone: .warning, role: .small)
            }
        }

        @ViewBuilder func slots(for color: PlateFilament) -> some View {
            let choices = state.choices(for: color)
            if choices.isEmpty {
                Text(L("No loaded slot can print this color.")).role(.small, .muted)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.small) {
                        ForEach(choices) { slot in
                            SlotChip(
                                slot: slot, name: state.selectedPrinter?.status.name(of: slot.id) ?? "",
                                isSelected: state.slots[color.id] == slot.id,
                            ) { store.send(.selectSlot(filament: color.id, slot: slot.id)) }
                        }
                    }
                    .padding(Space.hair)
                }
            }
        }
    }

    /// The color of a filament with an outline, so white and black stay visible.
    struct Swatch: View {
        let color: String?

        var body: some View {
            Circle().fill(Color(filament: color))
                .frame(width: 24, height: 24)
                .overlay { Circle().stroke(Color.app(.muted), lineWidth: 1) }
                .accessibilityHidden(true)
        }
    }

    struct SlotChip: View {
        let slot: FilamentSlot
        let name: String
        let isSelected: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: Space.small) {
                    SpoolRing(color: slot.color, part: slot.remaining.map { Double($0) / 100 }, size: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).role(.label)
                        Text(slot.material ?? "").role(.small, .muted)
                    }
                }
                .padding(.horizontal, Space.medium)
                .frame(minHeight: Target.height)
                .background(Color.app(isSelected ? .tint : .group))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                .overlay { RoundedRectangle(cornerRadius: Radius.medium).selectionStroke(isSelected) }
                .spokenAsOne()
            }
            .pressable()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    struct PrintTime: View {
        let store: PrintStartStore

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("When to print")).role(.label).accessibilityAddTraits(.isHeader)
                Picker(L("When to print"), selection: Binding(
                    get: { state.start }, set: { store.send(.setStart($0)) },
                )) {
                    ForEach(PrintStart.allCases, id: \.self) { start in
                        Text(start.word).tag(start)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if state.start == .atTime, let date = state.date {
                    DatePicker(L("Time"), selection: Binding(
                        get: { date }, set: { store.send(.setDate($0)) },
                    ))
                    .frame(minHeight: Target.height)
                    if state.isDateOver {
                        Banner(text: L("This time is over. Select a later one."))
                    }
                }
                Text(state.start.advice).role(.small, .muted)
            }
        }
    }

    extension PrintStart {
        var word: String {
            switch self {
            case .whenFree: L("When free")
            case .atTime: L("At a time")
            case .byHand: L("By hand")
            }
        }

        var advice: String {
            switch self {
            case .whenFree: L("The print starts when the printer is free. Clear the plate first.")
            case .atTime: L("The printer must be free at this time, and its plate must be clear.")
            case .byHand: L("The print waits in the queue until you tap “Start”.")
            }
        }
    }

    struct PrintOptionList: View {
        let store: PrintStartStore

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            let options = state.shownOptions
            VStack(alignment: .leading, spacing: Space.regular) {
                SwitchRow(name: L("Record a timelapse"), isOn: options.hasTimelapse ?? false) { isOn in
                    change { $0.hasTimelapse = isOn }
                }
                StepRow(name: L("Bed levelling"), step: options.bedLevelling ?? .auto) { step in
                    change { $0.bedLevelling = step }
                }
                StepRow(name: L("Flow calibration"), step: options.flowCalibration ?? .auto) { step in
                    change { $0.flowCalibration = step }
                }
                if state.hasTwoNozzles {
                    StepRow(name: L("Calibration of the nozzle offset"), step: options.nozzleOffset ?? .auto) { step in
                        change { $0.nozzleOffset = step }
                    }
                }
                SwitchRow(name: L("Vibration calibration"), isOn: options.vibrationCalibration ?? true) { isOn in
                    change { $0.vibrationCalibration = isOn }
                }
                SwitchRow(name: L("Check of the first layer"), isOn: options.checksFirstLayer ?? false) { isOn in
                    change { $0.checksFirstLayer = isOn }
                }
                Text(L("An option that you do not change comes from the settings of Bambuddy.")).role(.small, .muted)
            }
        }

        func change(_ edit: (inout PrintOptions) -> Void) {
            var options = state.options
            edit(&options)
            store.send(.setOptions(options))
        }
    }

    /// A name with a switch at the end of the line.
    struct SwitchRow: View {
        let name: String
        var detail: String?
        let isOn: Bool
        let onChange: (Bool) -> Void

        var body: some View {
            HStack(spacing: Space.medium) {
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(name).role(.detail)
                    if let detail {
                        Text(detail).role(.small, .muted)
                    }
                }
                .accessibilityHidden(true)
                Spacer(minLength: 0)
                Toggle(name, isOn: Binding(get: { isOn }, set: { onChange($0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            .frame(minHeight: Target.height)
        }
    }

    struct StepRow: View {
        let name: String
        let step: PrintStep
        let onChange: (PrintStep) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: Space.tiny) {
                Text(name).role(.detail).accessibilityHidden(true)
                Picker(name, selection: Binding(get: { step }, set: { onChange($0) })) {
                    ForEach([PrintStep.auto, .on, .off], id: \.self) { step in
                        Text(step.word).tag(step)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }

    extension PrintStep {
        var word: String {
            switch self {
            case .auto: L("Automatic")
            case .on: L("On")
            case .off: L("Off")
            }
        }
    }
#endif
