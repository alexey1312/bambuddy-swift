#if os(iOS) || os(macOS) || os(tvOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The sign-in to Tailscale inside the app.
    struct TailnetSection: View {
        let store: TailnetStore

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                switch store.state.status {
                case .off, .failed:
                    if store.state.status == .failed {
                        Banner(text: L("Tailscale does not connect. Try again."), tone: .danger)
                    }
                    PillButton(title: L("Connect through Tailscale"), kind: .normal) { store.send(.join) }
                    note(L("The app connects to your Tailscale network itself. The Tailscale VPN can stay off."))
                case .starting:
                    PillButton(title: L("Connect through Tailscale"), kind: .normal, isBusy: true) {}
                    cancel
                case .needsSignIn:
                    note(L("Sign in to Tailscale in the browser. Then come back to the app."))
                    PillButton(title: L("Open the sign-in page"), kind: .normal) { store.send(.openPage) }
                    cancel
                case .on:
                    note(L("The app is a device in your Tailscale network."))
                    PillButton(title: L("Leave the Tailscale network"), kind: .normal) { store.send(.leave) }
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
