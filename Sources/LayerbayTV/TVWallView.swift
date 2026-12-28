#if os(tvOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    struct TVWallView: View {
        enum Place: Hashable {
            case settings, again, printer(Int)
        }

        let main: MainModel
        let mainStore: MainStore
        let store: PrinterListStore
        let importStore: ImportStore
        @FocusState private var focus: Place?

        init(main: MainModel) {
            importStore = Store.of(main.importer)
            self.main = main
            mainStore = Store.of(main)
            store = Store.of(main.printers)
        }

        var printers: [PrinterSnapshot] {
            store.state.printers
        }

        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(spacing: Space.section) {
                        header
                        if mainStore.state.isStale, !printers.isEmpty {
                            TVNote(text: L("The server does not answer. This data is old."))
                        }
                        Group {
                            if printers.isEmpty {
                                empty
                            } else {
                                wall
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: hasShelf ? nil : TVSize.wallHeight)
                        if hasShelf {
                            SavedShelf(items: importStore.state.recent, images: main.images)
                                .padding(.top, Space.large)
                        }
                    }
                    .frame(maxWidth: TVSize.page)
                }
                .scrollClipDisabled()
                .tvPage()
                .defaultFocus($focus, start)
                // The printers come after the page, and the focus must not stay on the settings.
                .onChange(of: printers.isEmpty) { focus = start }
                .task { importStore.send(.loadRecent) }
                .navigationDestination(isPresented: Binding(
                    get: { store.state.opened != nil }, set: { if !$0 { store.send(.closePrinter) } },
                )) {
                    if let detail = main.printers.detail {
                        TVPrinterView(main: main, store: Store.of(detail))
                    }
                }
                .fullScreenCover(isPresented: Binding(
                    get: { mainStore.state.isSettingsOpen }, set: { if !$0 { mainStore.send(.closeSettings) } },
                )) {
                    TVSettingsView(store: Store.of(main.settings), main: mainStore)
                }
            }
        }

        var hasShelf: Bool {
            !printers.isEmpty && !importStore.state.recent.isEmpty
        }

        var start: Place {
            printers.first.map { .printer($0.id) } ?? .settings
        }

        var header: some View {
            HStack(spacing: Space.section) {
                Text(mainStore.state.isDemo ? L("Demo") : mainStore.state.serverName).tv(.value).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                TimelineView(.everyMinute) { context in
                    Text(Words.time(context.date)).tv(.value).monospacedDigit()
                }
                TVButton(title: L("Settings"), icon: .gear, isWide: false) { mainStore.send(.openSettings) }
                    .focused($focus, equals: .settings)
            }
            .focusSection()
        }

        @ViewBuilder var empty: some View {
            if let error = store.state.error, !store.state.hasLoaded {
                VStack(spacing: TVSize.gap) {
                    TVEmpty(icon: .server, title: L("No connection"), text: error.message)
                    TVButton(title: L("Try again"), isWide: false) { store.send(.refresh) }
                        .focused($focus, equals: .again)
                }
                .focusSection()
                .onAppear { focus = .again }
            } else if store.state.hasLoaded {
                TVEmpty(
                    icon: .printers, title: L("No printers"),
                    text: L("Add a printer in Bambuddy. It then appears here."),
                )
            } else {
                ProgressView()
            }
        }

        @ViewBuilder var wall: some View {
            let gap = TVSize.gap
            switch printers.count {
            case 1: tile(printers[0], width: TVSize.wallHeight * TVSize.ratio)
            case 3:
                // Two small pictures with their gap are as high as the large one.
                let small = (TVSize.page - gap - gap * TVSize.ratio) / 3
                HStack(alignment: .top, spacing: gap) {
                    tile(printers[0], width: TVSize.page - gap - small)
                    VStack(spacing: gap) {
                        tile(printers[1], width: small)
                        tile(printers[2], width: small)
                    }
                    .focusSection()
                }
            default:
                let columns = printers.count > 4 ? 3 : 2
                let width = printers.count == 4
                    ? (TVSize.wallHeight - gap) / 2 * TVSize.ratio
                    : (TVSize.page - gap * Double(columns - 1)) / Double(columns)
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(width), spacing: gap), count: columns), spacing: gap,
                ) {
                    ForEach(printers) { tile($0, width: width) }
                }
            }
        }

        func tile(_ printer: PrinterSnapshot, width: Double) -> some View {
            Button { store.send(.openPrinter(printer.id)) } label: {
                TVTile(main: main, printer: printer, isLarge: width > TVSize.form)
                    .frame(width: width, height: width / TVSize.ratio)
            }
            .buttonStyle(FocusButtonStyle(radius: Radius.card))
            .focused($focus, equals: .printer(printer.id))
        }
    }

    /// One camera with the state of its printer.
    struct TVTile: View {
        let main: MainModel
        let printer: PrinterSnapshot
        let isLarge: Bool

        var body: some View {
            CameraView(main.camera(for: printer.id), printer: printer, isStream: false)
                .overlay(alignment: .bottom) { TVRibbon(printer: printer, isLarge: isLarge) }
                .clipShape(RoundedRectangle(cornerRadius: Radius.card))
                .shadow(
                    color: Color(filament: printer.status.activeColor)
                        .opacity(printer.status.phase.hasPrint ? 0.35 : 0),
                    radius: TVSize.gap,
                )
                .accessibilityElement(children: .combine)
        }
    }

    /// The name, the state and the progress below a camera. A small camera has two lines.
    /// The numbers keep their full width, so a long name becomes shorter.
    struct TVRibbon: View {
        let printer: PrinterSnapshot
        let isLarge: Bool
        var margin = Space.huge

        var status: PrinterStatus {
            printer.status
        }

        var body: some View {
            VStack(spacing: 0) {
                Group {
                    if isLarge {
                        HStack(alignment: .firstTextBaseline, spacing: Space.large) {
                            name(.value)
                            TVStatus(status: status)
                            Spacer(minLength: Space.regular)
                            time
                            progress(.value)
                        }
                    } else {
                        VStack(spacing: Space.tiny) {
                            HStack(alignment: .firstTextBaseline) {
                                name(.label)
                                Spacer(minLength: Space.regular)
                                progress(.label)
                            }
                            HStack(alignment: .firstTextBaseline) {
                                TVStatus(status: status, text: .note)
                                Spacer(minLength: Space.regular)
                                time
                            }
                        }
                    }
                }
                .padding(.horizontal, margin)
                .padding(.vertical, Space.medium)
                TVProgress(status: status).frame(height: Space.small)
            }
            .background(Color.app(.base).opacity(0.94))
        }

        func name(_ text: TVText) -> some View {
            Text(printer.printer.name).tv(text).lineLimit(1).layoutPriority(1)
        }

        @ViewBuilder var time: some View {
            if status.phase == .printing, let minutes = status.remainingMinutes {
                Text(Words.duration(minutes: minutes)).tv(isLarge ? .body : .note, .muted).lineLimit(1)
                    .rollingDigits(minutes).fixedSize()
            }
        }

        @ViewBuilder func progress(_ text: TVText) -> some View {
            if status.phase.hasPrint {
                Text(status.progressText ?? "").tv(text, ink: .ink(filament: status.activeColor, in: .dark))
                    .rollingDigits(status.progressText).fixedSize()
            }
        }
    }

    /// The models that came from MakerWorld. The TV only shows them: a phone or a Mac makes the imports.
    struct SavedShelf: View {
        let items: [RecentImport]
        let images: ImageLibrary

        var body: some View {
            VStack(alignment: .leading, spacing: Space.large) {
                Text(L("Saved from MakerWorld")).tv(.heading).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: TVSize.gap) {
                        ForEach(items) { item in
                            SavedModel(item: item, images: images).focusable()
                        }
                    }
                }
                .scrollClipDisabled()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusSection()
        }
    }

    struct SavedModel: View {
        let item: RecentImport
        let images: ImageLibrary
        @Environment(\.isFocused) var isFocused

        var body: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                PrintPicture(.file(item.id), images: images, size: TVSize.shelf)
                    .background(Color.app(.base))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.large)
                            .stroke(Color.white, lineWidth: isFocused ? TVSize.focusLine : 0)
                    }
                Text(item.name).tv(.note, isFocused ? .text : .muted).lineLimit(2)
                    .frame(width: TVSize.shelf, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }
    }
#endif
