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
    /// Asks before a task that can start a print.
    case requestTask(TodoTask)
    case confirmTask, cancelTask
}

/// What the app can do for an entry of the list "What to do now".
public enum TodoTask: Codable, Hashable, Sendable {
    case clearPlate(printer: Int)
    case refillPlates(printer: Int)
    case resume(printer: Int)
    case resumeModel(String)

    /// nil when only a hand can help. A print that waits for a start has its own action.
    public init?(_ entry: TodoEntry, in group: TodoGroup) {
        switch (entry.kind, group.printer) {
        case let (.clearPlate, printer?): self = .clearPlate(printer: printer)
        case let (.refillPlates, printer?): self = .refillPlates(printer: printer)
        case let (.lastPrintFailed, printer?): self = .resume(printer: printer)
        case (.lastPrintFailed, nil):
            guard let model = entry.model else { return nil }
            self = .resumeModel(model)
        default: return nil
        }
    }
}

public enum QueueMessage: Sendable {
    case setVisible(Bool)
    case changed
    case loaded(Result<[QueueItem], APIError>)
    case todo([TodoGroup])
    case finished(APIError?, started: Int? = nil, removed: Int? = nil)
    case taskFinished(TodoTask, APIError?)
}

public struct QueueState: Codable, Equatable, Sendable {
    public var items: [QueueItem] = []
    /// What the prints need from a person.
    public var todo: [TodoGroup] = []
    /// The app asks before it does this.
    public var task: TodoTask?
    public var busyTask: TodoTask?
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
    /// The error is from a read of the queue, not from a command.
    var isReadError = false

    public var taskCount: Int {
        todo.reduce(0) { $0 + $1.entries.count }
    }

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
            return state.isVisible && state.busyItem == nil && state.busyTask == nil ? load() : .none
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
                if state.isReadError {
                    state.error = nil
                    state.isReadError = false
                }
            case let .failure(error):
                // The error of a command stays: the person must see it.
                if state.error == nil || state.isReadError {
                    state.error = UserError(error)
                    state.isReadError = true
                }
            }
        case let .message(.todo(groups)): state.todo = groups
        case let .message(.taskFinished(_, error)):
            state.busyTask = nil
            return end(&state, error)
        case let .message(.finished(error, started, removed)):
            state.busyItem = nil
            if let started, let index = state.items.firstIndex(where: { $0.id == started }) {
                state.items[index].needsManualStart = false
                state.started.append(started)
            }
            state.items.removeAll { $0.id == removed }
            return end(&state, error)
        }
        return .none
    }

    private func end(_ state: inout QueueState, _ error: APIError?) -> Effect<QueueMessage> {
        if let error {
            state.error = UserError(error)
            state.isReadError = false
        } else {
            // The error of the other command stays.
            state.successes += 1
        }
        // The server has the last word, also after a success. A hidden queue reads when it opens.
        return state.isVisible ? load() : .none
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
            return perform(&state, id, removes: true) { try await $0.removeQueueItem(id) }
        case .dismissError:
            state.error = nil
        case let .requestTask(task):
            let isKnown = state.todo.contains { group in group.entries.contains { TodoTask($0, in: group) == task } }
            state.task = isKnown && state.busyTask == nil ? task : nil
        case .cancelTask: state.task = nil
        case .confirmTask:
            guard let task = state.task else { return .none }
            state.task = nil
            return perform(&state, task)
        }
        return .none
    }

    private func perform(
        _ state: inout QueueState, _ id: Int, starts: Bool = false, removes: Bool = false,
        _ command: @escaping @Sendable (BambuddyClient) async throws -> Void,
    ) -> Effect<QueueMessage> {
        guard state.busyItem == nil else { return .none }
        state.busyItem = id
        state.error = nil
        return .merge(.cancel("load"), .run(id: "command") { [client] send in
            switch await attempt({ try await command(client) }) {
            case .success: send(.finished(nil, started: starts ? id : nil, removed: removes ? id : nil))
            case let .failure(error): send(.finished(error))
            }
        })
    }

    private func perform(_ state: inout QueueState, _ task: TodoTask) -> Effect<QueueMessage> {
        guard state.busyTask == nil else { return .none }
        state.busyTask = task
        state.error = nil
        return .merge(.cancel("load"), .run(id: "task") { [client] send in
            let result = await attempt {
                switch task {
                case let .clearPlate(printer): try await client.clearPlate(printer)
                case let .refillPlates(printer): try await client.refillPlates(printer)
                case let .resume(printer): try await client.resumeQueue(printer: printer)
                case let .resumeModel(model): try await client.resumeQueue(model: model)
                }
            }
            if case let .failure(error) = result {
                send(.taskFinished(task, error))
            } else {
                send(.taskFinished(task, nil))
            }
        })
    }

    /// Reads now and then each 30 seconds.
    private func load() -> Effect<QueueMessage> {
        .run(id: "load") { [client, clock] send in
            repeat {
                async let todo = try? client.todo()
                let result = await attempt { try await client.queue() }
                // Without an answer the last list stays: the error is above the queue.
                let groups = await todo
                guard !Task.isCancelled else { return }
                send(.loaded(result))
                if let groups {
                    send(.todo(groups))
                }
            } while await (try? clock.sleep(Self.interval)) != nil
        }
    }
}
