#if os(iOS) || os(macOS) || os(tvOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    public struct SettingsView: View {
        let store: SettingsStore
        let onClose: () -> Void
        @State var hasRemovedSite = false

        public init(store: SettingsStore, onClose: @escaping () -> Void) {
            self.store = store
            self.onClose = onClose
        }

        var state: SettingsState {
            store.state
        }

        public var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    Text(L("Settings")).role(.screen).accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        if state.access != .demo {
                            FactRow(name: L("Server"), value: state.address)
                        }
                        FactRow(name: L("Access"), value: access)
                        if let account = state.account {
                            FactRow(name: L("User name"), value: account)
                        }
                        if let version = state.serverVersion, state.access != .demo {
                            FactRow(name: L("Bambuddy version"), value: version)
                        }
                    }
                    languages
                    PillButton(title: state.access == .demo ? L("End the demo") : L("Disconnect"), kind: .danger) {
                        store.send(.signOut)
                    }
                    #if os(iOS) || os(macOS) || os(Android)
                        if state.access != .demo {
                            VStack(alignment: .leading, spacing: Space.small) {
                                PillButton(
                                    title: siteButton,
                                    kind: .normal,
                                ) {
                                    Task {
                                        await SiteData.remove()
                                        hasRemovedSite = true
                                    }
                                }
                                .disabled(hasRemovedSite)
                                Text(L("This ends your sign-in to the site. The files on the server stay."))
                                    .role(.small, .muted)
                            }
                        }
                    #endif
                    Text(L(
                        "%1 is an independent app. It has no connection to the Bambuddy project or to Bambu Lab.",
                        Product.name,
                    ))
                    .role(.small, .muted)
                    PillButton(title: L("Close"), kind: .normal, action: onClose)
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 440, height: 640)
            #endif
        }

        var languages: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Language")).role(.label).accessibilityAddTraits(.isHeader)
                ForEach(Language.allCases) { language in
                    ChoiceRow(title: language.word, isSelected: state.language == language) {
                        store.send(.selectLanguage(language))
                    }
                }
            }
        }

        var siteButton: String {
            hasRemovedSite ? L("The data of the site is removed") : L("Remove the data of MakerWorld")
        }

        var access: String {
            switch state.access {
            case .open: L("Without a sign-in")
            case .account: L("Account")
            case .apiKey: L("API key")
            case .demo: L("Demo")
            }
        }
    }
#endif
