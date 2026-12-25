import BambuddyAPI
import ReflexKit

public enum QueueAction: Sendable {
    case refresh
    case requestStart(Int)
    case confirmStart, cancelStart
    /// Moves an item that waits to a different place among the items that wait.
    case move(id: Int, to: Int)
    case requestRemoval(Int)
    case confirmRemoval
    case cancelRemoval
    case dismissError
}

public enum QueueMessage: Sendable {
    case setVisible(Bool)
    case changed
    case loaded(Result<[QueueItem], APIError>)
    case finished(APIError?, started: Int? = nil)
}

public struct QueueState: Codable, Equatable, Sendable {
    public var items: [QueueItem] = []
    public var hasLoaded = false
    public var isVisible = false
    /// A command is in progress for this item.
    public var busyItem: Int?
    public var removal: Int?
    /// The app asks if the plate is clear before it starts this item.
    public var start: Int?
    /// The items that the server accepted and that do not print yet.
    public var started: [Int] = []
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    public var error: UserError?

    public var printing: [QueueItem] {
        items.filter { $0.status == .printing }
    }

    public var waiting: [QueueItem] {
        items.filter { $0.status == .pending }
    }

    public var startItem: QueueItem? {
        items.first { $0.id == start }
    }

    public var removalItem: QueueItem? {
        items.first { $0.id == removal }
    }
}

public final class QueueModel: ScreenModel<QueueState, QueueAction, QueueMessage> {
    static let interval = 30.0

    private let client: BambuddyClient
    private let clock: any AppClock

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: QueueState())
    }

    override public func update(_ state: inout QueueState, _ event: Event) -> Effect<QueueMessage> {
        switch event {
        case let .action(action):
            return act(&state, action)
        case let .message(.setVisible(isVisible)):
            state.isVisible = isVisible
            return isVisible ? load() : .cancel("load")
        case .message(.changed):
            return state.isVisible && state.busyItem == nil ? load() : .none
        case let .message(.loaded(result)):
            switch result {
            case let .success(items):
                state.items = items
                state.hasLoaded = true
                let ready = state.waiting.filter { !$0.needsManualStart }.map(\.id)
                state.started.removeAll { !ready.contains($0) }
                if state.startItem?.status != .pending {
                    state.start = nil
                }
                if state.error?.kind == .unreachable {
                    state.error = nil
                }
            case let .failure(error):
                state.error = UserError(error)
            }
        case let .message(.finished(error, started)):
            state.busyItem = nil
            if let started, let index = state.items.firstIndex(where: { $0.id == started }) {
                state.items[index].needsManualStart = false
                state.started.append(started)
            }
            state.error = error.map(UserError.init)
            state.successes += error == nil ? 1 : 0
            // The server has the last word, also after a success.
            return load()
        }
        return .none
    }

    private func act(_ state: inout QueueState, _ action: QueueAction) -> Effect<QueueMessage> {
        switch action {
        case .refresh:
            return load()
        case let .requestStart(id):
            let canStart = state.busyItem == nil && state.waiting.contains { $0.id == id && $0.needsManualStart }
            state.start = canStart ? id : nil
        case .cancelStart:
            state.start = nil
        case .confirmStart:
            guard let id = state.start else { return .none }
            state.start = nil
            return perform(&state, id, starts: true) { try await $0.startQueueItem(id) }
        case let .move(id, target):
            var waiting = state.waiting
            guard state.busyItem == nil, let from = waiting.firstIndex(where: { $0.id == id }),
                  waiting.indices.contains(target), from != target
            else { return .none }
            // The same positions stay in use: other printers have items between them.
            let positions = waiting.map(\.position).sorted()
            waiting.insert(waiting.remove(at: from), at: target)
            let isUsable = Set(positions).count == positions.count
            for index in waiting.indices {
                waiting[index].position = isUsable ? positions[index] : index + 1
            }
            state.items = state.printing + waiting
            let order = waiting.map { (id: $0.id, position: $0.position) }
            return perform(&state, id) { try await $0.reorderQueue(order) }
        case let .requestRemoval(id):
            state.removal = state.waiting.contains { $0.id == id } ? id : nil
        case .cancelRemoval:
            state.removal = nil
        case .confirmRemoval:
            guard let id = state.removal else { return .none }
            state.removal = nil
            return perform(&state, id) { try await $0.removeQueueItem(id) }
        case .dismissError:
            state.error = nil
        }
        return .none
    }

    private func perform(
        _ state: inout QueueState, _ id: Int, starts: Bool = false,
        _ command: @escaping @Sendable (BambuddyClient) async throws -> Void,
    ) -> Effect<QueueMessage> {
        guard state.busyItem == nil else { return .none }
        state.busyItem = id
        state.error = nil
        return .merge(.cancel("load"), .run(id: "command") { [client] send in
            switch await attempt({ try await command(client) }) {
            case .success: send(.finished(nil, started: starts ? id : nil))
            case let .failure(error): send(.finished(error))
            }
        })
    }

    /// Reads now and then each 30 seconds.
    private func load() -> Effect<QueueMessage> {
        .run(id: "load") { [client, clock] send in
            repeat {
                let result = await attempt { try await client.queue() }
                guard !Task.isCancelled else { return }
                send(.loaded(result))
            } while await (try? clock.sleep(Self.interval)) != nil
        }
    }
}
