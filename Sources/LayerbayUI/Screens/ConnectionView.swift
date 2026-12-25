#if os(iOS) || os(macOS) || os(tvOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    public struct ConnectionView: View {
        let store: ConnectionStore
        let tailnet: TailnetModel?
        #if os(tvOS)
            @Environment(\.scenePhase) private var phase
        #endif

        public init(store: ConnectionStore, tailnet: TailnetModel? = nil) {
            self.store = store
            self.tailnet = tailnet
        }

        var state: ConnectionState {
            store.state
        }

        public var body: some View {
            content
                .background(Color.app(.base))
            #if os(tvOS)
                .onChange(of: phase, initial: true) { _, phase in store.send(.showCode(phase == .active)) }
            #endif
        }

        @ViewBuilder var content: some View {
            #if os(tvOS) || os(macOS)
                // Only an Apple TV has a code. The tests draw this screen on a Mac.
                if state.step == .address, let offer = state.offer {
                    HStack(spacing: Space.huge * 2) {
                        PairingCode(offer: offer).frame(width: 620)
                        form.defaultScrollAnchor(.center, for: .alignment)
                    }
                    .frame(maxWidth: 1500, maxHeight: .infinity)
                    .frame(maxWidth: .infinity)
                } else {
                    form
                }
            #else
                form
            #endif
        }

        var form: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    header
                    if state.sessionEnded {
                        Banner(text: L("The session ended. Sign in again."))
                    }
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger)
                    }
                    switch state.step {
                    case .address: address
                    case .credentials: credentials
                    case .code: code
                    }
                }
                .padding(Space.huge)
                .readable(state.offer == nil ? 480 : 720)
            }
        }

        var header: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                if state.step == .address {
                    // The code of an Apple TV is the picture of its screen.
                    if state.offer == nil {
                        PrintingVase(height: 230).padding(.bottom, Space.huge)
                    }
                } else {
                    Image("Mark", bundle: .module).resizable().scaledToFit().frame(width: 72, height: 72)
                        .accessibilityHidden(true)
                }
                Text(state.step == .address ? L("Connect to your server") : state.serverName).role(.screen)
                    .accessibilityAddTraits(.isHeader)
                if state.step != .address, state.serverName != state.address {
                    Text(state.address).role(.small, .muted)
                }
                Text(explanation).role(.body, .muted)
            }
            .padding(.top, Space.section)
        }

        var explanation: String {
            switch state.step {
            case .address: L("Enter the address of your Bambuddy server. You find it in the browser.")
            case .credentials: L("This server needs a sign-in.")
            case .code: L("Enter the code of your authenticator app or a backup code.")
            }
        }

        var address: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                field(L("Server address"), text: state.address, prompt: "192.168.1.20:8000", kind: .url) {
                    .setAddress($0)
                }
                field(L("Name (optional)"), text: state.name, prompt: L("Home"), kind: .text) { .setName($0) }
                if state.isExposed {
                    Banner(text: L("This address has no encryption. Other people can read your password on the way."))
                }
                PillButton(title: L("Connect"), isBusy: state.isBusy) { store.send(.connect) }
                    .disabled(!state.canContinue)
                if state.offersTailnet, let tailnet {
                    TailnetSection(store: Store.of(tailnet), host: state.host)
                }
                PillButton(title: L("Try the demo"), icon: .play, kind: .normal) { store.send(.startDemo) }
                Text(L("The demo shows three printers. It needs no server and no network.")).role(.small, .muted)
            }
        }

        var credentials: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                Picker(L("Method"), selection: Binding(
                    get: { state.method }, set: { store.send(.selectMethod($0)) },
                )) {
                    Text(L("Sign in")).tag(ConnectionState.Method.password)
                    Text(L("API key")).tag(ConnectionState.Method.apiKey)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if state.method == .password {
                    field(L("User name"), text: state.username, prompt: "", kind: .name) { .setUsername($0) }
                    field(L("Password"), text: state.password, prompt: "", kind: .secret) { .setPassword($0) }
                } else {
                    field(L("API key"), text: state.key, prompt: "", kind: .secret) { .setKey($0) }
                    Text(L("Make a key in the settings of Bambuddy. The key decides what this app can do."))
                        .role(.small, .muted)
                }
                PillButton(title: L("Sign in"), isBusy: state.isBusy) { store.send(.signIn) }
                    .disabled(!state.canContinue)
                PillButton(title: L("Back"), kind: .normal) { store.send(.back) }
            }
        }

        var code: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                field(L("Code"), text: state.code, prompt: "123456", kind: .code) { .setCode($0) }
                PillButton(title: L("Continue"), isBusy: state.isBusy) { store.send(.verifyCode) }
                    .disabled(!state.canContinue)
                PillButton(title: L("Back"), kind: .normal) { store.send(.back) }
            }
        }

        func field(
            _ name: String, text: String, prompt: String, kind: InputField.Kind,
            _ action: @escaping (String) -> ConnectionAction,
        ) -> some View {
            InputField(name, text: text, prompt: prompt, kind: kind, onSubmit: submit) { store.send(action($0)) }
        }

        func submit() {
            guard state.canContinue else { return }
            switch state.step {
            case .address: store.send(.connect)
            case .credentials: store.send(.signIn)
            case .code: store.send(.verifyCode)
            }
        }
    }
#endif
