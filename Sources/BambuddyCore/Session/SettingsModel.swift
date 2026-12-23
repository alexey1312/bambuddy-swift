import BambuddyAPI
import ReflexKit

public enum SettingsAction: Sendable {
    case signOut
}

public enum SettingsMessage: Sendable {
    case appeared
    case version(String?)
    case account(String?)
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
}

public final class SettingsModel: ScreenModel<SettingsState, SettingsAction, SettingsMessage> {
    private let client: BambuddyClient
    private let onSignOut: @MainActor @Sendable () -> Void

    init(session: SavedSession, client: BambuddyClient, onSignOut: @escaping @MainActor @Sendable () -> Void) {
        self.client = client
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
        case .message(.appeared):
            let hasAccount = state.access == .account
            return .run(id: "load") { [client] send in
                await send(.version(try? client.serverVersion()))
                if hasAccount {
                    await send(.account(try? client.accountName()))
                }
            }
        case let .message(.version(version)): state.serverVersion = version
        case let .message(.account(name)): state.account = name
        }
        return .none
    }
}
