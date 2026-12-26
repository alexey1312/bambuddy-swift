#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// Adds a printer to the server: search, form, check, result.
    ///
    /// The bar and the main action stay in their places. Only the part between them scrolls.
    struct PrinterSetupView: View {
        let store: PrinterSetupStore
        let account: AccountStore
        let server: String
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        init(_ model: PrinterSetupModel) {
            store = Store.of(model)
            account = Store.of(model.account)
            server = model.serverName
        }

        var state: PrinterSetupState {
            store.state
        }

        var body: some View {
            VStack(spacing: 0) {
                bar
                FieldScroll(field: SetupForm.codeField) { showCode in
                    VStack(alignment: .leading, spacing: Space.large) {
                        if let error = state.error {
                            Banner(text: error.message, tone: .danger)
                        }
                        content(showCode)
                    }
                    .padding(.horizontal, Space.huge)
                    .padding(.vertical, Space.small)
                    .readable(480)
                }
                VStack(spacing: Space.small) { actions }
                    .padding(.horizontal, Space.huge)
                    .padding(.vertical, Space.medium)
                    .readable(480)
            }
            .animation(reduceMotion ? nil : .smooth(duration: Motion.roll), value: state.page)
            .animation(reduceMotion ? nil : .smooth(duration: Motion.roll), value: state.found)
            .background(Color.app(.base))
            #if !os(Android)
                .onChange(of: announcement) { _, text in
                    if !text.isEmpty {
                        AccessibilityNotification.Announcement(text).post()
                    }
                }
            #endif
            #if os(macOS)
            .frame(width: 440, height: 680)
            #endif
            .presentationDetents([.large])
            // A swipe must not remove what the person wrote.
            .interactiveDismissDisabled(state.step == .form)
        }

        /// What a screen reader says when a step changes without a touch.
        var announcement: String {
            switch state.page {
            case .checking where state.isCreating: L("The server adds the printer")
            case .checking: L("The server checks the printer")
            case .added: L("The printer is added")
            case .problem, .form: state.problem?.message ?? ""
            default: ""
            }
        }

        @ViewBuilder func content(_ showCode: @escaping () -> Void) -> some View {
            switch state.page {
            case .closed: EmptyView()
            case .preparing: preparing
            case .signIn: AccountForm(store: account, server: server)
            case .noRight: noRight
            case .search: search
            case .nothing: nothing
            case .form: SetupForm(store: store, onCodeFocus: showCode)
            case .checking: SetupCheck(state: state)
            case .problem: SetupProblem(state: state)
            case .added: SetupResult(state: state)
            }
        }

        @ViewBuilder var actions: some View {
            switch state.page {
            case .closed: EmptyView()
            case .preparing:
                if state.error != nil {
                    PillButton(title: L("Try again")) { store.send(.retry) }
                }
            case .signIn: AccountActions(store: account) { store.send(.openServerPage) }
            case .noRight:
                PillButton(title: L("Check again")) { store.send(.retry) }
                QuietButton(L("Open Bambuddy")) { store.send(.openServerPage) }
            case .search:
                if !state.isSearching, state.found.isEmpty {
                    PillButton(title: L("Search")) { store.send(.search) }
                }
            case .nothing:
                PillButton(title: L("Enter the data")) { store.send(.enterByHand) }
                QuietButton(L("Search again")) { store.send(.search) }
            case .form, .checking, .problem, .added: SetupActions(store: store)
            }
        }

        // MARK: Bar

        var bar: some View {
            HStack(spacing: Space.small) {
                if state.canGoBack {
                    RoundButton(.back, L("Back")) { store.send(.back) }
                } else {
                    Color.clear.frame(width: Target.height, height: Target.height)
                }
                Text(L("Add a printer")).role(.label).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                if state.isCreating {
                    // The server can already have the printer, so the person waits for the answer.
                    Color.clear.frame(width: Target.height, height: Target.height)
                } else {
                    RoundButton(.close, L("Close")) { store.send(.close) }
                }
            }
            .padding(.horizontal, Space.medium)
            .padding(.top, Space.medium)
        }

        // MARK: Start

        @ViewBuilder var preparing: some View {
            if state.error == nil {
                ProgressView().frame(maxWidth: .infinity).padding(Space.section)
            }
        }

        var noRight: some View {
            SetupMessage(
                title: L("No permission to add printers"),
                text: L("Ask the administrator of the server for this permission. Then check again."),
            ) { SignCircle(icon: .lock, tone: .warning) }
        }

        // MARK: Search

        @ViewBuilder var search: some View {
            VStack(spacing: Space.small) {
                PrinterArt(sign: .network(isActive: state.isSearching))
                Text(L("Switch the printer on. Your server finds it in its network."))
                    .role(.detail, .muted).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            if state.isContainer {
                subnet
            }
            // The line stays after the search, so the rows below it do not move.
            if state.isSearching || !state.found.isEmpty {
                SearchLine(state: state) { store.send(state.isSearching ? .stopSearch : .search) }
            }
            if !state.found.isEmpty {
                VStack(spacing: Space.small) {
                    ForEach(state.found) { FoundRow(printer: $0) { store.send(.select($0)) } }
                }
            }
            QuietButton(L("Enter the data by hand")) { store.send(.enterByHand) }
        }

        var subnet: some View {
            VStack(alignment: .leading, spacing: Space.tiny) {
                if state.isSearching {
                    FactRow(name: L("Network of the printer"), value: state.subnet)
                } else {
                    InputField(
                        L("Network of the printer"), text: state.subnet, prompt: "192.168.1.0/24", kind: .url,
                        isWrong: state.isSubnetWrong,
                    ) { store.send(.setSubnet($0)) }
                    if state.isSubnetWrong {
                        Text(L("Enter an IPv4 network with at most 1024 addresses, for example 192.168.1.0/24."))
                            .role(.small, .danger)
                    } else {
                        Text(L("If the address of the printer is 192.168.1.40, the network is 192.168.1.0/24."))
                            .role(.small, .muted)
                    }
                }
            }
        }

        @ViewBuilder var nothing: some View {
            SetupMessage(
                title: state.isContainer ? L("No printer in %1", state.subnet) : L("The server found no printer"),
                text: L("You can also enter the data of the printer by hand."),
            ) { PrinterArt(sign: .none, isEmpty: true) }
            HintList([
                (.power, L("Make sure that the printer is on.")),
                (.wifi, L("Make sure that the server and the printer are in the same network.")),
            ])
            if state.isContainer {
                subnet
            }
        }
    }

    /// The progress of the search and its stop.
    struct SearchLine: View {
        let state: PrinterSetupState
        let action: () -> Void

        var body: some View {
            VStack(spacing: Space.tiny) {
                AdaptiveRow(spacing: Space.small) {
                    Text(text).role(.label).steadyDigits().frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: action) {
                        Text(state.isSearching ? L("Stop") : L("Search again")).role(.label, .accent)
                            .frame(minHeight: Target.height).wholeArea()
                    }
                    .pressable()
                    .accessibilityLabel(Text(state.isSearching ? L("Stop the search") : L("Search again")))
                }
                ProgressView(value: part).tint(Color.app(.accent)).accessibilityHidden(true)
            }
        }

        var text: String {
            if !state.isSearching {
                L("Found: %1", String(state.found.count))
            } else if let progress = state.progress, progress.total > 0 {
                L("%1 of %2 addresses", String(progress.scanned), String(progress.total))
            } else if state.isContainer {
                L("The server searches…")
            } else {
                L("Search: %1 of %2 s", String(state.seconds), String(PrinterSetupModel.listeningSeconds))
            }
        }

        var part: Double {
            if !state.isSearching {
                1
            } else if let progress = state.progress, progress.total > 0 {
                min(Double(progress.scanned) / Double(progress.total), 1)
            } else {
                state.isContainer ? 0 : Double(state.seconds) / Double(PrinterSetupModel.listeningSeconds)
            }
        }
    }

    struct FoundRow: View {
        let printer: FoundPrinter
        let onSelect: (FoundPrinter.ID) -> Void

        var body: some View {
            if printer.isAdded {
                row.spokenAsOne()
            } else {
                Button { onSelect(printer.id) } label: { row }.pressable()
            }
        }

        var row: some View {
            HStack(spacing: Space.medium) {
                Image("PrinterClosed", bundle: .module).resizable().scaledToFit().frame(width: 44, height: 42)
                    .opacity(printer.isAdded ? 0.45 : 1)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(printer.hasName ? printer.name : L("Printer without a name")).role(.label)
                    Text([printer.model, printer.address].compactMap(\.self).joined(separator: " · "))
                        .role(.small, .muted)
                    if printer.isAdded {
                        HStack(spacing: Space.tiny) {
                            IconView(.check)
                            Text(L("Already on the server"))
                        }
                        .role(.small, .accent)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !printer.isAdded {
                    IconView(.chevron).role(.detail, .muted)
                }
            }
            .padding(Space.medium)
            .frame(minHeight: Target.height)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }
    }
#endif
