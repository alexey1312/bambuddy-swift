#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The sign-in for what an API key cannot do.
    struct AccountForm: View {
        let store: AccountStore
        let server: String

        var state: AccountState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.large) {
                HStack(spacing: Space.small) {
                    IconView(.lock).role(.detail, .accent)
                    Text(L("%1: the API key stays active", server)).role(.detail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Space.medium)
                .background(Color.app(.tint))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                .spokenAsOne()
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(state.step == .code ? L("Confirmation code") : L("Sign in to the server")).role(.value)
                        .accessibilityAddTraits(.isHeader)
                    Text(explanation).role(.body, .muted)
                }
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
            store.submit()
        }
    }

    struct AccountActions: View {
        let store: AccountStore
        let onPage: () -> Void

        var body: some View {
            PillButton(
                title: store.state.step == .code ? L("Continue") : L("Sign in"), isBusy: store.state.isBusy,
            ) { store.submit() }
                .disabled(!store.state.canContinue)
            QuietButton(L("Open Bambuddy"), action: onPage)
        }
    }

    private extension AccountStore {
        func submit() {
            send(state.step == .code ? .verify : .signIn)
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
