import BambuddyAPI
import ReflexKit

/// An account next to an API key. The app uses it only for what no key can do. It never has the password.
public struct SavedAccount: Codable, Equatable, Sendable {
    public var address: ServerAddress
    public var username: String
    /// nil after the server ended the session. The name stays for the next sign-in.
    public var token: String?
    /// The device asks for Face ID, Touch ID or its code before the app uses the account.
    public var isLocked = false

    public init(address: ServerAddress, username: String, token: String?, isLocked: Bool = false) {
        self.address = address
        self.username = username
        self.token = token
        self.isLocked = isLocked
    }
}

/// Face ID, Touch ID or the code of the device.
@MainActor
public protocol DeviceLock: Sendable {
    var isAvailable: Bool { get }
    func confirm() async -> Bool
}

public enum AccountAction: Sendable {
    case setUsername(String), setPassword(String)
    case signIn
    case setAuthenticatorCode(String)
    case verify
    case cancel
    case setLock(Bool)
    case forget
}

public enum AccountMessage: Sendable {
    /// A function needs an account with this right.
    case request(AccountRights.Right)
    /// The function does not need the account now. The next one asks for Face ID again.
    case release
    /// The server refused the session during the work.
    case expired
    case unlocked(Bool)
    case login(Result<LoginResult, APIError>)
    case checked(Result<AccountRights, APIError>, token: String, isNew: Bool)
    case lock(Bool, isConfirmed: Bool)
}

/// The answer to `AccountMessage.request`.
enum AccountAnswer: Sendable {
    case ready(BambuddyClient, AccountRights)
    case signIn, noRight, refused, cancelled
    case failed(APIError)
}

public struct AccountState: Equatable, Sendable {
    public enum Step: String, Codable, Sendable {
        case closed, credentials, code
    }

    public var step = Step.closed
    public var username = ""
    public var password = Secret()
    public var code = Secret()
    public var isBusy = false
    public var error: UserError?
    /// The server ended the last session of the account.
    public var isExpired = false
    /// The name of the remembered account.
    public var account: String?
    public var isLocked = false
    public var canLock = false
    var challenge: CodeChallenge?

    public var canContinue: Bool {
        guard !isBusy else { return false }
        return switch step {
        case .closed: false
        case .credentials: !username.isEmpty && !password.isEmpty
        case .code: !code.isEmpty
        }
    }
}

public final class AccountModel: ScreenModel<AccountState, AccountAction, AccountMessage> {
    private static let work = "account"

    var onAnswer: (@MainActor (AccountAnswer) -> Void)?
    private let address: ServerAddress
    private let services: AppServices
    private var saved: SavedAccount?
    private var isUnlocked = false
    private var right = AccountRights.Right.createPrinter

    init(address: ServerAddress, services: AppServices) {
        self.address = address
        self.services = services
        saved = services.store.loadAccount().flatMap { $0.address == address ? $0 : nil }
        var state = AccountState()
        Self.show(saved, in: &state, services)
        super.init(initialState: state)
    }

    override public func update(_ state: inout AccountState, _ event: Event) -> Effect<AccountMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    private func act(_ state: inout AccountState, _ action: AccountAction) -> Effect<AccountMessage> {
        switch action {
        case let .setUsername(text): state.username = text
        case let .setPassword(text): state.password = Secret(text)
        case let .setAuthenticatorCode(text): state.code = Secret(text)
        case .signIn:
            guard state.step == .credentials, state.canContinue else { return .none }
            state.isBusy = true
            state.error = nil
            let (name, password, client) = (state.username, state.password, client(nil))
            return .run(id: Self.work) { send in
                await send(.login(attempt { try await client.login(username: name, password: password.value) }))
            }
        case .verify:
            guard state.step == .code, state.canContinue, let challenge = state.challenge else { return .none }
            state.isBusy = true
            state.error = nil
            let code = state.code.value.filter { !$0.isWhitespace }
            let client = client(nil)
            return .run(id: Self.work) { send in
                await send(.login(attempt {
                    try await client.verifyCode(code, method: CodeChallenge.method(for: code), challenge: challenge)
                }))
            }
        case .cancel:
            guard state.step != .closed else { return .none }
            closeForm(&state)
            return .merge(.cancel(Self.work), answer(.cancelled))
        case let .setLock(isOn):
            guard saved != nil, let lock = services.lock, state.isLocked != isOn else { return .none }
            return .run(id: "lock") { send in await send(.lock(isOn, isConfirmed: lock.confirm())) }
        case .forget:
            if let token = saved?.token {
                Self.end(client(token))
            }
            save(nil, &state)
            isUnlocked = false
            closeForm(&state)
            return .cancel(Self.work)
        }
        return .none
    }

    private func handle(_ state: inout AccountState, _ message: AccountMessage) -> Effect<AccountMessage> {
        switch message {
        case let .request(right):
            self.right = right
            guard let token = saved?.token else { return openForm(&state) }
            guard saved?.isLocked == true, !isUnlocked else { return check(token, isNew: false) }
            return .run(id: Self.work) { [lock = services.lock] send in
                await send(.unlocked(lock?.confirm() ?? false))
            }
        case let .unlocked(isConfirmed):
            guard isConfirmed, let token = saved?.token else { return answer(.refused) }
            isUnlocked = true
            return check(token, isNew: false)
        case .release:
            isUnlocked = false
            closeForm(&state)
            return .cancel(Self.work)
        case .expired:
            return expire(&state)
        case let .login(.success(.needsCode(challenge))):
            state.isBusy = false
            state.password = Secret()
            state.challenge = challenge
            state.step = .code
        case let .login(.success(.signedIn(token))):
            state.password = Secret()
            return check(token, isNew: true)
        case let .login(.failure(error)):
            state.isBusy = false
            state.password = Secret()
            state.code = Secret()
            state.error = UserError(error)
        case let .checked(result, token, isNew): return finish(&state, result, token, isNew)
        case let .lock(isOn, isConfirmed):
            guard isConfirmed, var account = saved else { return .none }
            account.isLocked = isOn
            save(account, &state)
        }
        return .none
    }

    // MARK: Rights

    private func check(_ token: String, isNew: Bool) -> Effect<AccountMessage> {
        let client = client(token)
        return .run(id: Self.work) { send in
            await send(.checked(attempt { try await client.rights() }, token: token, isNew: isNew))
        }
    }

    private func finish(
        _ state: inout AccountState, _ result: Result<AccountRights, APIError>, _ token: String, _ isNew: Bool,
    ) -> Effect<AccountMessage> {
        state.isBusy = false
        switch result {
        case let .success(rights) where rights.allows(right):
            if isNew {
                let name = state.username.trimmingCharacters(in: .whitespacesAndNewlines)
                let isLocked = saved?.username == name && saved?.isLocked == true
                save(SavedAccount(address: address, username: name, token: token, isLocked: isLocked), &state)
                isUnlocked = true
            }
            closeForm(&state)
            return answer(.ready(client(token), rights))
        case .success:
            if isNew {
                Self.end(client(token))
            }
            closeForm(&state)
            return answer(.noRight)
        case .failure(.unauthorized) where !isNew: return expire(&state)
        case let .failure(error):
            guard isNew else { return answer(.failed(error)) }
            Self.end(client(token))
            state.step = .credentials
            state.error = UserError(error)
            return .none
        }
    }

    private func expire(_ state: inout AccountState) -> Effect<AccountMessage> {
        if var account = saved {
            account.token = nil
            save(account, &state)
        }
        let effect = openForm(&state)
        state.isExpired = true
        return effect
    }

    // MARK: Form

    private func openForm(_ state: inout AccountState) -> Effect<AccountMessage> {
        closeForm(&state)
        state.step = .credentials
        state.username = saved?.username ?? ""
        return answer(.signIn)
    }

    private func closeForm(_ state: inout AccountState) {
        var next = AccountState()
        Self.show(saved, in: &next, services)
        state = next
    }

    private func save(_ account: SavedAccount?, _ state: inout AccountState) {
        saved = account
        services.store.saveAccount(account)
        Self.show(account, in: &state, services)
    }

    private static func show(_ account: SavedAccount?, in state: inout AccountState, _ services: AppServices) {
        state.account = account?.username
        state.isLocked = account?.isLocked ?? false
        state.canLock = services.lock?.isAvailable ?? false
    }

    private func answer(_ answer: AccountAnswer) -> Effect<AccountMessage> {
        .run { [weak self] _ in self?.onAnswer?(answer) }
    }

    private func client(_ token: String?) -> BambuddyClient {
        BambuddyClient(
            address: address, credential: token.map(Credential.token) ?? .none, transport: services.transport,
        )
    }

    /// The device forgets the session at once. An error of the server changes nothing.
    static func end(_ client: BambuddyClient) {
        Task.detached { try? await client.logout() }
    }
}

extension CodeChallenge {
    /// An authenticator code has six digits. Each other text is a backup code.
    static func method(for code: String) -> String {
        code.count == 6 && code.allSatisfy(\.isNumber) ? "totp" : "backup"
    }
}
