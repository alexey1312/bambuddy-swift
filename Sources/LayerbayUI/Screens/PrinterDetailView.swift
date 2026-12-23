#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct PrinterDetailView: View {
        let main: MainModel
        let store: PrinterDetailStore
        @Environment(\.colorScheme) var scheme
        @State var heated: Heater?
        #if !os(Android)
            @Environment(\.dynamicTypeSize) var textSize
        #endif

        init(main: MainModel, detail: PrinterDetailModel) {
            self.main = main
            store = Store.of(detail)
        }

        var state: PrinterDetailState {
            store.state
        }

        var status: PrinterStatus {
            state.status
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                    }
                    CameraView(main.camera(for: state.snapshot.id), printer: state.snapshot, isStream: true)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                    title
                    if status.needsClearPlate {
                        clearPlate
                    }
                    problems
                    if status.phase.hasPrint || status.phase == .finished {
                        progress
                    }
                    if status.phase.hasPrint, !floatsControls {
                        controls
                    }
                    temperatures
                    units
                    lightAndSpeed
                }
                .column()
                .background(alignment: .top) {
                    if status.phase.hasPrint {
                        FilamentGlow(color: Color(filament: status.activeColor), isActive: status.phase == .printing)
                            .offset(y: -190)
                    }
                }
                .animation(.smooth(duration: Motion.roll), value: status.phase)
            }
            #if !os(Android)
            .safeAreaInset(edge: .bottom) {
                if status.phase.hasPrint, floatsControls {
                    controls.padding(Space.small).floatingSurface()
                        .frame(maxWidth: 520).padding(.horizontal, Space.regular).padding(.bottom, Space.small)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            #endif
            #if os(iOS)
            .sensoryFeedback(.impact, trigger: state.command) { $1 != nil }
            .sensoryFeedback(.success, trigger: status.phase) { $1 == .finished }
            #endif
            .background(Color.app(.base))
            .navigationTitle(state.snapshot.printer.name)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .confirmationDialog(
                    L("Stop this print?"), isPresented: Binding(
                        get: { state.confirmsStop }, set: { if !$0 { store.send(.cancelStop) } },
                    ), titleVisibility: .visible,
                ) {
                    Button(L("Stop the print"), role: .destructive) { store.send(.confirmStop) }
                    Button(L("Continue printing"), role: .cancel) { store.send(.cancelStop) }
                } message: {
                    Text(L("You cannot continue a print after a stop."))
                }
                .sheet(item: $heated) { heater in
                    HeaterSheet(
                        heater: heater, target: Int(heater.value(in: status)?.target ?? 0),
                    ) { target in
                        store.send(heater == .nozzle ? .setNozzle(target) : .setBed(target))
                        heated = nil
                    } onCancel: {
                        heated = nil
                    }
                }
        }

        /// Large text needs the full screen, so the controls are then a part of the page.
        var floatsControls: Bool {
            #if os(Android)
                false
            #else
                !textSize.isAccessibilitySize
            #endif
        }

        var title: some View {
            AdaptiveRow(alignment: .firstTextBaseline, spacing: Space.small) {
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(status.jobName ?? state.snapshot.printer.name).role(.heading)
                        .accessibilityAddTraits(.isHeader)
                    Text(Words.list(state.snapshot.printer.model, status.stage)).role(.detail, .muted)
                }
                Spacer(minLength: Space.small)
                StatusLabel(status, role: .label)
            }
        }

        var clearPlate: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                Text(L("Clear the build plate")).role(.heading)
                Text(L("Remove the print. The next print in the queue can start after your confirmation."))
                    .role(.detail, .muted)
                PillButton(title: L("The plate is clear"), icon: .check, isBusy: state.command == .clearPlate) {
                    store.send(.clearPlate)
                }
                .disabled(!state.canSend(.clearPlate))
            }
            .padding(Space.regular)
            .background(Color.app(.warningTint))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }

        @ViewBuilder var problems: some View {
            if !status.problems.isEmpty {
                VStack(alignment: .leading, spacing: Space.small) {
                    ForEach(status.problems) { problem in
                        Banner(
                            text: problem.message,
                            tone: problem.severity == .error ? .danger : problem.needsUser ? .warning : .calm,
                        )
                    }
                    Button { store.send(.clearProblems) } label: {
                        Text(L("Hide these messages")).role(.label, .accent).frame(minHeight: Target.height)
                    }
                    .buttonStyle(.plain)
                    .disabled(!state.canSend(.clearProblems))
                }
            }
        }

        var progress: some View {
            AdaptiveRow(spacing: Space.regular) {
                PrintPicture(
                    .cover(printer: state.snapshot.id, job: status.jobName ?? ""), images: main.images,
                    part: status.progressPart, size: 104, isLive: status.phase == .printing,
                )
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(status.progressText ?? "").role(.screen, ink: .ink(filament: status.activeColor, in: scheme))
                        .rollingDigits(status.progressText)
                    Text(status.layerText ?? "").role(.detail, .muted).rollingDigits(status.layerText)
                }
                Spacer(minLength: Space.small)
                if status.phase == .printing, let minutes = status.remainingMinutes {
                    VStack(alignment: .trailing, spacing: Space.hair) {
                        Text(Words.duration(minutes: minutes)).role(.value).rollingDigits(minutes)
                        Text(status.endText() ?? "").role(.detail, .muted)
                    }
                    .fixedSize()
                }
            }
            .spokenAsOne()
        }

        var controls: some View {
            AdaptiveRow(spacing: Space.medium) {
                if status.phase == .paused {
                    PillButton(title: L("Resume"), icon: .play, isBusy: state.command == .resume) { store.send(.resume)
                    }
                    .disabled(!state.canSend(.resume))
                } else {
                    PillButton(title: L("Pause"), icon: .pause, isBusy: state.command == .pause) { store.send(.pause) }
                        .disabled(!state.canSend(.pause))
                }
                PillButton(title: L("Stop"), icon: .stop, kind: .danger, isBusy: state.command == .stop) {
                    store.send(.requestStop)
                }
                .disabled(!state.canSend(.stop))
            }
        }

        @ViewBuilder var temperatures: some View {
            if status.phase != .offline {
                VStack(spacing: Space.regular) {
                    Divider()
                    AdaptiveRow(alignment: .top, spacing: Space.small) {
                        ForEach(Heater.allCases) { heater in
                            if let value = heater.value(in: status) {
                                temperature(heater, value)
                            }
                        }
                    }
                    Divider()
                }
            }
        }

        @ViewBuilder func temperature(_ heater: Heater, _ value: Temperature) -> some View {
            let isEditable = heater == .nozzle ? state.canSend(.nozzle(0)) : heater == .bed && state.canSend(.bed(0))
            if isEditable {
                Button { heated = heater } label: { reading(heater, value, isEditable: true) }
                    .buttonStyle(.plain)
            } else {
                reading(heater, value, isEditable: false)
            }
        }

        func reading(_ heater: Heater, _ value: Temperature, isEditable: Bool) -> some View {
            VStack(spacing: Space.tiny) {
                HStack(spacing: Space.tiny) {
                    IconView(heater.icon)
                    Text(heater.word)
                }
                .role(.small, .muted)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(Words.temperature(value)).role(.label).rollingDigits(value)
                    Text(Words.target(value)).role(.detail, .muted)
                }
                .steadyDigits()
                if isEditable {
                    Text(L("Change")).role(.small, .accent)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Target.height)
            .spokenAsOne()
        }

        @ViewBuilder var units: some View {
            ForEach(status.units) { unit in
                VStack(alignment: .leading, spacing: Space.medium) {
                    HStack {
                        Text(L("AMS %1", unit.letter)).role(.label)
                        Spacer()
                        if let humidity = unit.humidity {
                            Text(L("Humidity %1%", String(humidity))).role(.detail, .muted)
                        }
                    }
                    slots(unit.slots) { unit.letter + String($0 + 1) }
                }
            }
            if !status.external.isEmpty {
                VStack(alignment: .leading, spacing: Space.medium) {
                    Text(L("External spool")).role(.label)
                    slots(status.external) { _ in L("External") }
                }
            }
        }

        func slots(_ slots: [FilamentSlot], name: @escaping (Int) -> String) -> some View {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: Space.small)], spacing: Space.small) {
                ForEach(slots) { slot in
                    SlotView(
                        slot: slot, name: name(slots.firstIndex(of: slot) ?? 0), isActive: slot.id == status.activeSlot,
                        isPrinting: status.phase == .printing,
                    )
                }
            }
        }

        @ViewBuilder var lightAndSpeed: some View {
            if status.phase != .offline {
                VStack(spacing: 0) {
                    if let isLightOn = status.isLightOn {
                        HStack(spacing: Space.small) {
                            IconView(.light)
                            Text(L("Light"))
                            Spacer()
                            Toggle(L("Light"), isOn: Binding(get: { isLightOn }, set: { store.send(.setLight($0)) }))
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .disabled(state.command != nil)
                        }
                        .role(.body)
                        .frame(minHeight: Target.height)
                    }
                    if status.phase.hasPrint, let speed = status.speed {
                        HStack(spacing: Space.small) {
                            IconView(.speed)
                            Text(L("Speed"))
                            Spacer()
                            Picker(L("Speed"), selection: Binding(
                                get: { speed }, set: { store.send(.setSpeed($0)) },
                            )) {
                                ForEach(PrintSpeed.allCases, id: \.self) { speed in
                                    Text(speed.word).tag(speed)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .disabled(!state.canSend(.speed(speed)))
                        }
                        .role(.body)
                        .frame(minHeight: Target.height)
                    }
                }
            }
        }
    }

    struct SlotView: View {
        let slot: FilamentSlot
        let name: String
        let isActive: Bool
        let isPrinting: Bool

        var body: some View {
            HStack(spacing: Space.small) {
                SpoolRing(
                    color: slot.isEmpty ? nil : slot.color,
                    part: slot.isEmpty ? 0 : slot.remaining.map { Double($0) / 100 },
                    size: 36, isTurning: isActive && isPrinting,
                )
                VStack(alignment: .leading, spacing: 0) {
                    Text(Words.list(name, slot.remaining.flatMap { slot.isEmpty ? nil : "\($0)%" })).role(.label)
                        .steadyDigits()
                    Text(slot.isEmpty ? L("Empty") : slot.name ?? slot.material ?? "").role(.small, .muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(Space.small)
            .background(Color.app(isActive ? .tint : .group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.medium).stroke(Color.app(.accent), lineWidth: isActive ? 2 : 0)
            }
            .spokenAsOne()
            .accessibilityAddTraits(isActive ? .isSelected : [])
        }
    }

    enum Heater: String, CaseIterable, Identifiable {
        case nozzle, secondNozzle, bed, chamber

        var id: String {
            rawValue
        }

        var word: String {
            switch self {
            case .nozzle: L("Nozzle")
            case .secondNozzle: L("Nozzle 2")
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

        func value(in status: PrinterStatus) -> Temperature? {
            switch self {
            case .nozzle: status.nozzle
            case .secondNozzle: status.secondNozzle
            case .bed: status.bed
            case .chamber: status.chamber
            }
        }
    }

    struct HeaterSheet: View {
        let heater: Heater
        @State var target: Int
        let onSet: (Int) -> Void
        let onCancel: () -> Void

        init(heater: Heater, target: Int, onSet: @escaping (Int) -> Void, onCancel: @escaping () -> Void) {
            self.heater = heater
            _target = State(initialValue: target)
            self.onSet = onSet
            self.onCancel = onCancel
        }

        var limit: Int {
            heater == .nozzle ? PrinterDetailState.nozzleLimit : PrinterDetailState.bedLimit
        }

        var body: some View {
            VStack(spacing: Space.large) {
                Text(heater.word).role(.heading)
                Text(target == 0 ? L("Off") : "\(target)°C").role(.screen).steadyDigits()
                Slider(
                    value: Binding(get: { Double(target) }, set: { target = Int($0) }), in: 0 ... Double(limit),
                    step: 5,
                )
                .accessibilityLabel(Text(heater.word))
                .accessibilityValue(Text("\(target)°C"))
                Text(L("The heater starts immediately. Do not leave a hot printer alone.")).role(.small, .muted)
                    .multilineTextAlignment(.center)
                PillButton(title: target == 0 ? L("Switch off") : L("Heat to %1°C", String(target))) { onSet(target) }
                PillButton(title: L("Cancel"), kind: .normal, action: onCancel)
            }
            .padding(Space.huge)
            .frame(maxWidth: 480)
            .presentationDetents([.medium, .large])
        }
    }

    extension FilamentUnit {
        /// The letter on the display of the printer.
        var letter: String {
            let index = id >= 128 ? id - 128 : id
            let letter = index < 26 ? String(UnicodeScalar(UInt8(65 + index))) : String(id)
            return isHighTemperature ? "HT-" + letter : letter
        }
    }
#endif
