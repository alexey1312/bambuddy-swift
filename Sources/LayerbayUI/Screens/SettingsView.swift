#if os(iOS) || os(macOS) || os(tvOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    public struct SettingsView: View {
        let store: SettingsStore
        let tailnet: TailnetModel?
        /// The account next to an API key.
        let account: AccountModel?
        /// nil when the platform has one icon only.
        let icon: IconModel?
        /// The list of servers. nil on a platform with its own page.
        let main: MainStore?
        let onClose: () -> Void
        @State var hasRemovedSite = false

        public init(
            store: SettingsStore, tailnet: TailnetModel? = nil, account: AccountModel? = nil,
            icon: IconModel? = nil, main: MainStore? = nil, onClose: @escaping () -> Void,
        ) {
            self.store = store
            self.account = account
            self.main = main
            self.icon = icon
            self.tailnet = tailnet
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
                    if state.access != .demo {
                        InputField(L("Name of the server"), text: state.name, prompt: L("Home"), kind: .text) {
                            store.send(.setName($0))
                        }
                    }
                    #if os(iOS) || os(macOS) || os(Android)
                        if let account {
                            AccountSection(store: Store.of(account))
                        }
                        if let main {
                            ServerSection(store: main)
                        }
                    #endif
                    #if os(macOS)
                        if let hasMenuBar = state.hasMenuBar {
                            VStack(alignment: .leading, spacing: Space.small) {
                                HStack {
                                    Text(L("Show in the menu bar")).role(.label)
                                    Spacer()
                                    Toggle(
                                        L("Show in the menu bar"),
                                        isOn: Binding(get: { hasMenuBar }, set: { store.send(.setMenuBar($0)) }),
                                    )
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                }
                                Text(L("The progress stays there after you close the window.")).role(.small, .muted)
                            }
                        }
                    #endif
                    if let hasMessages = state.hasMessages {
                        messages(hasMessages)
                    }
                    if let tailnet {
                        TailnetSection(store: Store.of(tailnet), host: state.host)
                    }
                    #if os(iOS) || os(macOS)
                        if let icon {
                            IconRow(store: Store.of(icon))
                        }
                    #endif
                    languages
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
                    #if os(iOS) || os(macOS) || os(Android)
                        PillButton(title: L("Tour of the app"), icon: .play, kind: .normal) { store.send(.openTour) }
                    #endif
                    #if os(iOS) || os(macOS)
                        if let page = Product.reviewPage {
                            Link(destination: page) {
                                Text(L("Rate the app")).role(.label, .accent).frame(minHeight: Target.height)
                            }
                        }
                    #endif
                    #if os(iOS) || os(macOS) || os(Android)
                        if let licences = Product.licences {
                            Link(destination: licences) {
                                Text(L("Licences")).role(.label, .accent).frame(minHeight: Target.height)
                            }
                        }
                        if let policy = Product.privacyPolicy {
                            Link(destination: policy) {
                                Text(L("Privacy policy")).role(.label, .accent).frame(minHeight: Target.height)
                            }
                        }
                    #endif
                    PillButton(title: L("Close"), kind: .normal, action: onClose)
                    PillButton(title: state.access == .demo ? L("End the demo") : L("Disconnect"), kind: .danger) {
                        store.send(.signOut)
                    }
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            .confirmationDialog(
                L("Disconnect from %1?", state.serverName),
                isPresented: question(state.asksSignOut) { store.send(.cancelSignOut) }, titleVisibility: .visible,
            ) {
                Button(L("Disconnect"), role: .destructive) { store.send(.confirmSignOut) }
                Button(L("Cancel"), role: .cancel) { store.send(.cancelSignOut) }
            } message: {
                Text(L("The app forgets this server and its sign-in. The prints continue."))
            }
            #if os(macOS)
            .frame(width: 440, height: 640)
            #endif
        }

        func messages(_ isOn: Bool) -> some View {
            VStack(alignment: .leading, spacing: Space.small) {
                HStack {
                    Text(L("Messages about prints")).role(.label)
                    Spacer()
                    Toggle(
                        L("Messages about prints"),
                        isOn: Binding(get: { isOn }, set: { store.send(.setMessages($0)) }),
                    )
                    .labelsHidden()
                }
                .frame(minHeight: Target.height)
                if state.isRefused {
                    Text(L("The system does not permit messages. Change this in the settings of the phone."))
                        .role(.small, .warning)
                }
                if isOn, let isInstant = state.isInstant {
                    instant(isInstant)
                }
                if isOn {
                    quiet
                }
                if state.isInstant != true {
                    Text(L("A message can be late: the phone decides when the app asks the server."))
                        .role(.small, .muted)
                }
            }
        }

        @ViewBuilder func instant(_ isOn: Bool) -> some View {
            HStack(spacing: Space.small) {
                Text(L("Without a delay")).role(.label)
                Spacer()
                if state.isInstantBusy {
                    ProgressView()
                }
                Toggle(
                    L("Without a delay"),
                    isOn: Binding(get: { isOn }, set: { store.send(.setInstant($0)) }),
                )
                .labelsHidden()
                .disabled(state.isInstantBusy)
            }
            .frame(minHeight: Target.height)
            if let error = state.instantError {
                Text(error.message).role(.small, .warning)
            }
            Text(L("Your server sends the names of prints and printers through Layerbay and Apple."))
                .role(.small, .muted)
            Text(L("The service of Layerbay does not store the names.")).role(.small, .muted)
        }

        @ViewBuilder var quiet: some View {
            HStack {
                Text(L("Quiet hours")).role(.label)
                Spacer()
                Toggle(
                    L("Quiet hours"),
                    isOn: Binding(
                        get: { state.quiet != nil }, set: { store.send(.setQuiet($0 ? QuietHours() : nil)) },
                    ),
                )
                .labelsHidden()
            }
            .frame(minHeight: Target.height)
            if let hours = state.quiet {
                HStack(spacing: Space.small) {
                    hour(L("From"), hours.start) { QuietHours(start: $0, end: hours.end) }
                    Spacer()
                    hour(L("Until"), hours.end) { QuietHours(start: hours.start, end: $0) }
                }
                Text(L("In this time, a message has no sound. It waits in the list.")).role(.small, .muted)
            }
        }

        func hour(_ name: String, _ value: Int, _ change: @escaping (Int) -> QuietHours) -> some View {
            HStack(spacing: Space.tiny) {
                Text(name).role(.detail, .muted)
                Picker(name, selection: Binding(get: { value }, set: { store.send(.setQuiet(change($0))) })) {
                    ForEach(0 ..< 24, id: \.self) { hour in
                        Text(verbatim: "\(hour):00").tag(hour)
                    }
                }
                .labelsHidden()
            }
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
