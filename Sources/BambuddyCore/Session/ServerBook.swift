import BambuddyAPI

/// A server that this device knows.
public struct SavedServer: Codable, Equatable, Sendable {
    public var session: SavedSession
    /// The account next to an API key, while a different server is open.
    public var account: SavedAccount?

    public init(session: SavedSession, account: SavedAccount? = nil) {
        self.session = session
        self.account = account
    }
}

/// A server for a list on the screen. It has no secret.
public struct ServerEntry: Codable, Equatable, Sendable, Identifiable {
    /// The address. Two entries never have the same one.
    public var id: String
    public var title: String
    /// false when the server ended the session.
    public var hasSession: Bool

    init(_ session: SavedSession) {
        id = session.address.text
        title = session.title
        hasSession = session.credential != nil
    }
}

/// The servers of this device. The session of the open one is also the session of the widgets and the extensions.
@MainActor
struct ServerBook {
    let services: AppServices

    private var store: any SessionStore {
        services.store
    }

    var entries: [ServerEntry] {
        store.loadServers().map { ServerEntry($0.session) }
    }

    func session(_ address: String) -> SavedSession? {
        store.loadServers().first { $0.session.address.text == address }?.session
    }

    /// An earlier version kept only one server.
    func adoptFirst(_ session: SavedSession?) {
        guard let session, !session.isDemo, self.session(session.address.text) == nil else { return }
        note(session)
    }

    /// Adds the server, or changes its session.
    func note(_ session: SavedSession) {
        guard !session.isDemo else { return }
        change { servers in
            if let index = servers.firstIndex(where: { $0.session.address == session.address }) {
                servers[index].session = session
            } else {
                servers.append(SavedServer(session: session))
            }
        }
    }

    /// The session becomes the one in use. The account of the old server goes to its entry.
    func use(_ session: SavedSession) {
        store.save(session)
        let account = store.loadAccount()
        guard account?.address != session.address else { return }
        if let account {
            var isKept = false
            change { servers in
                guard let index = servers.firstIndex(where: { $0.session.address == account.address }) else { return }
                servers[index].account = account
                isKept = true
            }
            if !isKept {
                end(account)
            }
        }
        store.saveAccount(store.loadServers().first { $0.session.address == session.address }?.account)
    }

    /// The user leaves the open server. The settings end its session.
    func forgetOpen(_ address: ServerAddress) {
        if let account = store.loadAccount() {
            store.saveAccount(nil)
            end(account)
        }
        change { $0.removeAll { $0.session.address == address } }
    }

    /// Removes a server that is not open, and ends its session.
    func remove(_ address: String) {
        guard let server = store.loadServers().first(where: { $0.session.address.text == address }) else { return }
        change { $0.removeAll { $0.session.address.text == address } }
        if let account = server.account {
            end(account)
        }
        // Only the phone that gave its session can end it.
        if case .token = server.session.credential, server.session.isShared != true {
            AccountModel.end(services.client(for: server.session))
        }
    }

    private func end(_ account: SavedAccount) {
        guard let token = account.token else { return }
        AccountModel.end(BambuddyClient(
            address: account.address, credential: .token(token), transport: services.transport,
        ))
    }

    private func change(_ change: (inout [SavedServer]) -> Void) {
        let old = store.loadServers()
        var servers = old
        change(&servers)
        if servers != old {
            store.saveServers(servers)
        }
    }
}
