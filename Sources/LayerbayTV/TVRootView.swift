#if os(tvOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// The TV shows the cameras of all printers on one wall. The remote opens a printer.
    public struct TVRootView: View {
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
                    Color.app(.base)
                case .connection:
                    if let connection = app.connection {
                        ConnectionView(store: Store.of(connection))
                    }
                case .main:
                    if let main = app.main {
                        WallView(main: main).id(ObjectIdentifier(main))
                    }
                }
            }
            .preferredColorScheme(.dark)
            .language(store.state.language)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    store.send(.enterForeground)
                } else if phase == .background {
                    store.send(.enterBackground)
                }
            }
        }
    }

    /// The models that came from MakerWorld. The TV only shows them: a phone or a Mac makes the imports.
    struct SavedShelf: View {
        let items: [RecentImport]
        let images: ImageLibrary

        var body: some View {
            VStack(alignment: .leading, spacing: Space.large) {
                Text(L("Saved from MakerWorld")).role(.heading).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: Space.section) {
                        ForEach(items) { item in
                            VStack(alignment: .leading, spacing: Space.small) {
                                PrintPicture(.file(item.id), images: images, size: 220)
                                    .background(Color.app(.group))
                                    .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                                Text(item.name).role(.detail).lineLimit(2).frame(width: 220, alignment: .leading)
                            }
                            .focusable()
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }

    struct WallView: View {
        let main: MainModel
        let mainStore: MainStore
        let store: PrinterListStore
        let importStore: ImportStore

        init(main: MainModel) {
            importStore = Store.of(main.importer)
            self.main = main
            mainStore = Store.of(main)
            store = Store.of(main.printers)
        }

        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.section) {
                        header
                        if mainStore.state.isStale {
                            Banner(text: L("The server does not answer. This data is old."))
                        }
                        if store.state.printers.isEmpty {
                            if let error = store.state.error, !store.state.hasLoaded {
                                EmptyNote(
                                    icon: .server,
                                    title: L("No connection"),
                                    text: error.message,
                                    button: L("Try again"),
                                ) {
                                    store.send(.refresh)
                                }
                            } else if store.state.hasLoaded {
                                EmptyNote(
                                    icon: .printers, title: L("No printers"),
                                    text: L("Add a printer in Bambuddy. It then appears here."),
                                )
                            } else {
                                ProgressView().frame(maxWidth: .infinity)
                            }
                        }
                        LazyVGrid(columns: columns, spacing: Space.section) {
                            ForEach(store.state.printers) { printer in
                                Button { store.send(.openPrinter(printer.id)) } label: {
                                    WallTile(main: main, printer: printer)
                                }
                                .buttonStyle(FocusButtonStyle(radius: Radius.card))
                            }
                        }
                        if !importStore.state.recent.isEmpty {
                            SavedShelf(items: importStore.state.recent, images: main.images)
                        }
                    }
                    .frame(maxWidth: wallWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.large)
                }
                .scrollClipDisabled()
                .task { importStore.send(.loadRecent) }
                .navigationDestination(isPresented: Binding(
                    get: { store.state.opened != nil }, set: { if !$0 { store.send(.closePrinter) } },
                )) {
                    if let detail = main.printers.detail {
                        TVPrinterView(main: main, store: Store.of(detail))
                    }
                }
                .sheet(isPresented: Binding(
                    get: { mainStore.state.isSettingsOpen }, set: { if !$0 { mainStore.send(.closeSettings) } },
                )) {
                    SettingsView(store: Store.of(main.settings)) { mainStore.send(.closeSettings) }
                }
            }
        }

        /// One printer fills the wall. More printers share it.
        var columns: [GridItem] {
            Array(
                repeating: GridItem(.flexible(), spacing: Space.section),
                count: count > 4 ? 3 : count > 1 ? 2 : 1,
            )
        }

        var count: Int {
            store.state.printers.count
        }

        /// The width that shows two rows of 16:9 pictures without a scroll.
        var wallWidth: Double {
            count == 2 || count > 4 ? 1760 : 1440
        }

        var header: some View {
            HStack(spacing: Space.section) {
                Text(mainStore.state.isDemo ? L("Demo") : mainStore.state.serverName).role(.heading)
                Spacer()
                TimelineView(.everyMinute) { context in
                    Text(Words.time(context.date)).role(.heading).steadyDigits()
                }
                PillButton(title: L("Settings"), icon: .gear, kind: .normal) { mainStore.send(.openSettings) }
                    .frame(width: 320)
            }
        }
    }

    struct WallTile: View {
        let main: MainModel
        let printer: PrinterSnapshot

        var body: some View {
            CameraView(main.camera(for: printer.id), printer: printer, isStream: false)
                .overlay(alignment: .bottom) { StatusRibbon(printer: printer) }
                .clipShape(RoundedRectangle(cornerRadius: Radius.card))
                .shadow(
                    color: Color(filament: printer.status.activeColor)
                        .opacity(printer.status.phase.hasPrint ? 0.35 : 0),
                    radius: 40,
                )
                .accessibilityElement(children: .combine)
        }
    }

    /// The name, the status and the progress on one line under the camera image.
    struct StatusRibbon: View {
        let printer: PrinterSnapshot

        var status: PrinterStatus {
            printer.status
        }

        var body: some View {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Space.regular) {
                    Text(printer.printer.name).role(.heading).lineLimit(1).layoutPriority(1)
                    StatusLabel(status)
                    Spacer(minLength: Space.small)
                    if status.phase.hasPrint {
                        if status.phase == .printing, let minutes = status.remainingMinutes {
                            Text(Words.duration(minutes: minutes)).role(.body, .muted).rollingDigits(minutes)
                        }
                        Text(status.progressText ?? "")
                            .role(.heading, ink: .ink(filament: status.activeColor, in: .dark))
                            .rollingDigits(status.progressText)
                    }
                }
                .padding(.horizontal, Space.large)
                .padding(.vertical, Space.regular)
                GeometryReader { box in
                    Rectangle().fill(Color.ink(filament: status.activeColor, in: .dark))
                        .frame(width: box.size.width * (status.phase.hasPrint ? status.progressPart ?? 0 : 0))
                        .animation(.easeOut(duration: Motion.grow), value: status.progressPart)
                }
                .frame(height: Space.tiny)
                .accessibilityHidden(true)
            }
            .background(Color.app(.base).opacity(0.94))
        }
    }

    struct TVPrinterView: View {
        let main: MainModel
        let store: PrinterDetailStore

        var alarm: WatchVerdict? {
            let watch = Store.of(main.watch).state
            return watch.hasAlarm(state.snapshot.id) ? watch.verdict(state.snapshot.id) : nil
        }

        var state: PrinterDetailState {
            store.state
        }

        var body: some View {
            VStack(spacing: Space.section) {
                CameraView(main.camera(for: state.snapshot.id), printer: state.snapshot, isStream: true)
                    .overlay(alignment: .bottom) { StatusRibbon(printer: state.snapshot) }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card))
                if let error = state.error {
                    Banner(text: error.message, tone: .danger)
                } else if let alarm {
                    Banner(text: alarm.word, tone: alarm.tone)
                } else if let problem = state.status.mainProblem {
                    Banner(text: state.status.line(for: problem), tone: state.status.tone)
                }
                HStack(spacing: Space.section) {
                    if state.canSend(.resume) {
                        PillButton(title: L("Resume"), icon: .play) { store.send(.resume) }
                    } else if state.canSend(.pause) {
                        PillButton(title: L("Pause"), icon: .pause) { store.send(.pause) }
                    }
                    if state.canSend(.stop) {
                        PillButton(title: L("Stop"), icon: .stop, kind: .danger) { store.send(.requestStop) }
                    }
                    if let isLightOn = state.status.isLightOn, state.status.phase != .offline {
                        PillButton(title: isLightOn ? L("Light off") : L("Light on"), icon: .light, kind: .normal) {
                            store.send(.setLight(!isLightOn))
                        }
                    }
                }
                .frame(maxWidth: 1100)
                .focusSection()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if state.status.phase.hasPrint {
                    FilamentGlow(
                        color: Color(filament: state.status.activeColor),
                        isActive: state.status.phase == .printing,
                    )
                    .scaleEffect(3.4)
                }
            }
            .background(Color.app(.base).ignoresSafeArea())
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
        }
    }
#endif
