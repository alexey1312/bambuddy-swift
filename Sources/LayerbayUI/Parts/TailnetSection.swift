#if os(iOS) || os(macOS) || os(tvOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The sign-in to Tailscale inside the app.
    struct TailnetSection: View {
        let store: TailnetStore
        /// The server that the user wants to reach.
        let host: String

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                switch store.state.status {
                case .on where store.state.covers(host):
                    note(L("The app is a device in your Tailscale network."))
                    PillButton(title: L("Leave the Tailscale network"), kind: .normal) { store.send(.leave) }
                case .off, .failed, .on:
                    if store.state.status == .failed {
                        Banner(text: L("Tailscale does not connect. Try again."), tone: .danger)
                    }
                    PillButton(title: L("Connect through Tailscale"), kind: .normal) { join() }
                    note(L("The app connects to your Tailscale network itself. The Tailscale VPN can stay off."))
                    control
                case .starting:
                    PillButton(title: L("Connect through Tailscale"), kind: .normal, isBusy: true) {}
                    cancel
                case .needsSignIn:
                    note(
                        store.state.hasOwnControl
                            ? L("Follow the steps on the page of your control server. Then come back to the app.")
                            : L("Sign in to Tailscale in the browser. Then come back to the app."),
                    )
                    PillButton(title: L("Open the sign-in page"), kind: .normal) { store.send(.openPage) }
                    cancel
                }
            }
        }

        func join() {
            store.send(.join(host: host))
        }

        @ViewBuilder var control: some View {
            HStack {
                Text(L("Own control server (Headscale)")).role(.label)
                Spacer()
                Toggle(
                    L("Own control server (Headscale)"),
                    isOn: Binding(get: { store.state.hasOwnControl }, set: { store.send(.setOwnControl($0)) }),
                )
                .labelsHidden()
            }
            .frame(minHeight: Target.height)
            if store.state.hasOwnControl {
                InputField(
                    L("Address of the control server"), text: store.state.control,
                    prompt: "https://headscale.example.com", kind: .url, onSubmit: join,
                ) { store.send(.setControl($0)) }
                if store.state.isControlWrong {
                    Text(L("This address is not correct.")).role(.small, .danger)
                }
            }
        }

        var cancel: some View {
            PillButton(title: L("Cancel"), kind: .normal) { store.send(.cancel) }
        }

        func note(_ text: String) -> some View {
            Text(text).role(.small, .muted)
        }
    }
#endif
