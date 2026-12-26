#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The sheet of one tool of the printer.
    struct PrinterPanelView: View {
        let store: PrinterDetailStore
        let watch: WatchStore
        let slots: SlotStore
        let calibration: CalibrationStore
        let firmware: FirmwareStore

        init(main: MainModel, detail: PrinterDetailModel) {
            store = Store.of(detail)
            watch = Store.of(main.watch)
            slots = Store.of(main.slots)
            calibration = Store.of(detail.calibration)
            firmware = Store.of(detail.firmware)
        }

        var state: PrinterDetailState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                    }
                    switch state.panel {
                    case let .slot(id): SlotPanel(id: id, store: store, slots: slots)
                    case let .dryer(unit): DryerPanel(unit: unit, store: store)
                    case let .heater(heater): HeaterPanel(heater: heater, store: store)
                    case let .fan(fan): FanPanel(fan: fan, store: store)
                    case .objects: ObjectsPanel(store: store)
                    case .movement: MovementPanel(store: store)
                    case .watch: WatchPanel(printer: store, store: watch)
                    case .checks: ChecksPanel(store: store, watch: watch)
                    case .calibration: CalibrationPanel(store: calibration)
                    case .firmware: FirmwarePanel(store: firmware)
                    // The camera has its own screen.
                    case .camera, nil: EmptyView()
                    }
                    PillButton(title: L("Close"), kind: .normal) { store.send(.closePanel) }
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 440, height: 620)
            #endif
                .presentationDetents([.large])
        }
    }

    /// The title of a panel with one sentence below it.
    struct PanelTitle: View {
        let title: String
        var detail: String?

        var body: some View {
            VStack(alignment: .leading, spacing: Space.tiny) {
                Text(title).role(.screen).accessibilityAddTraits(.isHeader)
                if let detail {
                    Text(detail).role(.detail, .muted)
                }
            }
        }
    }

    struct SlotPanel: View {
        let id: Int
        let store: PrinterDetailStore
        let slots: SlotStore

        var place: SlotPlace? {
            status.place(of: id, printer: store.state.snapshot.id)
        }

        var isChoosing: Bool {
            place.map { slots.state.choice == .spool(for: $0) } ?? false
        }

        var status: PrinterStatus {
            store.state.status
        }

        var position: FilamentRoute.Position {
            status.isChangingFilament ? .moving : status.isLoaded(id) ? .nozzle : .spool
        }

        var word: String {
            switch position {
            case .moving: L("The printer changes the filament")
            case .nozzle: L("In the nozzle")
            case .spool: L("On the spool")
            }
        }

        var body: some View {
            if let slot = status.slot(id) {
                PanelTitle(
                    title: slot.isEmpty ? L("Empty") : slot.name ?? slot.material ?? "",
                    detail: Words.list(status.name(of: id), word),
                )
                if isChoosing, let place {
                    SpoolChoice(place: place, store: slots)
                } else {
                    FilamentRoute(slot: slot, position: position)
                    if let place {
                        SlotSpool(place: place, store: slots)
                    }
                    controls(slot)
                }
            }
        }

        func controls(_ slot: FilamentSlot) -> some View {
            VStack(alignment: .leading, spacing: Space.large) {
                if slot.isLoaded {
                    PillButton(title: L("Unload"), isBusy: store.state.command == .unload(id)) {
                        store.send(.unload(id))
                    }
                    .disabled(!store.state.canSend(.unload(id)))
                } else {
                    PillButton(title: L("Load into the nozzle"), isBusy: store.state.command == .load(id)) {
                        store.send(.load(id))
                    }
                    .disabled(!store.state.canSend(.load(id)))
                }
                Text(note(slot)).role(.small, .muted)
            }
        }

        func note(_ slot: FilamentSlot) -> String {
            if status.phase.hasPrint {
                return L("The printer controls the filament during a print.")
            }
            if slot.isEmpty {
                return L("Put a spool into this slot first.")
            }
            return L("The nozzle becomes hot, and the print head moves. Keep your hands away.")
        }
    }

    struct DryerPanel: View {
        let unit: Int
        let store: PrinterDetailStore

        var state: PrinterDetailState {
            store.state
        }

        var body: some View {
            if let dryer = state.status.dryer(unit) {
                PanelTitle(title: L("Drying"), detail: state.status.units.first { $0.id == unit }?.title)
                HStack(spacing: Space.large) {
                    WarmAir(isOn: dryer.isOn)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(dryer.isOn ? Words.duration(minutes: dryer.minutes) : "\(state.drying.temperature)°C")
                            .role(.screen).rollingDigits(dryer.minutes)
                        Text(dryer.isOn ? L("Time left") : L("%1 h", String(state.drying.hours))).role(.detail, .muted)
                    }
                }
                .padding(Space.regular)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.app(dryer.isOn ? .warningTint : .group))
                .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                if dryer.isOn {
                    PillButton(
                        title: L("Stop drying"), icon: .stop, kind: .danger,
                        isBusy: state.command == .stopDrying(unit),
                    ) { store.send(.stopDrying) }
                        .disabled(!state.canSend(.stopDrying(unit)))
                } else {
                    values(dryer)
                }
                PlannedDryings(unit: unit, state: state, store: store)
                if state.status.driesFromDisplayOnly {
                    Text(L("This printer dries only from its own display.")).role(.detail, .warning)
                } else if let obstacle = dryer.obstacle {
                    Text(obstacle.message).role(.detail, .warning)
                }
            }
        }

        @ViewBuilder func values(_ dryer: Dryer) -> some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Temperature")).role(.label)
                StepSlider(
                    value: Double(state.drying.temperature),
                    range: Double(DryingDraft.lowest) ... Double(dryer.limit),
                    step: 5,
                ) { store.send(.setDrying(temperature: Int($0), hours: state.drying.hours)) }
                    .accessibilityLabel(Text(L("Temperature")))
                    .accessibilityValue(Text("\(state.drying.temperature)°C"))
                Text(L("Time")).role(.label)
                StepSlider(value: Double(state.drying.hours), range: 1 ... 24, step: 1) { store.send(.setDrying(
                    temperature: state.drying.temperature,
                    hours: Int($0),
                )) }
                .accessibilityLabel(Text(L("Time")))
                .accessibilityValue(Text(L("%1 h", String(state.drying.hours))))
                if let recommended = state.drying.recommended {
                    let isHigh = state.drying.temperature > recommended
                    Text(
                        isHigh
                            ? L(
                                "The server recommends %1°C at most. More heat can make these spools soft.",
                                String(recommended),
                            )
                            : L("The server recommends %1°C for these spools.", String(recommended)),
                    )
                    .role(.small, isHigh ? .warning : .muted)
                }
            }
            DryingDelay(state: state, store: store)
            let isLater = state.drying.delay > 0
            PillButton(
                title: isLater ? L("Plan the drying") : L("Start drying"),
                isBusy: state.command == command || !state.drying.isReady || state.isPlanning,
            ) { store.send(.startDrying) }
                // The printer can be busy now: the server waits for the time.
                .disabled(isLater ? state.isPlanning || state.status.driesFromDisplayOnly : !state.canSend(command))
        }

        var command: PrinterCommand {
            .dry(unit: unit, temperature: state.drying.temperature, hours: state.drying.hours)
        }
    }

    struct FanPanel: View {
        let fan: Fan
        let store: PrinterDetailStore
        @State var speed: Int

        init(fan: Fan, store: PrinterDetailStore) {
            self.fan = fan
            self.store = store
            // The printer reports steps of 7 percent.
            let current = Double(store.state.status.fans[fan] ?? 0)
            _speed = State(initialValue: Int((current / 10).rounded()) * 10)
        }

        var body: some View {
            PanelTitle(title: fan.word)
            HStack(spacing: Space.large) {
                FanWheel(speed: speed, size: 96)
                Text(speed == 0 ? L("Off") : "\(speed)%").role(.screen).steadyDigits()
            }
            StepSlider(value: Double(speed), range: 0 ... 100, step: 10) { speed = Int($0) }
                .accessibilityLabel(Text(fan.word))
                .accessibilityValue(Text("\(speed)%"))
            if store.state.status.phase.hasPrint {
                Text(L("The print can change this speed again.")).role(.small, .muted)
            }
            PillButton(title: L("Set the speed"), isBusy: store.state.command == .fan(fan, speed)) {
                store.send(.setFan(fan, speed))
            }
            .disabled(!store.state.canSend(.fan(fan, speed)))
        }
    }

    struct HeaterPanel: View {
        let heater: Heater
        let store: PrinterDetailStore
        @State var target: Int

        init(heater: Heater, store: PrinterDetailStore) {
            self.heater = heater
            self.store = store
            _target = State(initialValue: Int(heater.value(in: store.state.status)?.target ?? 0))
        }

        var body: some View {
            PanelTitle(
                title: heater.word(in: store.state.status),
                detail: heater.value(in: store.state.status).map { L("Now %1", Words.temperature($0)) },
            )
            Text(target == 0 ? L("Off") : "\(target)°C").role(.screen).steadyDigits().frame(maxWidth: .infinity)
            StepSlider(value: Double(target), range: 0 ... Double(heater.limit), step: 5) { target = Int($0) }
                .accessibilityLabel(Text(heater.word(in: store.state.status)))
                .accessibilityValue(Text("\(target)°C"))
            Text(L("The heater starts immediately. Do not leave a hot printer alone.")).role(.small, .muted)
            PillButton(
                title: target == 0 ? L("Switch off") : L("Heat to %1°C", String(target)),
                isBusy: store.state.command == .heat(heater, target),
            ) { store.send(.setTemperature(heater, target)) }
                .disabled(!store.state.canSend(.heat(heater, target)))
        }
    }

    struct ObjectsPanel: View {
        let store: PrinterDetailStore

        var state: PrinterDetailState {
            store.state
        }

        var body: some View {
            PanelTitle(
                title: L("Skip an object"),
                detail: L("Select an object that failed. The printer continues with the others."),
            )
            if let objects = state.skip.objects {
                if objects.isEmpty {
                    Text(L("The server does not know the objects of this print.")).role(.body, .muted)
                }
                PlateMap(objects: objects, selected: state.skip.selected, size: 280) { store.send(.toggleObject($0)) }
                ForEach(objects) { object in
                    ChoiceRow(
                        title: String((objects.firstIndex(of: object) ?? 0) + 1) + ". " + object.name,
                        detail: object.isSkipped ? L("Skipped") : nil,
                        isSelected: state.skip.selected.contains(object.id),
                    ) { store.send(.toggleObject(object.id)) }
                        .disabled(object.isSkipped)
                }
                if !state.skip.selected.isEmpty, !state.skip.canSkip {
                    Text(L("One object must stay. To end the complete print, use “Stop”.")).role(.detail, .warning)
                }
                if !state.status.canSkip {
                    Text(L("You can skip an object after the first layer.")).role(.detail, .warning)
                }
                PillButton(title: L("Skip: %1", String(state.skip.selected.count)), kind: .danger, isBusy: isBusy) {
                    store.send(.requestSkip)
                }
                .disabled(!state.skip.canSkip || !state.canSend(.skip([])))
                .confirmationDialog(
                    L("Skip the selected objects?"),
                    isPresented: question(state.skip.asksConfirmation) { store.send(.cancelSkip) },
                    titleVisibility: .visible,
                ) {
                    Button(L("Skip"), role: .destructive) { store.send(.confirmSkip) }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelSkip) }
                } message: {
                    Text(L("The printer does not finish them. You cannot change this later."))
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(Space.section)
            }
        }

        var isBusy: Bool {
            if case .skip = state.command { true } else { false }
        }
    }

    struct MovementPanel: View {
        let store: PrinterDetailStore
        @State var step = 10
        /// The head on the drawing follows the last command and comes back.
        @State var nudge = CGSize.zero
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var state: PrinterDetailState {
            store.state
        }

        var body: some View {
            PanelTitle(
                title: L("Move the printer"),
                detail: L("Nothing stops the printer at the end of an axis. Look at it while you move it."),
            )
            PillButton(
                title: L("Go to the start position"), icon: .home,
                kind: state.movement.isAtStart ? .normal : .primary, isBusy: state.command == .move(.start),
            ) { store.send(.move(.start)) }
                .disabled(!state.canMove(.start))
            if state.movement.isAtStart {
                Text(L("Wait until the printer stops before you move it.")).role(.small, .muted)
            } else {
                Text(L("The printer must go to its start position first.")).role(.small, .muted)
            }
            Picker(L("Step"), selection: $step) {
                ForEach(PrinterMove.steps, id: \.self) { step in
                    Text(L("%1 mm", String(step))).tag(step)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            HStack(alignment: .top, spacing: Space.large) {
                plate
                gap
            }
            .frame(maxWidth: .infinity)
            .opacity(state.movement.isAtStart ? 1 : 0.5)
            Text(L("The nozzle comes closer to the bed by 1 mm, or by the distance that you opened before."))
                .role(.small, .muted)
        }

        var plate: some View {
            VStack(spacing: Space.small) {
                arrow(.up, L("To the back"), .back(step), CGSize(width: 0, height: -12))
                HStack(spacing: Space.small) {
                    arrow(.back, L("To the left"), .left(step), CGSize(width: -12, height: 0))
                    ZStack {
                        RoundedRectangle(cornerRadius: Radius.medium).fill(Color(filament: "CDB58A"))
                        RoundedRectangle(cornerRadius: Radius.small).fill(Color.app(.muted))
                            .frame(width: 26, height: 26)
                            .overlay { Circle().fill(Color(filament: "D9A441")).frame(width: 8, height: 8) }
                            .offset(nudge)
                    }
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                    arrow(.chevron, L("To the right"), .right(step), CGSize(width: 12, height: 0))
                }
                arrow(.down, L("To the front"), .front(step), CGSize(width: 0, height: 12))
            }
        }

        var gap: some View {
            VStack(spacing: Space.small) {
                arrow(.plus, L("Open the gap between the nozzle and the bed"), .open(step), .zero)
                VStack(spacing: Space.tiny) {
                    RoundedRectangle(cornerRadius: 2).fill(Color(filament: "D9A441")).frame(width: 14, height: 12)
                    Text(state.movement.gap == 0 ? " " : "\(state.movement.gap)").role(.label)
                        .rollingDigits(state.movement.gap)
                    Capsule().fill(Color(filament: "CDB58A")).frame(width: 56, height: 8)
                }
                .frame(width: 56, height: 72)
                .accessibilityHidden(true)
                arrow(.minus, L("Close the gap between the nozzle and the bed"), .close(step), .zero)
            }
        }

        func arrow(_ icon: Icon, _ word: String, _ move: PrinterMove, _ direction: CGSize) -> some View {
            Button {
                store.send(.move(move))
                guard !reduceMotion else { return }
                withAnimation(.snappy(duration: Motion.press)) { nudge = direction }
                Task {
                    try? await Task.sleep(for: .milliseconds(260))
                    withAnimation(.spring(duration: Motion.roll, bounce: 0.4)) { nudge = .zero }
                }
            } label: {
                IconView(icon).role(.heading)
                    .frame(width: 56, height: 56)
                    .background(Color.app(.well))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
            }
            .pressable()
            .disabled(!state.canMove(move))
            .accessibilityLabel(Text(word))
        }
    }

    extension Dryer.Obstacle {
        var message: String {
            switch self {
            case .power: L("The AMS needs its own power adapter to dry.")
            case .filamentAtOutlet: L("Filament is in the outlet of the AMS. Unload it first.")
            case .busy: L("The AMS is busy now. Try again later.")
            }
        }
    }

    extension Fan {
        var word: String {
            switch self {
            case .part: L("Part fan")
            case .aux: L("Side fan")
            case .secondAux: L("Second side fan")
            case .chamber: L("Chamber fan")
            }
        }
    }

    extension Heater {
        func word(in status: PrinterStatus) -> String {
            switch self {
            case .nozzle where status.secondNozzle == nil: L("Nozzle")
            case .nozzle: L("Left nozzle")
            case .secondNozzle: L("Right nozzle")
            case .bed: L("Bed")
            case .chamber: L("Chamber")
            }
        }

        var icon: Icon {
            switch self {
            case .nozzle, .secondNozzle: .nozzle
            case .bed: .bed
            case .chamber: .chamber
            }
        }
    }
#endif
