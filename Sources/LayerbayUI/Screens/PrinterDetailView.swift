#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct PrinterDetailView: View {
        let main: MainModel
        let detail: PrinterDetailModel
        let store: PrinterDetailStore
        let careStore: PrinterCareStore
        let firmwareStore: FirmwareStore
        let watchStore: WatchStore
        let slotStore: SlotStore
        let mainStore: MainStore
        /// The scroll positions of the section. nil for a page that no fold makes again.
        let places: ScrollPlaces?
        @State var shape: WindowShape?
        @Environment(\.colorScheme) var scheme
        #if !os(Android)
            @Environment(\.dynamicTypeSize) var textSize
            @Environment(\.accessibilityReduceMotion) var reduceMotion
        #endif

        init(main: MainModel, detail: PrinterDetailModel, places: ScrollPlaces? = nil) {
            self.main = main
            self.places = places
            self.detail = detail
            store = Store.of(detail)
            careStore = Store.of(detail.care)
            firmwareStore = Store.of(detail.firmware)
            watchStore = Store.of(main.watch)
            slotStore = Store.of(main.slots)
            mainStore = Store.of(main)
        }

        var state: PrinterDetailState {
            store.state
        }

        /// Large text needs one column.
        var isLargeText: Bool {
            #if os(Android)
                AndroidText.isLarge
            #else
                textSize.isAccessibilitySize
            #endif
        }

        var status: PrinterStatus {
            state.status
        }

        var width: Double {
            shape.map { Double($0.size.width) } ?? 400
        }

        var body: some View {
            page
                .readsWindow { follow($0) }
            #if os(iOS)
                .sensoryFeedback(.impact, trigger: state.command) { $1 != nil }
                .sensoryFeedback(.success, trigger: status.phase) { $1 == .finished }
            #endif
                .background(Color.app(.base))
                .navigationTitle(state.snapshot.printer.name)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #elseif os(Android)
                .modifier(PrinterDialogs(main: main, detail: detail))
            #endif
        }

        /// A new layout comes in softly. The first one, and a change of the size alone, have no motion.
        func follow(_ new: WindowShape) {
            #if os(Android)
                shape = new
            #else
                let isNew = shape != nil && shape?.page != new.page
                withAnimation(isNew && !reduceMotion ? .smooth(duration: Motion.roll) : nil) { shape = new }
            #endif
        }

        @ViewBuilder var page: some View {
            if let shape, shape.page != .column, !isLargeText {
                WindowReader { parts($0.page) }
            } else {
                column
            }
        }

        var column: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    notes
                    camera
                    title
                    states
                    if status.phase.hasPrint || status.phase == .finished {
                        progress
                    }
                    if status.phase.hasPrint, !floatsControls {
                        controls
                    }
                    values
                }
                .column()
                .background(alignment: .top) { glow }
                .animation(.smooth(duration: Motion.roll), value: status.phase)
            }
            .keepsScroll("printer", in: places)
            #if !os(Android)
                .safeAreaInset(edge: .bottom) {
                    if status.phase.hasPrint, floatsControls {
                        controls.padding(Space.small).floatingSurface()
                            .frame(maxWidth: 520).padding(.horizontal, Space.regular).padding(.bottom, Space.small)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            #endif
        }

        // MARK: The parts

        @ViewBuilder var notes: some View {
            if let error = state.error {
                Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
            }
            PrinterAgeNote(status: status, main: mainStore)
        }

        var camera: some View {
            CameraButton(camera: main.camera(for: state.snapshot.id), store: store)
        }

        /// What a person has to do now.
        @ViewBuilder var states: some View {
            if status.needsClearPlate {
                clearPlate
            }
            CalibrationCard(store: store)
            ProblemList(store: store)
            WatchSection(printer: store, store: watchStore)
        }

        @ViewBuilder var values: some View {
            temperatures
            fans
            units
            lightAndSpeed
            CareSection(store: careStore)
            ChecksRow(store: store)
            FirmwareRow(printer: store, store: firmwareStore)
            tools
        }

        @ViewBuilder var glow: some View {
            if status.phase.hasPrint {
                FilamentGlow(color: Color(filament: status.activeColor), isActive: status.phase == .printing)
                    .offset(y: -190)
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

        /// The second side of a fold can be too narrow for the picture.
        @ViewBuilder var progress: some View {
            if width < 310, !isLargeText {
                shortProgress
            } else {
                fullProgress
            }
        }

        var fullProgress: some View {
            AdaptiveRow(spacing: Space.regular) {
                PrintPicture(
                    .cover(printer: state.snapshot.id, job: status.jobName ?? ""), images: main.images,
                    part: status.progressPart, size: width < 400 ? 72 : 104, isLive: status.phase == .printing,
                )
                // The light keeps its old path in a picture that changes its size.
                .id(width < 400)
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(status.progressText ?? "").role(.screen, ink: .ink(filament: status.activeColor, in: scheme))
                        .fixedSize().rollingDigits(status.progressText)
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

        @ViewBuilder var controls: some View {
            if isLargeText {
                buttons
            } else {
                // “Continue” in Russian and Kazakh is long for one side of a fold.
                buttons.lines(1).minimumScaleFactor(0.7)
            }
        }

        var buttons: some View {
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
            // The value does not matter: this only asks if the heater accepts a new one.
            let isEditable = state.canSend(.heat(heater, -1))
            if isEditable {
                Button { store.send(.openPanel(.heater(heater))) } label: { reading(heater, value, isEditable: true) }
                    .buttonStyle(.plain)
            } else {
                reading(heater, value, isEditable: false)
            }
        }

        func reading(_ heater: Heater, _ value: Temperature, isEditable: Bool) -> some View {
            VStack(spacing: Space.tiny) {
                HStack(spacing: Space.tiny) {
                    IconView(heater.icon)
                    Text(heater.word(in: status))
                }
                .role(.small, .muted)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(Words.temperature(value)).role(.label).rollingDigits(value)
                    Text(Words.target(value)).role(.detail, .muted)
                }
                .steadyDigits().lines(1).minimumScaleFactor(0.7)
                if isEditable {
                    Text(L("Change")).role(.small, .accent)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Target.height)
            .spokenAsOne()
        }

        @ViewBuilder var fans: some View {
            let fans = Fan.allCases.filter { status.fans[$0] != nil }
            if status.phase != .offline, !fans.isEmpty {
                AdaptiveRow(alignment: .top, spacing: Space.small) {
                    ForEach(fans) { fan in
                        Button { store.send(.openPanel(.fan(fan))) } label: {
                            VStack(spacing: Space.tiny) {
                                FanWheel(speed: status.fans[fan] ?? 0, size: 44)
                                Text("\(status.fans[fan] ?? 0)%").role(.label).rollingDigits(status.fans[fan])
                                Text(fan.word).role(.small, .muted).multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity, minHeight: Target.height)
                            .spokenAsOne()
                        }
                        .pressable()
                    }
                }
                Divider()
            }
        }

        @ViewBuilder var tools: some View {
            if status.objectCount > 1, status.phase == .printing || status.phase == .paused {
                PillButton(title: L("Skip an object"), icon: .skip, kind: .normal) { store.send(.openPanel(.objects)) }
            }
            if status.canHeat {
                PillButton(title: L("Move the printer"), icon: .move, kind: .normal) {
                    store.send(.openPanel(.movement))
                }
                PillButton(title: L("Calibrate the printer"), icon: .care, kind: .normal) {
                    store.send(.openPanel(.calibration))
                }
            }
        }

        @ViewBuilder var units: some View {
            ForEach(status.units) { unit in
                VStack(alignment: .leading, spacing: Space.medium) {
                    HStack {
                        Text(unit.title).role(.label)
                        Spacer()
                        if let humidity = unit.humidity {
                            Text(L("Humidity %1%", String(humidity))).role(.detail, .muted)
                        }
                    }
                    dryer(unit)
                    slots(unit.slots) { unit.slotName($0) }
                }
            }
            if !status.external.isEmpty {
                VStack(alignment: .leading, spacing: Space.medium) {
                    Text(L("External spool")).role(.label)
                    slots(status.external) { status.name(of: status.external[$0].id) }
                }
            }
        }

        @ViewBuilder func dryer(_ unit: FilamentUnit) -> some View {
            if let dryer = unit.dryer, status.phase != .offline {
                Button { store.send(.openPanel(.dryer(unit.id))) } label: {
                    HStack(spacing: Space.medium) {
                        WarmAir(isOn: dryer.isOn)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L("Drying")).role(.label)
                            Text(
                                dryer.isOn
                                    ? Words.list(
                                        L("%1 left", Words.duration(minutes: dryer.minutes)),
                                        dryer.target.flatMap { $0 > 0 ? "\($0)°C" : nil },
                                    ) : L("Off"),
                            ).role(.small, .muted)
                        }
                        Spacer(minLength: 0)
                        IconView(.chevron).role(.small, .muted)
                    }
                    .padding(Space.medium)
                    .background(Color.app(dryer.isOn ? .warningTint : .group))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                    .spokenAsOne()
                }
                .pressable()
            }
        }

        func slots(_ slots: [FilamentSlot], name: @escaping (Int) -> String) -> some View {
            cellGrid(
                slots, minimum: isLargeText ? 300 : 148, spacing: Space.small, androidColumns: isLargeText ? 1 : 2,
            ) { slot in
                Button { store.send(.openPanel(.slot(slot.id))) } label: {
                    SlotView(
                        slot: slot, name: name(slots.firstIndex(of: slot) ?? 0), isActive: slot.isLoaded,
                        isPrinting: status.phase == .printing && slot.id == status.activeSlot,
                        spool: status.place(of: slot.id, printer: state.snapshot.id).flatMap(slotStore.state.spool),
                    )
                }
                .pressable()
                .disabled(status.phase == .offline)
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
        /// The spool of the inventory in this slot.
        var spool: Spool?

        /// The tag of the spool knows it best. A spool without a tag has the value of the inventory.
        var percent: Int? {
            slot.isEmpty ? nil : slot.remaining ?? spool.map { Int($0.remainingPart * 100) }
        }

        var words: String {
            let material = slot.isEmpty ? L("Empty") : slot.name ?? slot.material ?? ""
            return Words.list(material, spool?.colorName)
        }

        var body: some View {
            HStack(spacing: Space.small) {
                SpoolRing(
                    color: slot.isEmpty ? nil : slot.color,
                    part: slot.isEmpty ? 0 : percent.map { Double($0) / 100 },
                    size: 36, isTurning: isActive && isPrinting,
                )
                VStack(alignment: .leading, spacing: 0) {
                    Text(Words.list(name, percent.map { "\($0)%" })).role(.label)
                        .steadyDigits()
                    Text(words).role(.small, .muted).lines(2)
                }
                Spacer(minLength: 0)
            }
            .padding(Space.small)
            .background(Color.app(isActive ? .tint : .group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.medium).selectionStroke(isActive)
            }
            .spokenAsOne()
            .accessibilityAddTraits(isActive ? .isSelected : [])
        }
    }
#endif
