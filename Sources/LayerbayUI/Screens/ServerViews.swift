#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The list in the settings.
    struct ServerSection: View {
        let store: MainStore

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                if store.state.hasServerMenu {
                    Text(L("Servers")).role(.heading).accessibilityAddTraits(.isHeader)
                    ForEach(store.state.servers) { server in
                        let isOpen = server.id == store.state.address
                        HStack(spacing: Space.small) {
                            ServerRow(server: server, isOpen: isOpen) { store.send(.openServer(server.id)) }
                            if !isOpen {
                                RoundButton(.remove, L("Remove %1", server.title)) {
                                    store.send(.requestServerRemoval(server))
                                }
                            }
                        }
                    }
                    Text(L("The widgets, the watch and the messages use the open server.")).role(.small, .muted)
                }
                PillButton(title: L("Add a server"), icon: .server, kind: .normal) { store.send(.addServer) }
            }
            .confirmationDialog(
                L("Remove the server %1?", store.state.removing?.title ?? ""),
                isPresented: question(store.state.removing != nil) { store.send(.cancelServerRemoval) },
                titleVisibility: .visible,
            ) {
                Button(L("Remove"), role: .destructive) { store.send(.confirmServerRemoval) }
                Button(L("Cancel"), role: .cancel) { store.send(.cancelServerRemoval) }
            } message: {
                Text(L("The app forgets this server and its sign-in. The prints continue."))
            }
        }
    }

    struct ServerRow: View {
        let server: ServerEntry
        let isOpen: Bool
        let onOpen: () -> Void

        var body: some View {
            Button(action: onOpen) {
                HStack(spacing: Space.medium) {
                    IconView(.server).role(.label, .muted)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(server.title).role(.label).lines(1)
                        if server.hasSession {
                            // Without a name, the title is already the address.
                            if !server.id.hasSuffix(server.title) {
                                Text(server.id).role(.small, .muted).lines(1)
                            }
                        } else {
                            Text(L("Sign-in needed")).role(.small, .warning)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if isOpen {
                        IconView(.check).role(.label, .accent)
                    }
                }
                .padding(Space.medium)
                .frame(minHeight: Target.height)
                .choiceSurface(isOpen, .well)
                .wholeArea()
            }
            .pressable()
            // A disabled button is hard to read.
            .allowsHitTesting(!isOpen)
            .accessibilityAddTraits(isOpen ? .isSelected : [])
        }
    }

    /// The menu of the servers: a button in the bar of a phone, a row above the sections of a side bar.
    struct ServerMenu: View {
        let store: MainStore
        var isWide = false

        var name: String {
            store.state.isDemo ? L("Demo") : store.state.serverName
        }

        var body: some View {
            Menu {
                ForEach(store.state.servers) { server in
                    Button { store.send(.openServer(server.id)) } label: {
                        if server.id == store.state.address {
                            Label { Text(server.title) } icon: { Icon.check.bar }
                        } else {
                            Text(server.hasSession ? server.title : L("%1: sign-in needed", server.title))
                        }
                    }
                }
                Divider()
                Button(L("Manage the servers")) { store.send(.openSettings) }
            } label: {
                if isWide {
                    HStack(spacing: Space.small) {
                        IconView(.server)
                        Text(name).role(.label).lines(1)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: Target.height)
                    .wholeArea()
                } else {
                    Icon.server.bar
                }
            }
            .accessibilityLabel(Text(L("Server: %1", name)))
            #if os(macOS)
                .menuStyle(.borderlessButton)
            #endif
        }
    }
#endif
