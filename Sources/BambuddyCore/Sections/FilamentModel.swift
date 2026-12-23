import BambuddyAPI
import ReflexKit

public enum FilamentAction: Sendable {
    case refresh
    case showLowOnly(Bool)
    case search(String)
}

public enum FilamentMessage: Sendable {
    case setVisible(Bool)
    case changed
    case loaded(Result<[Spool], APIError>)
    case limit(Double)
}

public struct FilamentState: Codable, Equatable, Sendable {
    public var spools: [Spool] = []
    public var hasLoaded = false
    public var isVisible = false
    public var isLowOnly = false
    public var query = ""
    /// The limit of the server in percent, for spools without their own limit.
    public var lowLimit = Spool.defaultLowPercent
    public var error: UserError?

    public func isLow(_ spool: Spool) -> Bool {
        spool.isLow(serverLimit: lowLimit)
    }

    public var lowCount: Int {
        spools.count(where: isLow)
    }

    /// The spools for the screen: with the least filament first when the user wants only the low ones.
    public var visible: [Spool] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        let found = spools.filter { spool in
            guard !isLowOnly || isLow(spool) else { return false }
            guard !text.isEmpty else { return true }
            return [spool.material, spool.subtype, spool.brand, spool.colorName, spool.place]
                .contains { $0?.lowercased().contains(text) ?? false }
        }
        return isLowOnly ? found.sorted { $0.remainingPart < $1.remainingPart } : found
    }
}

public final class FilamentModel: ScreenModel<FilamentState, FilamentAction, FilamentMessage> {
    private let client: BambuddyClient

    init(client: BambuddyClient) {
        self.client = client
        super.init(initialState: FilamentState())
    }

    override public func update(_ state: inout FilamentState, _ event: Event) -> Effect<FilamentMessage> {
        switch event {
        case .action(.refresh): return load()
        case let .action(.showLowOnly(isLowOnly)): state.isLowOnly = isLowOnly
        case let .action(.search(text)): state.query = text
        case let .message(.setVisible(isVisible)):
            state.isVisible = isVisible
            return isVisible ? load() : .none
        case .message(.changed):
            return state.isVisible ? load() : .none
        case let .message(.loaded(.success(spools))):
            state.spools = spools
            state.hasLoaded = true
            state.error = nil
        case let .message(.loaded(.failure(error))):
            state.error = UserError(error)
        case let .message(.limit(limit)):
            state.lowLimit = limit
        }
        return .none
    }

    private func load() -> Effect<FilamentMessage> {
        .run(id: "load") { [client] send in
            await send(.loaded(attempt { try await client.spools() }))
            // An account without this permission keeps the usual limit.
            if let limit = try? await client.lowStockLimit() {
                send(.limit(limit))
            }
        }
    }
}
