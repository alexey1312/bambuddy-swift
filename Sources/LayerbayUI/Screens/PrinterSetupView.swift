#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// Adds a printer to the server: search, form, result.
    struct PrinterSetupView: View {
        let store: PrinterSetupStore
        let account: AccountStore

        init(_ model: PrinterSetupModel) {
            store = Store.of(model)
            account = Store.of(model.account)
        }

        var state: PrinterSetupState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    Text(title).role(.screen).accessibilityAddTraits(.isHeader)
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger)
                    }
                    switch state.step {
                    case .closed: EmptyView()
                    case .preparing: preparing
                    case .signIn: AccountForm(store: account, onPage: openPage)
                    case .noRight: noRight
                    case .search: search
                    case .form: form
                    case .added: added
                    }
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 440, height: 680)
            #endif
                .presentationDetents([.large])
                // A swipe must not remove what the person wrote.
                .interactiveDismissDisabled(state.step == .form)
        }

        var title: String {
            state.step == .added ? L("The printer is added") : L("Add a printer")
        }

        func openPage() {
            store.send(.openServerPage)
        }

        var cancel: some View {
            PillButton(title: L("Cancel"), kind: .normal) { store.send(.close) }
        }

        @ViewBuilder var preparing: some View {
            if state.error == nil {
                ProgressView().frame(maxWidth: .infinity).padding(Space.section)
            } else {
                PillButton(title: L("Try again")) { store.send(.retry) }
            }
            cancel
        }

        var noRight: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                Text(L("This account cannot add printers. The administrator of the server can give it this right."))
                    .role(.body, .muted)
                PillButton(title: L("Open Bambuddy"), icon: .outside, kind: .normal, action: openPage)
                PillButton(title: L("Close"), kind: .normal) { store.send(.close) }
            }
        }

        // MARK: Search

        var search: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                Text(L("Your server searches for printers in its network. Switch the printer on first."))
                    .role(.body, .muted)
                if state.isContainer {
                    InputField(L("Network of the printer"), text: state.subnet, prompt: "192.168.1.0/24", kind: .url) {
                        store.send(.setSubnet($0))
                    }
                    .disabled(state.isSearching)
                    if state.isSubnetWrong {
                        Text(L("Enter an IPv4 network with at most 1024 addresses, for example 192.168.1.0/24."))
                            .role(.small, .danger)
                    } else {
                        Text(L("These are the first numbers of the address of the printer.")).role(.small, .muted)
                    }
                }
                ForEach(state.found) { printer in
                    found(printer)
                }
                if state.isSearching {
                    HStack(spacing: Space.small) {
                        ProgressView()
                        Text(progress).role(.detail, .muted).steadyDigits()
                    }
                    .frame(minHeight: Target.height)
                    .spokenAsOne()
                } else if state.hasSearched, state.found.isEmpty {
                    nothing
                }
                if state.isSearching {
                    PillButton(title: L("Stop the search"), kind: .normal) { store.send(.stopSearch) }
                } else {
                    PillButton(title: state.hasSearched ? L("Search again") : L("Search")) { store.send(.search) }
                }
                PillButton(title: L("Enter the address"), kind: .normal) { store.send(.enterByHand) }
                cancel
            }
        }

        var progress: String {
            if let progress = state.progress, progress.total > 0 {
                L("%1 of %2 addresses", String(progress.scanned), String(progress.total))
            } else {
                L("The server searches…")
            }
        }

        var nothing: some View {
            VStack(alignment: .leading, spacing: Space.tiny) {
                Text(state.isContainer ? L("No printer in %1", state.subnet) : L("The server found no printer"))
                    .role(.label)
                Text(L("Check that the printer is on and in the same network. You can also enter its address."))
                    .role(.small, .muted)
            }
            .spokenAsOne()
        }

        func found(_ printer: FoundPrinter) -> some View {
            Button { store.send(.select(printer.id)) } label: {
                HStack(spacing: Space.medium) {
                    IconView(.printers).role(.heading, .muted)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(printer.name).role(.label).multilineTextAlignment(.leading)
                        Text([printer.model, printer.address].compactMap(\.self).joined(separator: " · "))
                            .role(.small, .muted)
                    }
                    Spacer(minLength: 0)
                    if printer.isAdded {
                        Text(L("Added")).role(.small, .muted)
                    } else {
                        IconView(.chevron).role(.detail, .muted)
                    }
                }
                .padding(Space.medium)
                .frame(minHeight: Target.height)
                .background(Color.app(.group))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
            }
            .pressable()
            .disabled(printer.isAdded)
        }

        // MARK: Form

        var form: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                if state.isExposed {
                    Banner(text: L(
                        "This address has no encryption. Other people can read the access code on the way.",
                    ))
                }
                if let problem = state.problem, problem != .address, problem != .wrongCode {
                    Banner(text: problem.message, tone: .danger)
                }
                field(L("Name"), state.name, prompt: L("Workshop"), .text) { .setName($0) }
                field(L("Address of the printer"), state.address, prompt: "192.168.1.40", .url) { .setAddress($0) }
                fieldProblem(.address)
                field(L("Serial number"), state.serial, .serial) { .setSerial($0) }
                field(L("Access code"), state.code.value, .hidden) { .setCode($0) }
                fieldProblem(.wrongCode)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(L("The display of the printer shows the serial number in the information about the device."))
                    Text(L("The access code is in the network settings, near the LAN mode."))
                    Text(L("The app sends the access code to your server and does not keep it."))
                }
                .role(.small, .muted)
                PillButton(title: L("Check and add"), isBusy: state.isBusy, action: submit)
                    .disabled(!state.canSubmit)
                if state.isBusy {
                    Text(L("The server tries to connect to the printer. This can take 20 seconds."))
                        .role(.small, .muted)
                }
                if state.canSearch {
                    PillButton(title: L("Back"), kind: .normal) { store.send(.back) }.disabled(state.isBusy)
                }
                cancel
            }
        }

        @ViewBuilder func fieldProblem(_ problem: PrinterSetupProblem) -> some View {
            if state.problem == problem {
                Text(problem.message).role(.small, .danger)
            }
        }

        func field(
            _ name: String, _ text: String, prompt: String = "", _ kind: InputField.Kind,
            _ action: @escaping (String) -> PrinterSetupAction,
        ) -> some View {
            InputField(name, text: text, prompt: prompt, kind: kind, onSubmit: submit) { store.send(action($0)) }
        }

        func submit() {
            store.send(.submit)
        }

        var added: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                Text(L("%1 is on your server now.", state.name)).role(.body, .muted)
                ForEach(state.warnings, id: \.self) { warning in
                    Banner(text: warning.message)
                }
                PillButton(title: L("Open the printer")) { store.send(.finish) }
                PillButton(title: L("Close"), kind: .normal) { store.send(.close) }
            }
        }
    }

    /// The sign-in for what an API key cannot do.
    struct AccountForm: View {
        let store: AccountStore
        let onPage: () -> Void

        var state: AccountState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                Text(explanation).role(.body, .muted)
                if let error = state.error {
                    Banner(text: error.message, tone: .danger)
                }
                if state.step == .code {
                    InputField(L("Code"), text: state.code.value, prompt: "123456", kind: .code, onSubmit: submit) {
                        store.send(.setAuthenticatorCode($0))
                    }
                } else {
                    InputField(L("User name"), text: state.username, kind: .name) { store.send(.setUsername($0)) }
                    InputField(L("Password"), text: state.password.value, kind: .secret, onSubmit: submit) {
                        store.send(.setPassword($0))
                    }
                    Text(L("The app remembers the account, but not the password.")).role(.small, .muted)
                }
                PillButton(
                    title: state.step == .code ? L("Continue") : L("Sign in"), isBusy: state.isBusy, action: submit,
                )
                .disabled(!state.canContinue)
                PillButton(title: L("Open Bambuddy"), icon: .outside, kind: .normal, action: onPage)
                PillButton(title: L("Cancel"), kind: .normal) { store.send(.cancel) }
            }
        }

        var explanation: String {
            if state.step == .code {
                L("Enter the code of your authenticator app or a backup code.")
            } else if state.isExpired {
                L("The session of this account ended. Enter the password again.")
            } else {
                L("The server does not permit this with an API key. Sign in with an account one time.")
            }
        }

        func submit() {
            store.send(state.step == .code ? .verify : .signIn)
        }
    }

    /// The account next to the API key, in the settings.
    struct AccountSection: View {
        let store: AccountStore

        var body: some View {
            if let name = store.state.account {
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(L("Account for adding printers")).role(.label).accessibilityAddTraits(.isHeader)
                    FactRow(name: L("User name"), value: name)
                    if store.state.canLock || store.state.isLocked {
                        HStack {
                            Text(L("Ask for Face ID or the device code")).role(.label)
                            Spacer()
                            Toggle(
                                L("Ask for Face ID or the device code"),
                                isOn: Binding(get: { store.state.isLocked }, set: { store.send(.setLock($0)) }),
                            )
                            .labelsHidden()
                        }
                        .frame(minHeight: Target.height)
                    }
                    PillButton(title: L("Forget this account"), kind: .normal) { store.send(.forget) }
                    Text(L("The connection with the API key stays.")).role(.small, .muted)
                }
            }
        }
    }
#endif
