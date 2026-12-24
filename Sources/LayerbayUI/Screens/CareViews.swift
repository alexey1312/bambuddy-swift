#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The plug and the maintenance on the screen of a printer.
    struct CareSection: View {
        let store: PrinterCareStore

        var state: PrinterCareState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                if let error = state.error, !state.isOpen {
                    Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                }
                if let plug = state.plug {
                    power(plug)
                }
                if let next = state.sorted.first {
                    tasks(next)
                }
            }
            .sheet(isPresented: Binding(
                get: { state.isOpen }, set: { if !$0 { store.send(.closeTasks) } },
            )) {
                CareTasksView(store: store)
            }
        }

        func power(_ plug: SmartPlug) -> some View {
            HStack(spacing: Space.medium) {
                IconView(.power).role(.heading, plug.isOn == true ? .accent : .muted).frame(width: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("Power")).role(.label)
                    Text(detail(plug)).role(.small, .muted)
                }
                Spacer(minLength: Space.small)
                if state.isSwitching {
                    ProgressView()
                }
                if plug.hasSwitch, let isOn = plug.isOn {
                    Toggle(L("Power"), isOn: Binding(get: { isOn }, set: { store.send(.setPower($0)) }))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .disabled(!state.canSwitch)
                }
            }
            .padding(Space.medium)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
            .confirmationDialog(
                L("Switch the power of the printer off?"),
                isPresented: question(state.asksOff) { store.send(.cancelOff) }, titleVisibility: .visible,
            ) {
                Button(L("Switch off"), role: .destructive) { store.send(.confirmOff) }
                Button(L("Cancel"), role: .cancel) { store.send(.cancelOff) }
            } message: {
                Text(
                    state.isHot
                        ? L("The nozzle is still hot, and its fan needs power. Wait until it is below 50°C.")
                        : L("The printer does not finish its work first."),
                )
            }
        }

        func detail(_ plug: SmartPlug) -> String {
            guard let isOn = plug.isOn else { return L("The plug does not answer") }
            if isOn, plug.hasSwitch, !state.canSwitch, !state.isSwitching {
                return L("The power stays on during a print")
            }
            return Words.list(
                plug.watts.map { L("%1 W", String(Int($0.rounded()))) },
                plug.today.map { L("Today %1 kWh", Words.number(($0 * 100).rounded() / 100)) },
                isOn ? nil : L("Off"),
            )
        }

        func tasks(_ next: CareTask) -> some View {
            Button { store.send(.openTasks) } label: {
                HStack(spacing: Space.medium) {
                    IconView(.care).role(.heading, state.dueCount > 0 ? .warning : .muted).frame(width: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("Maintenance")).role(.label)
                        Text(Words.list(next.title, next.leftText)).role(.small, next.isDue ? .warning : .muted)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: Space.small)
                    if state.dueCount > 0 {
                        Text(String(state.dueCount)).role(.label, .warning)
                            .accessibilityLabel(Text(L("Due: %1", String(state.dueCount))))
                    }
                    IconView(.chevron).role(.small, .muted)
                }
                .padding(Space.medium)
                .background(Color.app(state.dueCount > 0 ? .warningTint : .group))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                .spokenAsOne()
            }
            .pressable()
        }
    }

    struct CareTasksView: View {
        let store: PrinterCareStore
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var state: PrinterCareState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.medium) {
                    PanelTitle(
                        title: L("Maintenance"),
                        detail: L("The bar shows how much of the time to the next service is over."),
                    )
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                    }
                    ForEach(state.sorted) { task in
                        row(task)
                    }
                    PillButton(title: L("Close"), kind: .normal) { store.send(.closeTasks) }
                }
                .padding(Space.huge)
                .readable(520)
                .animation(reduceMotion ? nil : .snappy(duration: Motion.roll), value: state.tasks)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 460, height: 620)
            #endif
                .presentationDetents([.large])
                .confirmationDialog(
                    L("Is “%1” done?", state.askedTask?.title ?? ""),
                    isPresented: question(state.question != nil) { store.send(.cancelDone) },
                    titleVisibility: .visible,
                ) {
                    Button(L("Done")) { store.send(.confirmDone) }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelDone) }
                } message: {
                    Text(L("Bambuddy writes this to its log and counts from zero."))
                }
        }

        func row(_ task: CareTask) -> some View {
            HStack(alignment: .center, spacing: Space.medium) {
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(task.title).role(.label)
                    ServiceBar(part: task.usedPart, tone: task.isDue ? .danger : task.isSoon ? .warning : .accent)
                    HStack(spacing: Space.tiny) {
                        if task.isDue || task.isSoon {
                            IconView(.warning).role(.small, task.isDue ? .danger : .warning)
                        }
                        Text(task.leftText).role(.small, task.isDue ? .danger : task.isSoon ? .warning : .muted)
                    }
                }
                Spacer(minLength: 0)
                Button { store.send(.requestDone(task.id)) } label: {
                    Group {
                        if state.busyTask == task.id {
                            ProgressView()
                        } else {
                            Text(L("Mark")).role(.label, .accent)
                        }
                    }
                    .padding(.horizontal, Space.regular)
                    .frame(minHeight: Target.height)
                    .background(Color.app(.base))
                    .clipShape(Capsule())
                }
                .pressable()
                .disabled(state.busyTask != nil)
                .accessibilityLabel(Text(L("Mark “%1” as done", task.title)))
            }
            .padding(Space.regular)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        }
    }

    struct ServiceBar: View {
        static let width = 168.0

        let part: Double
        let tone: ColorToken

        var body: some View {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.app(.well)).frame(width: Self.width, height: 8)
                Capsule().fill(Color.app(tone)).frame(width: max(Self.width * part, 8), height: 8)
            }
            .accessibilityHidden(true)
        }
    }

    extension CareTask {
        /// The server has English names for its own tasks. A task of the owner keeps its name.
        var title: String {
            switch name {
            case "Clean Carbon Rods": L("Clean the carbon rods")
            case "Lubricate Steel Rods": L("Lubricate the steel rods")
            case "Clean Steel Rods": L("Clean the steel rods")
            case "Lubricate Linear Rails": L("Lubricate the linear rails")
            case "Clean Linear Rails": L("Clean the linear rails")
            case "Clean Nozzle/Hotend": L("Clean the nozzle")
            case "Check Belt Tension": L("Check the belts")
            case "Clean Build Plate": L("Clean the build plate")
            case "Check PTFE Tube": L("Check the PTFE tube")
            case "Lubricate X/Y Rails": L("Lubricate the X and Y rails")
            default: name
            }
        }

        var leftText: String {
            let value = Int(abs(left).rounded())
            let amount = switch unit {
            case .hours: L("%1 h", String(value))
            case .days: L("%1 d", String(value))
            case .prints: L("Prints: %1", String(value))
            case .grams: Words.weight(Double(value))
            }
            return isDue || left < 0 ? L("Late by %1", amount) : L("%1 left", amount)
        }
    }
#endif
