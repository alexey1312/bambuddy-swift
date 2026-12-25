#if os(watchOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// The watch answers one question: how is the print? A second screen has the controls.
    public struct WatchRootView: View {
        let app: AppModel
        let store: AppStore
        @Environment(\.scenePhase) private var scenePhase

        public init(_ app: AppModel) {
            self.app = app
            store = Store.of(app)
        }

        public var body: some View {
            Group {
                switch store.state.route {
                case .starting:
                    ProgressView()
                case .connection:
                    if let connection = app.connection {
                        WatchConnectionView(store: Store.of(connection))
                    }
                case .main:
                    if let main = app.main {
                        WatchPrintersView(main: main).id(ObjectIdentifier(main))
                    }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    store.send(.enterForeground)
                } else if phase == .background {
                    store.send(.enterBackground)
                }
            }
        }
    }

    struct WatchConnectionView: View {
        let store: ConnectionStore

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.medium) {
                    Text(L("Connect on your iPhone")).role(.heading)
                    Text(L("Open Layerbay on your iPhone and connect to the server. The watch gets the connection."))
                        .role(.small, .muted)
                    if let error = store.state.error {
                        Banner(text: error.message, tone: .danger)
                    }
                    PillButton(title: L("Try the demo"), kind: .normal) { store.send(.startDemo) }
                }
            }
        }
    }

    struct WatchPrintersView: View {
        let main: MainModel
        let store: PrinterListStore
        let mainStore: MainStore

        init(main: MainModel) {
            self.main = main
            store = Store.of(main.printers)
            mainStore = Store.of(main)
        }

        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(spacing: Space.small) {
                        if mainStore.state.isStale {
                            StatusLabel(word: L("Old data"), tone: .warning, role: .small)
                        }
                        if !store.state.hasLoaded {
                            if let error = store.state.error {
                                Text(error.message).role(.small, .muted)
                                PillButton(title: L("Try again"), kind: .normal) { store.send(.refresh) }
                            } else {
                                ProgressView()
                            }
                        } else if store.state.printers.isEmpty {
                            Text(L("No printers")).role(.heading)
                        }
                        ForEach(store.state.printers) { printer in
                            Button { store.send(.openPrinter(printer.id)) } label: { row(printer) }
                                .buttonStyle(.plain)
                        }
                        if mainStore.state.isDemo {
                            PillButton(title: L("End the demo"), kind: .normal) {
                                Store.of(main.settings).send(.signOut)
                            }
                        }
                    }
                }
                .navigationTitle(L("Printers"))
                .navigationDestination(isPresented: Binding(
                    get: { store.state.opened != nil }, set: { if !$0 { store.send(.closePrinter) } },
                )) {
                    if let detail = main.printers.detail {
                        WatchPrinterView(main: main, store: Store.of(detail))
                    }
                }
            }
        }

        func row(_ printer: PrinterSnapshot) -> some View {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(printer.printer.name).role(.label).lineLimit(1)
                    StatusLabel(printer.status, role: .small)
                }
                Spacer(minLength: Space.tiny)
                if printer.status.phase.hasPrint {
                    Text(printer.status.progressText ?? "")
                        .role(.label, ink: .ink(filament: printer.status.activeColor, in: .dark)).steadyDigits()
                }
            }
            .padding(Space.medium)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
            .accessibilityElement(children: .combine)
        }
    }

    struct WatchPrinterView: View {
        let main: MainModel
        let store: PrinterDetailStore

        var alarm: WatchVerdict? {
            let watch = Store.of(main.watch).state
            return watch.hasAlarm(state.snapshot.id) ? watch.verdict(state.snapshot.id) : nil
        }

        var state: PrinterDetailState {
            store.state
        }

        var status: PrinterStatus {
            state.status
        }

        var body: some View {
            ScrollView {
                VStack(spacing: Space.small) {
                    StatusLabel(status, role: .small)
                    if let alarm {
                        Text(alarm.word).role(.small, alarm.tone.color).multilineTextAlignment(.center)
                    }
                    if let problem = status.mainProblem {
                        Text(status.line(for: problem)).role(.small, status.tone.color).multilineTextAlignment(.center)
                    }
                    if status.phase.hasPrint {
                        HStack(spacing: Space.medium) {
                            PrintPicture(
                                .cover(printer: state.snapshot.id, job: status.jobName ?? ""), images: main.images,
                                part: status.progressPart, size: 72, isLive: status.phase == .printing,
                            )
                            Text(status.progressText ?? "")
                                .role(.screen, ink: .ink(filament: status.activeColor, in: .dark))
                                .rollingDigits(status.progressText)
                                .minimumScaleFactor(0.6).lineLimit(1)
                        }
                        if status.phase == .printing, let minutes = status.remainingMinutes {
                            Text(L("%1 left", Words.duration(minutes: minutes))).role(.label).rollingDigits(minutes)
                            Text(status.endText() ?? "").role(.small, .muted)
                        }
                    }
                    if let error = state.error {
                        Text(error.message).role(.small, .danger)
                    }
                    if status.needsClearPlate {
                        PillButton(title: L("The plate is clear"), isBusy: state.command == .clearPlate) {
                            store.send(.clearPlate)
                        }
                    }
                    if status.phase.hasPrint {
                        NavigationLink(L("Controls")) { WatchControlsView(store: store) }
                    }
                }
            }
            .background {
                if status.phase.hasPrint {
                    FilamentGlow(color: Color(filament: status.activeColor), isActive: status.phase == .printing)
                        .scaleEffect(0.5)
                }
            }
            .sensoryFeedback(.success, trigger: status.phase) { $1 == .finished }
            .sensoryFeedback(.success, trigger: state.successes)
            .navigationTitle(state.snapshot.printer.name)
        }
    }

    struct WatchControlsView: View {
        let store: PrinterDetailStore

        var state: PrinterDetailState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(spacing: Space.medium) {
                    if state.status.phase == .paused {
                        PillButton(title: L("Resume"), icon: .play, isBusy: state.command == .resume) {
                            store.send(.resume)
                        }
                        .disabled(!state.canSend(.resume))
                    } else {
                        PillButton(title: L("Pause"), icon: .pause, isBusy: state.command == .pause) {
                            store.send(.pause)
                        }
                        .disabled(!state.canSend(.pause))
                    }
                    PillButton(title: L("Stop"), icon: .stop, kind: .danger, isBusy: state.command == .stop) {
                        store.send(.requestStop)
                    }
                    .disabled(!state.canSend(.stop))
                    if let isLightOn = state.status.isLightOn {
                        PillButton(title: isLightOn ? L("Light off") : L("Light on"), icon: .light, kind: .normal) {
                            store.send(.setLight(!isLightOn))
                        }
                    }
                }
            }
            .navigationTitle(state.snapshot.printer.name)
            .confirmationDialog(
                L("Stop this print?"), isPresented: Binding(
                    get: { state.confirmsStop }, set: { if !$0 { store.send(.cancelStop) } },
                ), titleVisibility: .visible,
            ) {
                Button(L("Stop the print"), role: .destructive) { store.send(.confirmStop) }
                Button(L("Continue printing"), role: .cancel) { store.send(.cancelStop) }
            }
        }
    }
#endif
