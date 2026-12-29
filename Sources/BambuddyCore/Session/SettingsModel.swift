import BambuddyAPI
import ReflexKit

public enum SettingsAction: Sendable {
    /// A real server needs a confirmation. The demo ends immediately.
    case signOut
    case confirmSignOut, cancelSignOut
    case selectLanguage(Language)
    case setMessages(Bool)
    /// Messages without a delay, through the push service.
    case setInstant(Bool)
    case openTour
    /// nil switches the quiet hours off.
    case setQuiet(QuietHours?)
    /// The item in the menu bar of a Mac.
    case setMenuBar(Bool)
    /// The name of the server. An empty text removes it.
    case setName(String)
}

public enum SettingsMessage: Sendable {
    case appeared
    case version(String?)
    case renamed(SavedSession)
    case account(String?)
    /// The decision of the user about the permission of the system.
    case permission(Bool)
    case instant(Result<Bool, APIError>)
}

public struct SettingsState: Codable, Equatable, Sendable {
    public enum Access: String, Codable, Sendable {
        case open, account, apiKey, demo
    }

    public var serverName: String
    /// The text in the field of the name.
    public var name = ""
    public var address: String
    public var access: Access
    public var account: String?
    public var serverVersion: String?
    public var language: Language
    /// nil when the platform shows no messages.
    public var hasMessages: Bool?
    /// The system does not permit messages from this app.
    public var isRefused = false
    public var quiet: QuietHours?
    /// nil when this platform or the demo has no messages without a delay.
    public var isInstant: Bool?
    public var isInstantBusy = false
    public var instantError: UserError?
    public var asksSignOut = false
    /// nil on a platform without a menu bar.
    public var hasMenuBar: Bool?

    public var host: String {
        ServerAddress(address)?.host ?? ""
    }
}

public final class SettingsModel: ScreenModel<SettingsState, SettingsAction, SettingsMessage> {
    /// nil when the server is not in a network of Tailscale.
    public let tailnet: TailnetModel?
    /// nil on a platform with one icon only.
    public let icon: IconModel?
    private let client: BambuddyClient
    private let preferences: any PreferenceStore
    private let notifier: (any PrintNotifier)?
    private let instant: InstantMessages?
    private let isShared: Bool
    private let onSignOut: @MainActor @Sendable () -> Void
    var onLanguage: (@MainActor (Language) -> Void)?
    var onName: (@MainActor (String?) -> Void)?
    var onTour: (@MainActor () -> Void)?
    var onMenuBar: (@MainActor (Bool) -> Void)?

    init(
        session: SavedSession, client: BambuddyClient, services: AppServices,
        onSignOut: @escaping @MainActor @Sendable () -> Void,
    ) {
        self.client = client
        isShared = session.isShared == true
        preferences = services.preferences
        notifier = services.notifier
        instant = session.isDemo ? nil : InstantMessages(services)
        self.onSignOut = onSignOut
        icon = services.icons.map(IconModel.init)
        tailnet = !session.isDemo && (session.address.isTailnet || services.tailnet?.network?
            .contains(session.address.host) == true) ? services.tailnet.map {
            TailnetModel(access: $0, open: services.open)
        } : nil
        let access: SettingsState.Access = if session.isDemo {
            .demo
        } else {
            switch session.credential {
            case .token: .account
            case .apiKey: .apiKey
            case .some(.none), nil: .open
            }
        }
        var state = SettingsState(
            serverName: session.title, name: session.name ?? "", address: session.address.text, access: access,
            language: preferences.loadLanguage(), hasMessages: notifier == nil ? nil : preferences.loadMessages(),
        )
        state.hasMenuBar = services.hasMenuBar ? preferences.loadMenuBar() : nil
        state.quiet = notifier == nil ? nil : preferences.loadQuiet()
        state.isInstant = instant.map { _ in services.preferences.loadPush()?.server == session.address.text }
        super.init(initialState: state)
    }

    override public func close() {
        super.close()
        tailnet?.close()
        icon?.close()
    }

    override public func update(_ state: inout SettingsState, _ event: Event) -> Effect<SettingsMessage> {
        switch event {
        case .action(.signOut) where state.access != .demo: state.asksSignOut = true
        case .action(.cancelSignOut): state.asksSignOut = false
        case .action(.confirmSignOut) where !state.asksSignOut: break
        case .action(.signOut), .action(.confirmSignOut):
            return signOut(&state)
        case let .action(.selectLanguage(language)):
            guard state.language != language else { return .none }
            state.language = language
            return .run { [weak self] _ in self?.onLanguage?(language) }
        case let .action(.setName(text)):
            guard state.access != .demo, state.name != text else { return .none }
            state.name = text
            return .run { [weak self] _ in self?.onName?(SavedSession.name(from: text)) }
        case let .message(.renamed(session)):
            state.serverName = session.title
            // The field keeps a space at the end while the user types.
            if SavedSession.name(from: state.name) != session.name {
                state.name = session.name ?? ""
            }
        case let .action(.setMenuBar(isOn)): return setMenuBar(&state, isOn)
        case .action(.openTour):
            return .run { [weak self] _ in self?.onTour?() }
        case let .action(.setQuiet(quiet)):
            guard state.hasMessages == true, state.quiet != quiet else { return .none }
            state.quiet = quiet
            preferences.saveQuiet(quiet)
        case let .action(.setMessages(isOn)):
            guard state.hasMessages != nil else { return .none }
            state.isRefused = false
            state.hasMessages = isOn
            preferences.saveMessages(isOn)
            return isOn ? checkPermission() : .merge(.cancel("permission"), setInstant(&state, false))
        case let .action(.setInstant(isOn)):
            return setInstant(&state, isOn)
        case let .message(.instant(result)):
            state.isInstantBusy = false
            state.isInstant = preferences.loadPush() != nil
            if case let .failure(error) = result {
                state.instantError = UserError(error)
            }
        case let .message(.permission(isGiven)):
            guard !isGiven else { return .none }
            state.hasMessages = false
            state.isRefused = true
            preferences.saveMessages(false)
            return setInstant(&state, false)
        case .message(.appeared):
            let hasAccount = state.access == .account
            let check = state.hasMessages == true ? checkPermission() : .none
            return .merge(check, .run(id: "load") { [client] send in
                await send(.version(try? client.serverVersion()))
                if hasAccount {
                    await send(.account(try? client.accountName()))
                }
            })
        case let .message(.version(version)): state.serverVersion = version
        case let .message(.account(name)): state.account = name
        }
        return .none
    }

    private func setMenuBar(_ state: inout SettingsState, _ isOn: Bool) -> Effect<SettingsMessage> {
        guard state.hasMenuBar != nil else { return .none }
        state.hasMenuBar = isOn
        return .run { [weak self] _ in self?.onMenuBar?(isOn) }
    }

    private func signOut(_ state: inout SettingsState) -> Effect<SettingsMessage> {
        state.asksSignOut = false
        let endsSession = state.access == .account && !isShared
        return .run { [client, onSignOut, instant, preferences] _ in
            // The next server has different printers. The clean-up needs the session, so it comes first.
            if let instant, preferences.loadPush() != nil {
                Task.detached {
                    await instant.disable(client)
                    if endsSession {
                        try? await client.logout()
                    }
                }
            } else if endsSession {
                // The sign-out on this device does not wait for the server. An error here changes nothing.
                Task.detached { try? await client.logout() }
            }
            onSignOut()
        }
    }

    private func setInstant(_ state: inout SettingsState, _ isOn: Bool) -> Effect<SettingsMessage> {
        guard let instant, !state.isInstantBusy, state.isInstant != isOn, !isOn || state.hasMessages == true else {
            return .none
        }
        state.isInstantBusy = true
        state.instantError = nil
        return .run { [client] send in
            await send(.instant(attempt {
                if isOn {
                    try await instant.enable(client)
                } else {
                    await instant.disable(client)
                }
                return isOn
            }))
        }
    }

    /// The user can take the permission back in the settings of the system.
    private func checkPermission() -> Effect<SettingsMessage> {
        .run(id: "permission") { [notifier] send in
            await send(.permission(notifier?.authorize() ?? false))
        }
    }
}
