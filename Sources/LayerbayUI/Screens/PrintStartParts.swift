#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The colors of the plate, and the slot for each one. Only one color shows its slots.
    struct PrintSlots: View {
        let store: PrintStartStore

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                SwitchRow(name: L("The server selects the slots"), detail: mode, isOn: !state.hasOwnSlots) {
                    store.send(.setOwnSlots(!$0))
                }
                .disabled(state.printer == nil)
                if state.hasOwnSlots {
                    ForEach(state.colors) { color in
                        Divider()
                        ColorRow(color: color, slot: slot(for: color), state: state) {
                            store.send(.openColor(color.id))
                        }
                        if state.openColor == color.id {
                            slots(for: color)
                        }
                    }
                } else {
                    cellGrid(state.colors, minimum: 130, spacing: Space.small, androidColumns: 2) { color in
                        HStack(spacing: Space.small) {
                            Swatch(color: color.color)
                            ColorWords(title: ColorChoice.nearest(color.color), color: color)
                            Spacer(minLength: 0)
                        }
                        .spokenAsOne()
                    }
                }
            }
            .slotBox()
        }

        var mode: String {
            guard state.hasOwnSlots else {
                return L("It compares the material and the color when the print starts.")
            }
            let count = state.colors.count { state.slots[$0.id] != nil }
            return L("You select them: %1 of %2", String(count), String(state.colors.count))
        }

        func slot(for color: PlateFilament) -> FilamentSlot? {
            state.choices(for: color).first { $0.id == state.slots[color.id] }
        }

        @ViewBuilder func slots(for color: PlateFilament) -> some View {
            let choices = state.choices(for: color)
            if let slot = slot(for: color), !PrintStartState.isSame(slot.material, color.material) {
                Banner(text: L(
                    "The model needs %1, and this slot has %2. Check the spool.", color.material ?? "?",
                    slot.material ?? "?",
                ))
            }
            if choices.isEmpty {
                Text(L("No loaded slot can print this color.")).role(.small, .muted)
            } else {
                cellGrid(choices, minimum: 72, spacing: Space.small, androidColumns: 4) { slot in
                    SlotTile(
                        slot: slot, name: state.selectedPrinter?.status.name(of: slot.id) ?? "",
                        isSelected: state.slots[color.id] == slot.id,
                    ) { store.send(.selectSlot(filament: color.id, slot: slot.id)) }
                }
            }
        }
    }

    struct ColorWords: View {
        let title: String
        let color: PlateFilament

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).role(.label).lines(2)
                Text(Words.list(color.material, color.grams.map(Words.grams))).role(.small, .muted)
            }
            .multilineTextAlignment(.leading)
        }
    }

    /// The color that the model needs, and the spool that prints it.
    struct ColorRow: View {
        let color: PlateFilament
        let slot: FilamentSlot?
        let state: PrintStartState
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: Space.small) {
                    Swatch(color: color.color)
                    ColorWords(title: "\(color.id) · \(ColorChoice.nearest(color.color))", color: color)
                    Spacer(minLength: 0)
                    if let slot {
                        ZStack {
                            // The outline keeps a white or a black tube visible.
                            TubeShape().stroke(Color.app(.muted), lineWidth: 7)
                            TubeShape().stroke(Color(filament: slot.color), lineWidth: 5)
                        }
                        .frame(width: 32, height: 12)
                        .accessibilityHidden(true)
                        SpoolRing(color: slot.color, part: slot.remaining.map { Double($0) / 100 }, size: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(state.selectedPrinter?.status.name(of: slot.id) ?? "").role(.label)
                            Text(slot.material ?? "").role(.small, isSame ? .muted : .warning)
                        }
                        if !isSame {
                            IconView(.warning).role(.small, .warning)
                        }
                    } else {
                        StatusLabel(word: L("No slot"), tone: .warning, role: .small)
                    }
                    IconView(state.openColor == color.id ? .up : .down).role(.small, .muted)
                }
                .frame(minHeight: Target.height)
                .wholeArea()
                .spokenAsOne()
            }
            .pressable()
        }

        var isSame: Bool {
            PrintStartState.isSame(slot?.material, color.material)
        }
    }

    /// The tube between a color and its spool.
    struct TubeShape: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addQuadCurve(
                to: CGPoint(x: rect.midX, y: rect.midY), control: CGPoint(x: rect.width * 0.25, y: rect.minY),
            )
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.midY), control: CGPoint(x: rect.width * 0.75, y: rect.maxY),
            )
            return path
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

    struct SlotTile: View {
        let slot: FilamentSlot
        let name: String
        let isSelected: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                VStack(spacing: Space.hair) {
                    SpoolRing(color: slot.color, part: slot.remaining.map { Double($0) / 100 }, size: 36)
                    Text(name).role(.label)
                    Text(slot.material ?? "").role(.small, .muted).lines(1)
                    Text(slot.remaining.map { "\($0)%" } ?? " ").role(.small, .muted).steadyDigits()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.small)
                .choiceSurface(isSelected, .base)
            }
            .pressable()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    /// Two buttons, and a field for a larger number.
    struct PrintCopies: View {
        let store: PrintStartStore
        @State var text = "1"
        @FocusState var isWriting: Bool

        var copies: Int {
            store.state.copies
        }

        var body: some View {
            HStack(spacing: Space.tiny) {
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(L("Copies")).role(.label)
                    if copies > 1 {
                        Text(L("Each copy is a separate print in the queue.")).role(.small, .muted)
                    }
                }
                Spacer(minLength: 0)
                step(.minus, L("One copy less"), to: copies - 1).disabled(copies <= 1)
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .role(.heading)
                    .focused($isWriting)
                #if os(iOS) || os(Android)
                    .keyboardType(.numberPad)
                #endif
                    .frame(width: 48)
                    .accessibilityLabel(Text(L("Copies")))
                step(.plus, L("One copy more"), to: copies + 1).disabled(copies >= PrintStartState.mostCopies)
            }
            .frame(minHeight: Target.height)
            .onAppear { text = String(copies) }
            .onChange(of: copies) { _, copies in
                if Int(text) != copies {
                    text = String(copies)
                }
            }
            .onChange(of: text) { _, text in write(text) }
            .onChange(of: isWriting) { _, isWriting in
                if !isWriting {
                    text = String(copies)
                }
            }
        }

        /// An empty field is not a number yet, so the old number stays.
        func write(_ text: String) {
            guard let count = Int(text), count > 0, count != copies else { return }
            store.send(.setCopies(count))
            if count > PrintStartState.mostCopies {
                self.text = String(PrintStartState.mostCopies)
            }
        }

        func step(_ icon: Icon, _ name: String, to count: Int) -> some View {
            Button { store.send(.setCopies(count)) } label: {
                IconView(icon).role(.label)
                    .frame(width: Target.height, height: Target.height)
                    .background(Color.app(.base))
                    .clipShape(Circle())
            }
            .pressable()
            .accessibilityLabel(Text(name))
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
                        Banner(
                            text: L("This time is over. It is %1 now. Select a later one.", Words.time(Date())),
                            tone: .danger,
                        )
                    }
                    HStack(spacing: Space.small) {
                        ForEach(PrintStartState.quickDates(after: Date()), id: \.self) { quick in
                            Button { store.send(.setDate(quick)) } label: {
                                Text(word(quick)).role(.detail, .accent).lines(1)
                                    .frame(maxWidth: .infinity, minHeight: Target.height)
                                    .background(Color.app(.base))
                                    .clipShape(Capsule())
                            }
                            .pressable()
                        }
                    }
                }
                Text(state.start.advice).role(.small, .muted)
            }
        }

        func word(_ date: Date) -> String {
            Calendar.current.isDateInToday(date)
                ? L("Today at %1", Words.time(date)) : L("Tomorrow at %1", Words.time(date))
        }
    }

    extension PrintStart {
        var word: String {
            switch self {
            case .whenFree: L("In turn")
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

    /// Each option starts with the value of the server. The closed row shows how many are different.
    struct PrintOptionList: View {
        let store: PrintStartStore
        @State var isOpen = false

        var state: PrintStartState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Button { isOpen.toggle() } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L("Print options")).role(.label)
                            Text(
                                state.options.changes == 0 ? L("As on the server")
                                    : L("Changed: %1. The others are as on the server.", String(state.options.changes)),
                            ).role(.small, .muted).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        IconView(isOpen ? .up : .down).role(.small, .muted)
                    }
                    .frame(minHeight: Target.height)
                    .wholeArea()
                }
                .pressable()
                if isOpen {
                    rows
                    if state.options.changes > 0 {
                        QuietButton(L("Use the settings of the server")) { store.send(.setOptions(PrintOptions())) }
                    }
                }
            }
            .slotBox()
        }

        @ViewBuilder var rows: some View {
            let options = state.options
            let server = state.defaults
            toggle(L("Record a timelapse"), options.hasTimelapse, server.hasTimelapse) { $0.hasTimelapse = $1 }
            step(L("Bed levelling"), options.bedLevelling, server.bedLevelling) { $0.bedLevelling = $1 }
            step(L("Flow calibration"), options.flowCalibration, server.flowCalibration) { $0.flowCalibration = $1 }
            if state.hasTwoNozzles {
                step(L("Calibration of the nozzle offset"), options.nozzleOffset, server.nozzleOffset) {
                    $0.nozzleOffset = $1
                }
            }
            toggle(L("Vibration calibration"), options.vibrationCalibration, server.vibrationCalibration) {
                $0.vibrationCalibration = $1
            }
            toggle(L("Check of the first layer"), options.checksFirstLayer, server.checksFirstLayer) {
                $0.checksFirstLayer = $1
            }
        }

        func toggle(
            _ name: String, _ value: Bool?, _ server: Bool?, _ edit: @escaping (inout PrintOptions, Bool?) -> Void,
        ) -> some View {
            row(name, value.map(PrintStep.init), server.map(PrintStep.init), [.on, .off]) { options, step in
                edit(&options, step.map { $0 == .on })
            }
        }

        func step(
            _ name: String, _ value: PrintStep?, _ server: PrintStep?,
            _ edit: @escaping (inout PrintOptions, PrintStep?) -> Void,
        ) -> some View {
            row(name, value, server, [.auto, .on, .off], edit)
        }

        func row(
            _ name: String, _ value: PrintStep?, _ server: PrintStep?, _ steps: [PrintStep],
            _ edit: @escaping (inout PrintOptions, PrintStep?) -> Void,
        ) -> some View {
            VStack(spacing: Space.small) {
                Divider()
                MenuRow(
                    name: name, detail: server.map { L("On the server: %1", $0.word) },
                    selected: value?.rawValue ?? "",
                    options: [MenuOption(id: "", name: L("As on the server"))]
                        + steps.map { MenuOption(id: $0.rawValue, name: $0.word) },
                ) { id in
                    var options = state.options
                    edit(&options, PrintStep(rawValue: id))
                    store.send(.setOptions(options))
                }
            }
        }
    }

    struct MenuOption: Identifiable {
        let id: String
        let name: String
    }

    /// A name, and the menu of the system with its values.
    struct MenuRow: View {
        let name: String
        var detail: String?
        let selected: String
        let options: [MenuOption]
        let onSelect: (String) -> Void

        var body: some View {
            HStack(spacing: Space.small) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).role(.detail)
                    if let detail {
                        Text(detail).role(.small, .muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .nameOfControl()
                Picker(name, selection: Binding(get: { selected }, set: { onSelect($0) })) {
                    ForEach(options) { option in
                        Text(option.name).tag(option.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: Target.height)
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
                .frame(maxWidth: .infinity, alignment: .leading)
                .nameOfControl()
                Toggle(name, isOn: Binding(get: { isOn }, set: { onChange($0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .tint(Color.app(.accent))
            }
            .frame(minHeight: Target.height)
        }
    }

    extension PrintStep {
        init(_ isOn: Bool) {
            self = isOn ? .on : .off
        }

        var word: String {
            switch self {
            case .auto: L("Automatic")
            case .on: L("On")
            case .off: L("Off")
            }
        }
    }
#endif
