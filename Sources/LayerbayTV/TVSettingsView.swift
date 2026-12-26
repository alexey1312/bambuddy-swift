#if os(tvOS)
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// The settings: facts on the left, controls for the remote on the right. "Back" on the remote closes them.
    struct TVSettingsView: View {
        let store: SettingsStore
        let main: MainStore
        @FocusState private var focus: Language?

        var state: SettingsState {
            store.state
        }

        var isDemo: Bool {
            state.access == .demo
        }

        var body: some View {
            HStack(alignment: .top, spacing: TVSize.column) {
                facts.frame(maxWidth: .infinity, alignment: .leading)
                controls.frame(width: TVSize.form)
            }
            .frame(maxWidth: TVSize.page)
            .tvPage()
            .defaultFocus($focus, state.language)
            .confirmationDialog(
                L("Disconnect from %1?", state.serverName), isPresented: Binding(
                    get: { state.asksSignOut }, set: { if !$0 { store.send(.cancelSignOut) } },
                ), titleVisibility: .visible,
            ) {
                Button(L("Disconnect"), role: .destructive) { store.send(.confirmSignOut) }
                Button(L("Cancel"), role: .cancel) { store.send(.cancelSignOut) }
            } message: {
                Text(L("The app forgets this server and its sign-in. The prints continue."))
            }
        }

        var facts: some View {
            VStack(alignment: .leading, spacing: TVSize.gap) {
                Text(L("Settings")).tv(.screen).accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: Space.huge) {
                    if !isDemo {
                        // An address can be long, so it has its own lines.
                        VStack(alignment: .leading, spacing: Space.tiny) {
                            Text(L("Server")).tv(.body, .muted)
                            Text(state.address).tv(.label).lineLimit(3)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    TVFact(name: L("Access"), value: access)
                    if let account = state.account {
                        TVFact(name: L("User name"), value: account)
                    }
                    if let version = state.serverVersion, !isDemo {
                        TVFact(name: L("Bambuddy version"), value: version)
                    }
                }
                Text(L(
                    "%1 is an independent app. It has no connection to the Bambuddy project or to Bambu Lab.",
                    Product.name,
                ))
                .tv(.note, .muted)
                servers
            }
        }

        var controls: some View {
            VStack(alignment: .leading, spacing: TVSize.gap) {
                VStack(alignment: .leading, spacing: Space.regular) {
                    Text(L("Language")).tv(.heading).accessibilityAddTraits(.isHeader)
                    ForEach(Language.allCases) { language in
                        TVChoice(title: language.word, isSelected: state.language == language) {
                            store.send(.selectLanguage(language))
                        }
                        .focused($focus, equals: language)
                    }
                }
                if !isDemo {
                    TVField(name: L("Name of the server"), text: state.name, prompt: L("Home")) {
                        store.send(.setName($0))
                    }
                }
                TVButton(title: isDemo ? L("End the demo") : L("Disconnect"), kind: .danger) { store.send(.signOut) }
            }
            .focusSection()
        }

        /// The iPhone removes a server. The remote selects one.
        var servers: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                if main.state.hasServerMenu {
                    Text(L("Servers")).tv(.heading).accessibilityAddTraits(.isHeader)
                    ForEach(main.state.servers) { server in
                        TVChoice(
                            title: server.hasSession ? server.title : L("%1: sign-in needed", server.title),
                            isSelected: server.id == main.state.address,
                        ) { main.send(.openServer(server.id)) }
                    }
                }
                TVButton(title: L("Add a server"), icon: .server) { main.send(.addServer) }
            }
            .focusSection()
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
