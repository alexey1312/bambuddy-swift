#if os(iOS) || os(macOS) || os(tvOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    public struct ConnectionView: View {
        let store: ConnectionStore

        public init(store: ConnectionStore) {
            self.store = store
        }

        var state: ConnectionState {
            store.state
        }

        public var body: some View {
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
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .background(Color.app(.base))
        }

        var header: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                if state.step == .address {
                    PrintingVase(height: 230).padding(.bottom, Space.huge)
                } else {
                    Image("Mark", bundle: .module).resizable().scaledToFit().frame(width: 72, height: 72)
                        .accessibilityHidden(true)
                }
                Text(state.step == .address ? L("Connect to your server") : state.serverName).role(.screen)
                    .accessibilityAddTraits(.isHeader)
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
                if state.isExposed {
                    Banner(text: L("This address has no encryption. Other people can read your password on the way."))
                }
                PillButton(title: L("Connect"), isBusy: state.isBusy) { store.send(.connect) }
                    .disabled(!state.canContinue)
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

        enum FieldKind {
            case url, name, secret, code
        }

        func field(
            _ name: String, text: String, prompt: String, kind: FieldKind,
            _ action: @escaping (String) -> ConnectionAction,
        ) -> some View {
            let binding = Binding(get: { text }, set: { store.send(action($0)) })
            return VStack(alignment: .leading, spacing: Space.tiny) {
                Text(name).role(.small, .muted).accessibilityHidden(true)
                Group {
                    if kind == .secret {
                        SecureField(prompt, text: binding)
                    } else {
                        TextField(prompt, text: binding)
                    }
                }
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                #if !os(macOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(kind == .url ? .URL : .default)
                    .textContentType(
                        kind == .name ? .username : kind == .secret ? .password : kind == .code ?
                            .oneTimeCode : .URL,
                    )
                #endif
                    .role(.body)
                    .onSubmit(submit)
                    .accessibilityLabel(Text(name))
                #if !os(tvOS)
                    // The TV draws its own field.
                    .padding(.horizontal, Space.regular)
                    .frame(minHeight: Target.height)
                    .background(Color.app(.group))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.medium).stroke(Color.app(.muted), lineWidth: 1)
                    }
                #endif
            }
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
