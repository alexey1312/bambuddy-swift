import BambuddyAPI
import Foundation
import ReflexKit

/// A filament that ends soon.
public struct Shortage: Codable, Equatable, Sendable, Identifiable {
    public var kind: FilamentKind
    public var color: String?
    public var grams: Double
    /// The full days until the last spool is empty.
    public var days: Int

    public var id: String {
        kind.key
    }

    /// Below this number of days, the interface shows a warning.
    public static let urgentDays = 7
    static let window = 30.0
    /// One large print on the first day does not mean the same use on each day.
    static let shortest = 7.0
    private static let day = 86400.0

    /// The filaments that end within the window, the first one first.
    ///
    /// - Parameter spools: All spools. The archived ones count for the rate only.
    public static func find(uses: [SpoolUse], spools: [Spool], now: Date) -> [Shortage] {
        let recent = uses.filter { now.timeIntervalSince($0.date) <= window * day }
        guard let first = uses.map(\.date).min() else { return [] }
        let days = min(max(now.timeIntervalSince(first) / day, shortest), window)
        let kinds = Dictionary(spools.map { ($0.id, FilamentKind($0).key) }) { first, _ in first }
        var used: [String: Double] = [:]
        for use in recent {
            if let key = kinds[use.spool] {
                used[key, default: 0] += use.grams
            }
        }
        return Dictionary(grouping: spools.filter { !$0.isArchived }) { FilamentKind($0).key }
            .compactMap { key, spools -> Shortage? in
                guard let grams = used[key], grams > 0, let spool = spools.first else { return nil }
                let rest = spools.map(\.remainingGrams).reduce(0, +)
                let left = rest / (grams / days)
                guard left <= window else { return nil }
                return Shortage(kind: FilamentKind(spool), color: spool.color, grams: rest, days: Int(left))
            }
            .sorted { ($0.days, $0.id) < ($1.days, $1.id) }
    }
}

public enum StockAction: Sendable {
    /// Puts a filament of the forecast on the shopping list.
    case addToList(String)
    case setBought(Int, Bool)
    case removeItem(Int)
    case dismissStockError
}

public enum StockMessage: Sendable {
    case load
    case loaded(uses: [SpoolUse], spools: [Spool])
    case list([ShoppingItem])
    case changed(Result<ShoppingItem, APIError>)
    case removed(Int, Result<Bool, APIError>)
}

public struct StockState: Codable, Equatable, Sendable {
    public init() {}

    public var shortages: [Shortage] = []
    public var items: [ShoppingItem] = []
    /// The account can read the shopping list.
    public var hasList = false
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    public var isBusy = false
    public var error: UserError?

    /// The filaments that end soon and that nobody plans to buy.
    public var open: [Shortage] {
        let known = Set(items.map(\.kind.key))
        return shortages.filter { !known.contains($0.id) }
    }
}

/// The forecast of the filament and the shopping list of the server.
public final class StockModel: ScreenModel<StockState, StockAction, StockMessage> {
    var onForecast: (@MainActor ([Shortage]) -> Void)?

    private let client: BambuddyClient
    private let clock: any AppClock

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: StockState())
    }

    override public func update(_ state: inout StockState, _ event: Event) -> Effect<StockMessage> {
        switch event {
        case .message(.load): return load()
        case let .message(.loaded(uses, spools)):
            state.shortages = Shortage.find(uses: uses, spools: spools, now: clock.now())
        case let .message(.list(items)):
            state.items = items
            state.hasList = true
        case let .message(.changed(result)):
            state.isBusy = false
            switch result {
            case let .success(item):
                state.successes += 1
                if let index = state.items.firstIndex(where: { $0.id == item.id }) {
                    state.items[index] = item
                } else {
                    state.items.insert(item, at: 0)
                }
                // A read that started before the change has the old list.
                return load()
            case let .failure(error): state.error = UserError(error)
            }
        case let .message(.removed(id, result)):
            state.isBusy = false
            switch result {
            case .success:
                state.items.removeAll { $0.id == id }
                state.successes += 1
                return load()
            case let .failure(error): state.error = UserError(error)
            }
        case .action(.dismissStockError): state.error = nil
        case let .action(action):
            guard !state.isBusy, state.hasList else { return .none }
            return change(&state, action)
        }
        return .none
    }

    override public func stateDidChange(from old: StockState, to new: StockState) {
        if old.shortages != new.shortages {
            onForecast?(new.shortages)
        }
    }

    private func change(_ state: inout StockState, _ action: StockAction) -> Effect<StockMessage> {
        let client = client
        let work: @Sendable () async -> StockMessage
        switch action {
        case let .addToList(key):
            guard let kind = state.open.first(where: { $0.id == key })?.kind else { return .none }
            work = { await .changed(attempt { try await client.addToShoppingList(kind) }) }
        case let .setBought(id, isBought):
            work = { await .changed(attempt { try await client.setBought(isBought, item: id) }) }
        case let .removeItem(id):
            work = { await .removed(id, attempt {
                try await client.removeFromShoppingList(id)
                return true
            }) }
        case .dismissStockError: return .none
        }
        state.isBusy = true
        state.error = nil
        return .run(id: "change") { send in await send(work()) }
    }

    /// An account without these permissions sees no forecast. That is not an error.
    private func load() -> Effect<StockMessage> {
        .run(id: "load") { [client] send in
            if let uses = try? await client.spoolUses(), let spools = try? await client.allSpools() {
                send(.loaded(uses: uses, spools: spools))
            }
            if let items = try? await client.shoppingList() {
                send(.list(items))
            }
        }
    }
}
