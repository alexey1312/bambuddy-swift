#if os(tvOS)
    import BambuddyCore
    import CoreImage.CIFilterBuiltins
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// The sign-in. The code for the phone is the main way; the form for the remote is a second page.
    struct TVConnectionView: View {
        let store: ConnectionStore
        @Environment(\.scenePhase) private var phase
        @FocusState private var focus: Place?

        /// A page that goes away takes its focus with it. Without a focus, "Back" on the remote does nothing.
        enum Place {
            case form, field, password
        }

        var state: ConnectionState {
            store.state
        }

        var isCodePage: Bool {
            state.step == .address && !state.isFormOpen
        }

        var body: some View {
            Group {
                if isCodePage {
                    codePage
                } else {
                    form.id(state.step).onAppear { focus = .field }
                }
            }
            .tvPage()
            // The first page leaves the button to the system: it closes the app.
            .onExitCommand(perform: isCodePage ? nil : { store.send(.back) })
            .onChange(of: isCodePage) { _, isCodePage in
                if isCodePage {
                    focus = .form
                }
            }
            // An error clears the password or the code. Then the button is disabled, and the field is the next place.
            .onChange(of: state.isBusy) { _, isBusy in
                if !isBusy, state.error != nil, !state.canContinue {
                    focus = state.step == .credentials ? .password : .field
                }
            }
            // A short interruption, for example by the control center, must not change the code.
            .onChange(of: phase, initial: true) { _, phase in store.send(.showCode(phase != .background)) }
        }

        var codePage: some View {
            HStack(spacing: TVSize.column * 2) {
                PairingCode(state: state)
                VStack(alignment: .leading, spacing: TVSize.gap) {
                    Text(L("Sign in with an iPhone")).tv(.screen).accessibilityAddTraits(.isHeader)
                    if state.sessionEnded {
                        TVNote(text: L("The session ended. Sign in again."))
                    }
                    VStack(alignment: .leading, spacing: Space.huge) {
                        step(1, L("Install Layerbay on the phone and connect it to your server."))
                        step(2, L("Point the camera of the phone at the code and open the link."))
                        step(3, L("Compare the number and select “Sign in” on the phone."))
                    }
                    if let problem {
                        TVNote(text: problem, tone: .danger)
                    }
                    HStack(spacing: Space.section) {
                        TVButton(title: L("Try the demo"), icon: .play) { store.send(.startDemo) }
                        TVButton(title: L("Enter the address")) { store.send(.showForm(true)) }
                            .focused($focus, equals: .form)
                    }
                    .focusSection()
                    if !state.servers.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: Space.section) {
                                ForEach(state.servers) { server in
                                    TVButton(title: server.title, icon: .server, isWide: false) {
                                        store.send(.openServer(server.id))
                                    }
                                }
                            }
                        }
                        .scrollClipDisabled()
                        .focusSection()
                    }
                }
                .frame(width: TVSize.form)
            }
        }

        var problem: String? {
            switch state.pairingAnswer {
            case .unreachable: L("This Apple TV does not reach the server. Continue on the phone.")
            case .refused: L("The server did not accept this sign-in.")
            case .accepted, .noAnswer, .notAllowed, nil: nil
            }
        }

        func step(_ number: Int, _ text: String) -> some View {
            HStack(alignment: .center, spacing: Space.huge) {
                Text(verbatim: "\(number)").tv(.label)
                    .frame(width: TVSize.step, height: TVSize.step)
                    .background(Color.app(.well), in: Circle())
                Text(text).tv(.body).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }

        var form: some View {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: Space.medium) {
                    Text(state.step == .address ? L("Connect to your server") : state.serverName).tv(.screen)
                        .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                    Text(explanation).tv(.body, .muted)
                }
                if let error = state.error {
                    TVNote(text: error.message, tone: .danger)
                }
                switch state.step {
                case .address: address
                case .credentials: credentials
                case .code:
                    TVField(name: L("Code"), text: state.code, prompt: "123456", isAddress: true) {
                        store.send(.setCode($0))
                    }
                    .focused($focus, equals: .field)
                    buttons(L("Continue"), .verifyCode)
                }
            }
            .frame(width: TVSize.form)
        }

        var explanation: String {
            switch state.step {
            case .address: L("Enter the address of your Bambuddy server. You find it in the browser.")
            case .credentials: L("This server needs a sign-in.")
            case .code: L("Enter the code of your authenticator app or a backup code.")
            }
        }

        @ViewBuilder var address: some View {
            TVField(name: L("Server address"), text: state.address, prompt: "192.168.1.20:8000", isAddress: true) {
                store.send(.setAddress($0))
            }
            .focused($focus, equals: .field)
            TVField(name: L("Name (optional)"), text: state.name, prompt: L("Home")) { store.send(.setName($0)) }
            if state.isExposed {
                TVNote(text: L("This address has no encryption. Other people can read your password on the way."))
            }
            buttons(L("Connect"), .connect)
        }

        @ViewBuilder var credentials: some View {
            Picker(L("Method"), selection: Binding(
                get: { state.method }, set: { store.send(.selectMethod($0)) },
            )) {
                Text(L("Sign in")).tag(ConnectionState.Method.password)
                Text(L("API key")).tag(ConnectionState.Method.apiKey)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if state.method == .password {
                TVField(name: L("User name"), text: state.username, isAddress: true) { store.send(.setUsername($0)) }
                    .focused($focus, equals: .field)
                TVField(name: L("Password"), text: state.password, isSecret: true) { store.send(.setPassword($0)) }
                    .focused($focus, equals: .password)
            } else {
                TVField(name: L("API key"), text: state.key, isSecret: true) { store.send(.setKey($0)) }
                Text(L("Make a key in the settings of Bambuddy. The key decides what this app can do."))
                    .tv(.note, .muted)
            }
            buttons(L("Sign in"), .signIn)
        }

        func buttons(_ title: String, _ action: ConnectionAction) -> some View {
            HStack(spacing: Space.section) {
                TVButton(title: title, isBusy: state.isBusy) { store.send(action) }
                    // A disabled button loses the focus, so the button stays enabled during the request.
                    .disabled(!state.canContinue && !state.isBusy)
                TVButton(title: L("Back")) { store.send(.back) }
            }
            .focusSection()
        }
    }

    /// The code that the camera of an iPhone reads. Its place has the same size before the code is ready.
    struct PairingCode: View {
        let state: ConnectionState

        var body: some View {
            VStack(spacing: Space.section) {
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.section)
                        .fill(state.offer == nil ? Color.app(.base) : Color.white)
                    if let image = state.offer.flatMap({ Self.image($0.url) }) {
                        Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
                            .padding(Space.section)
                    } else if state.hasNetwork {
                        ProgressView()
                    } else {
                        VStack(spacing: Space.large) {
                            IconView(.globe).tv(.screen, .muted)
                            Text(L("No network. Connect the Apple TV to your home network.")).tv(.body, .muted)
                                .multilineTextAlignment(.center)
                        }
                        .padding(Space.section)
                    }
                }
                .frame(width: TVSize.code, height: TVSize.code)
                HStack(spacing: Space.regular) {
                    if state.isChecking {
                        ProgressView()
                        Text(L("Checking the server…")).tv(.heading)
                    } else {
                        Text(state.offer?.number ?? " ").tv(.screen).monospacedDigit()
                    }
                }
                .frame(height: TVSize.control)
            }
            .accessibilityElement(children: .combine)
        }

        static func image(_ url: URL?) -> CGImage? {
            guard let url else { return nil }
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(url.absoluteString.utf8)
            filter.correctionLevel = "M"
            return filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
        }
    }
#endif
