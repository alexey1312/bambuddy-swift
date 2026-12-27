#if os(macOS)
    import AppKit
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The item in the menu bar: the icon, and the percent of the print that ends first.
    public struct MenuBarLabel: View {
        let app: AppModel
        let store: AppStore

        public init(_ app: AppModel) {
            self.app = app
            store = Store.of(app)
        }

        var headline: MenuBarState.Headline {
            guard case .main = store.state.route, let main = app.main else { return .problem }
            return Store.of(main.menuBar).state.headline
        }

        public var body: some View {
            switch headline {
            case .calm:
                Image(nsImage: MenuBarIcon.plain).accessibilityLabel(Text(Product.name))
            case let .print(percent):
                HStack {
                    Image(nsImage: MenuBarIcon.plain).accessibilityHidden(true)
                    Text(verbatim: "\(percent)%")
                }
            case .problem:
                Image(nsImage: MenuBarIcon.marked)
                    .accessibilityLabel(Text(L("%1 needs your attention", Product.name)))
            }
        }
    }

    /// The menu bar uses only the shape of a picture.
    @MainActor
    enum MenuBarIcon {
        static let plain = draw(isMarked: false)
        /// A point with a gap around it: a shape is clear without a color.
        static let marked = draw(isMarked: true)

        private static func draw(isMarked: Bool) -> NSImage {
            let picture = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { area in
                Bundle.module.image(forResource: "icon_layers")?
                    .draw(in: area, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                guard isMarked, let context = NSGraphicsContext.current else { return true }
                context.compositingOperation = .clear
                NSBezierPath(ovalIn: NSRect(x: 9, y: 0, width: 9, height: 9)).fill()
                context.compositingOperation = .sourceOver
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: 11, y: 1, width: 6, height: 6)).fill()
                return true
            }
            picture.isTemplate = true
            return picture
        }
    }

    /// The panel below the item.
    public struct MenuBarPanel: View {
        static let width = 320.0
        static let longest = 420.0

        let app: AppModel
        let store: AppStore
        let onOpen: () -> Void

        public init(_ app: AppModel, onOpen: @escaping () -> Void) {
            self.app = app
            self.onOpen = onOpen
            store = Store.of(app)
        }

        public var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                if case .main = store.state.route, let main = app.main {
                    MenuBarPrinters(store: Store.of(main.menuBar)) { printer in
                        store.send(.openPrinter(printer))
                        onOpen()
                    }
                } else {
                    VStack(alignment: .leading, spacing: Space.medium) {
                        Text(L("No server is connected.")).role(.label)
                        Button(L("Sign in"), action: onOpen)
                    }
                    .padding(Space.regular)
                }
                Divider()
                HStack {
                    Button(L("Open %1", Product.name), action: onOpen)
                    Spacer()
                    Button(L("Quit")) { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
                }
                .buttonStyle(.borderless)
                .padding(Space.medium)
            }
            .frame(width: Self.width)
            .tint(Color.app(.accent))
            .language(store.state.language)
        }
    }

    struct MenuBarPrinters: View {
        let store: Store<MenuBarState, MenuBarAction, MenuBarMessage>
        let onOpen: (Int) -> Void

        var state: MenuBarState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                if state.isStale || !state.hasLoaded {
                    note
                }
                if let error = state.error {
                    Text(error.message).role(.small, .danger).padding(Space.medium)
                }
                if state.hasLoaded, state.printers.isEmpty {
                    Text(L("No printers")).role(.label, .muted).padding(Space.regular)
                }
                ViewThatFits(in: .vertical) {
                    rows
                    ScrollView { rows }
                }
                .frame(maxHeight: MenuBarPanel.longest)
            }
        }

        @ViewBuilder var note: some View {
            if state.isStale {
                HStack(alignment: .firstTextBaseline) {
                    Text(Words.list(
                        L("The server does not answer."), state.lastUpdate.map { L("Last update: %1", Words.time($0)) },
                    ))
                    .role(.small, .warning)
                    Spacer(minLength: Space.small)
                    Button(L("Try again")) { store.send(.refresh) }
                }
                .padding(Space.medium)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(Space.regular)
            }
        }

        var rows: some View {
            VStack(spacing: 0) {
                ForEach(state.printers) { snapshot in
                    MenuBarRow(snapshot: snapshot, button: state.button(for: snapshot.status), isBusy: state.busy) {
                        onOpen(snapshot.id)
                    } onCommand: {
                        store.send($0)
                    }
                }
            }
            .padding(.vertical, Space.small)
        }
    }

    struct MenuBarRow: View {
        let snapshot: PrinterSnapshot
        let button: MenuBarState.Button?
        /// The printer with a command that has no answer yet.
        let isBusy: Int?
        let onOpen: () -> Void
        let onCommand: (MenuBarAction) -> Void

        var status: PrinterStatus {
            snapshot.status
        }

        var detail: String {
            if let problem = status.mainProblem {
                return problem.message
            }
            return Words.list(status.word, status.phase.hasPrint ? status.progressText : nil, status.endText())
        }

        var body: some View {
            HStack(spacing: Space.small) {
                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        Text(snapshot.printer.name).role(.label).lines(1)
                        Text(detail).role(.small, status.needsUser ? status.tone.color : .muted).lines(2).steadyDigits()
                        if status.phase.hasPrint, let part = status.progressPart {
                            ProgressView(value: part).tint(Color.app(.accent)).accessibilityHidden(true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                command
            }
            .padding(.horizontal, Space.medium)
            .padding(.vertical, Space.small)
        }

        @ViewBuilder var command: some View {
            if isBusy == snapshot.id {
                ProgressView().controlSize(.small)
            } else {
                switch button {
                case .pause: Button(L("Pause")) { onCommand(.pause(snapshot.id)) }.disabled(isBusy != nil)
                case .resume: Button(L("Resume")) { onCommand(.resume(snapshot.id)) }.disabled(isBusy != nil)
                case .open: Button(L("Open"), action: onOpen)
                case nil: EmptyView()
                }
            }
        }
    }
#endif
