import BambuddyAPI
import ReflexKit

public enum SettingsAction: Sendable {
    case signOut
    case selectLanguage(Language)
    case setMessages(Bool)
}

public enum SettingsMessage: Sendable {
    case appeared
    case version(String?)
    case account(String?)
    /// The decision of the user about the permission of the system.
    case permission(Bool)
}

public struct SettingsState: Codable, Equatable, Sendable {
    public enum Access: String, Codable, Sendable {
        case open, account, apiKey, demo
    }

    public var serverName: String
    public var address: String
    public var access: Access
    public var account: String?
    public var serverVersion: String?
    public var language: Language
    /// nil when the platform shows no messages.
    public var hasMessages: Bool?
    /// The system does not permit messages from this app.
    public var isRefused = false
}

public final class SettingsModel: ScreenModel<SettingsState, SettingsAction, SettingsMessage> {
    private let client: BambuddyClient
    private let preferences: any PreferenceStore
    private let notifier: (any PrintNotifier)?
    private let onSignOut: @MainActor @Sendable () -> Void
    var onLanguage: (@MainActor (Language) -> Void)?

    init(
        session: SavedSession, client: BambuddyClient, preferences: any PreferenceStore, notifier: (any PrintNotifier)?,
        onSignOut: @escaping @MainActor @Sendable () -> Void,
    ) {
        self.client = client
        self.preferences = preferences
        self.notifier = notifier
        self.onSignOut = onSignOut
        let access: SettingsState.Access = if session.isDemo {
            .demo
        } else {
            switch session.credential {
            case .token: .account
            case .apiKey: .apiKey
            case .some(.none), nil: .open
            }
        }
        super.init(initialState: SettingsState(
            serverName: session.address.displayName, address: session.address.text, access: access,
            language: preferences.loadLanguage(), hasMessages: notifier == nil ? nil : preferences.loadMessages(),
        ))
    }

    override public func update(_ state: inout SettingsState, _ event: Event) -> Effect<SettingsMessage> {
        switch event {
        case .action(.signOut):
            let endsSession = state.access == .account
            return .run { [client, onSignOut] _ in
                if endsSession {
                    // The sign-out on this device does not wait for the server. An error here changes nothing.
                    Task.detached { try? await client.logout() }
                }
                onSignOut()
            }
        case let .action(.selectLanguage(language)):
            guard state.language != language else { return .none }
            state.language = language
            return .run { [weak self] _ in self?.onLanguage?(language) }
        case let .action(.setMessages(isOn)):
            guard state.hasMessages != nil else { return .none }
            state.isRefused = false
            state.hasMessages = isOn
            preferences.saveMessages(isOn)
            return isOn ? checkPermission() : .cancel("permission")
        case let .message(.permission(isGiven)):
            guard !isGiven else { return .none }
            state.hasMessages = false
            state.isRefused = true
            preferences.saveMessages(false)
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

    /// The user can take the permission back in the settings of the system.
    private func checkPermission() -> Effect<SettingsMessage> {
        .run(id: "permission") { [notifier] send in
            await send(.permission(notifier?.authorize() ?? false))
        }
    }
}
