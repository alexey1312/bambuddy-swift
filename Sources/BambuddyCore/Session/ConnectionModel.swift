import BambuddyAPI
import ReflexKit

public enum ConnectionAction: Sendable {
    case setAddress(String)
    case setName(String)
    case connect
    case selectMethod(ConnectionState.Method)
    case setUsername(String)
    case setPassword(String)
    case setKey(String)
    case signIn
    case setCode(String)
    case verifyCode
    case back
    case startDemo
    /// The Apple TV shows its code while the screen is visible.
    case showCode(Bool)
}

public enum ConnectionMessage: Sendable {
    case status(Result<AuthStatus, APIError>)
    case login(Result<LoginResult, APIError>)
    case key(Result<String, APIError>)
    case pairing(PairingEvent?)
}

public struct ConnectionState: Equatable, Sendable {
    public enum Step: String, Codable, Sendable {
        case address, credentials, code
    }

    public enum Method: String, Codable, Sendable, CaseIterable {
        case password, apiKey
    }

    public var step = Step.address
    public var address: String
    /// The name of the server. It can be empty.
    public var name = ""
    public var method = Method.password
    public var username = ""
    public var password = ""
    public var key = ""
    public var code = ""
    public var isBusy = false
    public var error: UserError?
    /// The server ended the last session.
    public var sessionEnded: Bool
    /// The code for the camera of a phone.
    public var offer: PairingOffer?
    var server: ServerAddress?
    var challenge: CodeChallenge?

    /// The address is public and has no encryption.
    public var isExposed: Bool {
        ServerAddress(address)?.isExposed ?? false
    }

    public var serverName: String {
        SavedSession.name(from: name) ?? server?.shortName ?? address
    }

    public var host: String {
        ServerAddress(address)?.host ?? ""
    }

    /// The server is a device in a network of Tailscale, or it can be one: its name gave no answer.
    public var offersTailnet: Bool {
        guard let server = ServerAddress(address) else { return false }
        return server.isTailnet || server.isName && error?.kind == .unreachable
    }

    public var canContinue: Bool {
        guard !isBusy else { return false }
        return switch step {
        case .address: !address.isEmpty
        case .credentials: method == .apiKey ? !key.isEmpty : !username.isEmpty && !password.isEmpty
        case .code: !code.isEmpty
        }
    }
}

/// Finds the server, then asks only for what this server needs.
public final class ConnectionModel: ScreenModel<ConnectionState, ConnectionAction, ConnectionMessage> {
    static let request = "request"
    static let pairing = "pairing"

    /// nil when the platform has no Tailscale inside the app.
    public let tailnet: TailnetModel?
    private let services: AppServices
    private let onSignIn: @MainActor (SavedSession) -> Void

    init(
        services: AppServices, address: String, name: String?, sessionEnded: Bool,
        onSignIn: @escaping @MainActor (SavedSession) -> Void,
    ) {
        self.services = services
        self.onSignIn = onSignIn
        tailnet = services.tailnet.map { TailnetModel(access: $0, open: services.open) }
        super.init(initialState: ConnectionState(
            address: address, name: name ?? "", sessionEnded: sessionEnded,
        ))
        tailnet?.onJoin = { [weak self] in self?.send(.connect) }
    }

    override public func close() {
        super.close()
        tailnet?.close()
    }

    override public func update(_ state: inout ConnectionState, _ event: Event) -> Effect<ConnectionMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    private func act(_ state: inout ConnectionState, _ action: ConnectionAction) -> Effect<ConnectionMessage> {
        switch action {
        case let .setAddress(text):
            state.address = text
            state.error = nil
        case let .setName(text): state.name = text
        case let .setUsername(text): state.username = text
        case let .setPassword(text): state.password = text
        case let .setKey(text): state.key = text
        case let .setCode(text): state.code = text
        case let .selectMethod(method):
            state.method = method
            state.error = nil
        case .connect: return connect(&state)
        case .signIn: return signIn(&state)
        case .verifyCode: return verifyCode(&state)
        case .back:
            state.step = state.step == .code ? .credentials : .address
            state.isBusy = false
            state.error = nil
            state.password = ""
            state.code = ""
            state.challenge = nil
            return .cancel(Self.request)
        case let .showCode(isVisible):
            state.offer = nil
            guard isVisible, let host = services.pairingHost else { return .cancel(Self.pairing) }
            let transport = services.transport
            return .run(id: Self.pairing) { send in
                for await event in host.listen(check: { await Self.check($0, transport) }) {
                    send(.pairing(event))
                }
                send(.pairing(nil))
            }
        case .startDemo:
            guard let address = ServerAddress("http://demo.local") else { return .none }
            return .run { [onSignIn] _ in
                onSignIn(SavedSession(address: address, credential: Credential.none, isDemo: true))
            }
        }
        return .none
    }

    private func connect(_ state: inout ConnectionState) -> Effect<ConnectionMessage> {
        guard !state.isBusy else { return .none }
        guard let server = ServerAddress(state.address) else {
            state.error = UserError(.address)
            return .none
        }
        state.server = server
        state.error = nil
        state.isBusy = true
        let client = client(server, .none)
        return .run(id: Self.request) { send in
            await send(.status(attempt { try await client.authStatus() }))
        }
    }

    private func signIn(_ state: inout ConnectionState) -> Effect<ConnectionMessage> {
        guard state.canContinue, state.step == .credentials, let server = state.server else { return .none }
        state.error = nil
        state.isBusy = true
        switch state.method {
        case .password:
            let client = client(server, .none)
            let (username, password) = (state.username, state.password)
            return .run(id: Self.request) { send in
                await send(.login(attempt { try await client.login(username: username, password: password) }))
            }
        case .apiKey:
            let key = state.key.trimmingCharacters(in: .whitespacesAndNewlines)
            let client = client(server, .apiKey(key))
            return .run(id: Self.request) { send in
                await send(.key(attempt {
                    _ = try await client.printers()
                    return key
                }))
            }
        }
    }

    private func verifyCode(_ state: inout ConnectionState) -> Effect<ConnectionMessage> {
        guard state.canContinue, let server = state.server, let challenge = state.challenge else { return .none }
        state.error = nil
        state.isBusy = true
        let code = state.code.filter { !$0.isWhitespace }
        // An authenticator code has six digits. Each other text is a backup code.
        let method = code.count == 6 && code.allSatisfy(\.isNumber) ? "totp" : "backup"
        let client = client(server, .none)
        return .run(id: Self.request) { send in
            await send(.login(attempt {
                try await client.verifyCode(code, method: method, challenge: challenge)
            }))
        }
    }

    private func handle(_ state: inout ConnectionState, _ message: ConnectionMessage) -> Effect<ConnectionMessage> {
        if case let .pairing(event) = message {
            switch event {
            case let .offer(offer): state.offer = offer
            case let .signedIn(session): return .run { [onSignIn] _ in onSignIn(session) }
            case nil: state.offer = nil
            }
            return .none
        }
        state.isBusy = false
        guard let server = state.server else { return .none }
        switch message {
        case let .status(.success(status)):
            guard status.isEnabled else {
                return finish(state, server, Credential.none)
            }
            state.step = .credentials
        case let .login(.success(.signedIn(token))):
            state.password = ""
            return finish(state, server, .token(token))
        case let .login(.success(.needsCode(challenge))):
            state.password = ""
            state.challenge = challenge
            state.step = .code
        case let .key(.success(key)):
            return finish(state, server, .apiKey(key))
        case let .login(.failure(error)):
            state.password = ""
            state.code = ""
            state.error = UserError(error)
        case let .status(.failure(error)), let .key(.failure(error)):
            state.error = UserError(error)
        case .pairing: break
        }
        return .none
    }

    /// The Apple TV asks the server itself, because the address of a phone can be useless for it.
    private static func check(_ session: SavedSession, _ transport: any BambuddyTransport) async -> PairingAnswer {
        guard let credential = session.credential, !session.isDemo else { return .refused }
        let client = BambuddyClient(address: session.address, credential: credential, transport: transport)
        do {
            _ = try await client.printers()
            return .accepted
        } catch APIError.unauthorized, APIError.forbidden {
            return .refused
        } catch {
            return .unreachable
        }
    }

    private func finish(
        _ state: ConnectionState, _ server: ServerAddress, _ credential: Credential,
    ) -> Effect<ConnectionMessage> {
        let session = SavedSession(address: server, credential: credential, name: SavedSession.name(from: state.name))
        return .run { [onSignIn] _ in onSignIn(session) }
    }

    private func client(_ server: ServerAddress, _ credential: Credential) -> BambuddyClient {
        BambuddyClient(address: server, credential: credential, transport: services.transport)
    }
}
