#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct PrinterListView: View {
        let main: MainModel
        /// The layout before the first measurement.
        let startsWide: Bool
        let store: PrinterListStore
        let mainStore: MainStore
        let trayStore: VirtualPrinterStore
        let watchStore: WatchStore
        #if os(Android)
            let zoom = ZoomSpace()
        #else
            @Namespace var zoom
        #endif

        init(main: MainModel, isWide: Bool) {
            self.main = main
            startsWide = isWide
            store = Store.of(main.printers)
            mainStore = Store.of(main)
            trayStore = Store.of(main.virtualPrinters)
            watchStore = Store.of(main.watch)
        }

        #if !os(Android)
            @Environment(\.dynamicTypeSize) var textSize
        #endif

        @State var shape: WindowShape?
        @State var places = ScrollPlaces()

        var isWide: Bool {
            shape?.isWide ?? startsWide
        }

        /// The phone is open and has one printer. A list of one printer helps nobody.
        var showsOnePrinter: Bool {
            shape?.sides != nil && store.state.printers.count == 1 && trayStore.state.content.printers.isEmpty
        }

        /// Large text needs one column.
        var isLargeText: Bool {
            #if os(Android)
                AndroidText.isLarge
            #else
                textSize.isAccessibilitySize
            #endif
        }

        var body: some View {
            content
                .readsWindow { shape = $0 }
                .onChange(of: store.state.opened) { places.offsets["printer"] = nil }
            #if os(iOS) || os(macOS)
                // The panels are not a part of the page: a fold makes the page again and would close them.
                .background {
                    if let detail = main.printers.detail {
                        Color.clear.modifier(PrinterDialogs(main: main, detail: detail)).id(detail.state.snapshot.id)
                    }
                }
            #endif
        }

        /// One stack for each width, so a fold does not make the navigation again.
        var content: some View {
            NavigationStack(path: Binding(
                get: { isWide ? [] : store.state.chosen.map { [$0] } ?? [] },
                set: { if $0.isEmpty, !isWide, !store.state.isPreselected { store.send(.closePrinter) } },
            )) {
                Group {
                    if !isWide {
                        list
                    } else if showsOnePrinter {
                        page
                    } else {
                        ListAndDetail { list } second: { detail }
                    }
                }
                .section(.printers, mainStore)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button { main.setup.send(.open) } label: { Icon.plus.bar }
                            .accessibilityLabel(Text(L("Add a printer")))
                    }
                }
                .navigationDestination(for: Int.self) { id in page.zoomTarget(id, in: zoom) }
            }
            .task(id: isWide && !store.state.printers.isEmpty) {
                // A wide screen always shows a printer next to the list.
                if isWide, store.state.opened == nil, let first = store.state.printers.first {
                    store.send(.showPrinter(first.id))
                }
            }
        }

        func alarm(_ printer: Int) -> WatchVerdict? {
            watchStore.state.hasAlarm(printer) ? watchStore.state.verdict(printer) : nil
        }

        /// The printer without the list. Next to the list, the title is the name of the section.
        var page: some View {
            detail.navigationTitle(store.state.printers.first { $0.id == store.state.opened }?.printer.name ?? "")
        }

        @ViewBuilder var detail: some View {
            if let detail = main.printers.detail {
                PrinterDetailView(main: main, detail: detail, places: places).id(detail.state.snapshot.id)
            } else {
                Color.app(.base)
            }
        }

        var list: some View {
            ScrollView {
                LazyVStack(spacing: Space.regular) {
                    ConnectionNotes(store: mainStore)
                    if !store.state.hasLoaded {
                        if let error = store.state.error {
                            EmptyNote(
                                icon: .server, title: L("No connection"), text: error.message, button: L("Try again"),
                            ) { store.send(.refresh) }
                        } else {
                            ProgressView().padding(Space.section)
                        }
                    } else if store.state.printers.isEmpty {
                        SetupMessage(
                            title: L("No printers"),
                            text: L("Add the first printer. Then you see here what it prints and when it is ready."),
                        ) { PrinterArt(sign: .none, isEmpty: true) }
                            .padding(.top, Space.section)
                        PillButton(title: L("Add a printer"), icon: .plus) { main.setup.send(.open) }
                            .frame(maxWidth: 320)
                    }
                    // A list with much space has two columns.
                    cellGrid(
                        store.state.printers, minimum: isLargeText ? 600 : 280, spacing: Space.regular,
                    ) { printer in
                        Button { store.send(.openPrinter(printer.id)) } label: {
                            if printer.status.phase.hasPrint, !isWide || shape?.sides != nil {
                                PrinterCard(main: main, printer: printer, alarm: alarm(printer.id))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: Radius.card)
                                            .selectionStroke(isWide && store.state.opened == printer.id)
                                    }
                                    .zoomSource(printer.id, in: zoom)
                            } else {
                                PrinterRow(
                                    printer: printer, alarm: alarm(printer.id),
                                    isSelected: isWide && store.state.opened == printer.id,
                                )
                                .zoomSource(printer.id, in: zoom)
                            }
                        }
                        .pressable()
                        #if os(iOS) || os(macOS)
                            .shows(.printer(printer.id))
                        #endif
                    }
                    if !trayStore.state.content.printers.isEmpty {
                        VirtualPrinterList(store: trayStore, images: main.images)
                    }
                }
                .column()
                .animation(.smooth(duration: Motion.roll), value: store.state.printers.map(\.id))
            }
            .keepsScroll("list", in: places)
            .refreshable { store.send(.refresh) }
            .sheet(isPresented: Binding(
                get: { trayStore.state.opened != nil }, set: { if !$0 { trayStore.send(.close) } },
            )) {
                VirtualPrinterView(store: trayStore, images: main.images)
            }
        }
    }

    /// A printer with a print: the camera is the largest part.
    struct PrinterCard: View {
        let main: MainModel
        let printer: PrinterSnapshot
        let alarm: WatchVerdict?
        @Environment(\.colorScheme) var scheme

        var status: PrinterStatus {
            printer.status
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                CameraView(main.camera(for: printer.id), printer: printer, isStream: false)
                VStack(alignment: .leading, spacing: Space.medium) {
                    AdaptiveRow(spacing: Space.small) {
                        VStack(alignment: .leading, spacing: Space.hair) {
                            Text(printer.printer.name).role(.heading).lines(1)
                            Text(status.jobName ?? "").role(.detail, .muted).lines(1)
                        }
                        Spacer(minLength: Space.small)
                        HStack(spacing: Space.small) {
                            StatusLabel(status)
                            IconView(.chevron).role(.small, .muted)
                        }
                    }
                    if let alarm {
                        WatchLine(alarm)
                    }
                    if let problem = status.mainProblem {
                        Text(status.line(for: problem)).role(.detail, status.tone.color)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    AdaptiveRow(spacing: Space.medium) {
                        PrintPicture(
                            .cover(printer: printer.id, job: status.jobName ?? ""), images: main.images,
                            part: status.progressPart, size: 56, isLive: status.phase == .printing,
                        )
                        Text(status.progressText ?? "")
                            .role(.value, ink: .ink(filament: status.activeColor, in: scheme))
                            .rollingDigits(status.progressText)
                            .fixedSize()
                        Spacer(minLength: Space.small)
                        if status.phase == .printing, let minutes = status.remainingMinutes {
                            VStack(alignment: .trailing, spacing: Space.hair) {
                                Text(Words.duration(minutes: minutes)).role(.value).rollingDigits(minutes)
                                Text(status.endText() ?? "").role(.detail, .muted)
                            }
                            .fixedSize()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.regular)
            }
            .background(Color.app(.base))
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            // The light of the print falls on the page.
            .shadow(color: Color(filament: status.activeColor).opacity(0.3), radius: 12, y: 12)
            .spokenAsOne()
        }
    }

    /// A printer without a print, or a printer in the narrow list of a wide screen.
    struct PrinterRow: View {
        let printer: PrinterSnapshot
        let alarm: WatchVerdict?
        let isSelected: Bool

        var status: PrinterStatus {
            printer.status
        }

        var body: some View {
            HStack(spacing: Space.regular) {
                Image(printer.printer.isOpenFrame ? "PrinterOpen" : "PrinterClosed", bundle: .module)
                    .resizable().scaledToFit().frame(width: 76, height: 72)
                    .opacity(status.phase == .offline ? 0.45 : 1)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(printer.printer.name).role(.heading).lines(1)
                    StatusLabel(status)
                    if let alarm {
                        WatchLine(alarm)
                    } else {
                        Text(detail).role(.detail, .muted).lines(2).multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                IconView(.chevron).role(.small, .muted)
            }
            .card()
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card)
                    .selectionStroke(isSelected)
            }
            .spokenAsOne()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }

        var detail: String {
            if let problem = status.mainProblem {
                return status.line(for: problem)
            }
            if status.phase.hasPrint {
                return Words.list(status.jobName, status.progressText)
            }
            return printer.printer.model ?? ""
        }
    }

    extension Printer {
        /// The A1 family has no walls.
        var isOpenFrame: Bool {
            (model ?? "").uppercased().hasPrefix("A")
        }
    }
#endif
