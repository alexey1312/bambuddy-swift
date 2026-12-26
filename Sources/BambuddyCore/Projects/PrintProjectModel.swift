import BambuddyAPI
import Foundation
import ReflexKit

public enum PrintProjectAction: Sendable {
    /// The history opens the choice for its print.
    case choose(ArchivedPrint)
    /// The server does not tell the old project of an item, and it cannot remove the item from it.
    case chooseQueued(QueueItem)
    case select(Int)
    /// The print leaves its old project.
    case confirmMove, cancelMove
    case removeFromProject
    case close
}

public enum PrintProjectMessage: Sendable {
    case loaded(Result<[Project], APIError>)
    case rights(ProjectRights)
    case sent(project: Int?, Result<Bool, APIError>)
}

public struct PrintProjectState: Codable, Equatable, Sendable {
    /// The choice is open while this has a value.
    public var print: ArchivedPrint?
    /// Or an item of the queue.
    public var item: QueueItem?
    /// nil before the first answer.
    public var projects: [Project]?
    /// The project that takes the print from the old one after a confirmation.
    public var moveTo: Int?
    public var canChange = true
    public var isSending = false
    /// The server changed nothing: the account may not change this print.
    public var isRefused = false
    public var error: UserError?
    public var successes = 0

    public init() {}

    public var isOpen: Bool {
        print != nil || item != nil
    }

    public var name: String {
        print?.name ?? item?.name ?? ""
    }
}

/// Puts an old print or an item of the queue in a project.
public final class PrintProjectModel: ScreenModel<PrintProjectState, PrintProjectAction, PrintProjectMessage> {
    var onMoved: (@MainActor (_ print: Int, _ project: Project?) -> Void)?

    private let client: BambuddyClient

    init(client: BambuddyClient) {
        self.client = client
        super.init(initialState: PrintProjectState())
    }

    override public func update(_ state: inout PrintProjectState, _ event: Event) -> Effect<PrintProjectMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.loaded(.success(projects))):
            state.projects = projects
                .filter { !$0.isTemplate && ($0.status == .active || $0.id == state.print?.projectID) }
        case let .message(.loaded(.failure(error))): state.error = UserError(error)
        case let .message(.rights(rights)): state.canChange = rights.changes
        case let .message(.sent(id, .success(isChanged))):
            state.isSending = false
            guard isChanged, state.isOpen else {
                state.isRefused = true
                return .none
            }
            let print = state.print
            let project = state.projects?.first { $0.id == id }
            clear(&state)
            state.successes += 1
            return print.map { print in .run { [weak self] _ in self?.onMoved?(print.id, project) } } ?? .none
        case let .message(.sent(_, .failure(error))):
            state.isSending = false
            state.error = UserError(error)
        }
        return .none
    }

    private func act(_ state: inout PrintProjectState, _ action: PrintProjectAction) -> Effect<PrintProjectMessage> {
        guard !state.isSending else { return .none }
        switch action {
        case let .choose(print):
            clear(&state)
            state.print = print
            return load()
        case let .chooseQueued(item):
            clear(&state)
            state.item = item
            return load()
        case let .select(id):
            guard state.isOpen, state.print?.projectID != id, state.canChange,
                  state.projects?.contains(where: { $0.id == id }) == true else { return .none }
            guard state.print?.projectID == nil else {
                state.moveTo = id
                return .none
            }
            return add(&state, to: id)
        case .confirmMove:
            guard let id = state.moveTo else { return .none }
            return add(&state, to: id)
        case .cancelMove: state.moveTo = nil
        case .removeFromProject:
            guard let print = state.print, let project = print.projectID, state.canChange else { return .none }
            begin(&state)
            return .run(id: "send") { [client] send in
                let result = await attempt { try await client.removePrint(print.id, fromProject: project) }
                send(.sent(project: nil, result))
            }
        case .close:
            clear(&state)
            return .cancel("load")
        }
        return .none
    }

    private func add(_ state: inout PrintProjectState, to project: Int) -> Effect<PrintProjectMessage> {
        let (print, item) = (state.print?.id, state.item?.id)
        begin(&state)
        return .run(id: "send") { [client] send in
            await send(.sent(project: project, attempt {
                if let print {
                    try await client.addPrint(print, toProject: project)
                } else if let item {
                    try await client.addQueueItem(item, toProject: project)
                } else {
                    false
                }
            }))
        }
    }

    private func load() -> Effect<PrintProjectMessage> {
        .run(id: "load") { [client] send in
            await send(.loaded(attempt { try await client.projects() }))
            if let rights = try? await client.rights() {
                send(.rights(ProjectRights(rights)))
            }
        }
    }

    private func begin(_ state: inout PrintProjectState) {
        state.moveTo = nil
        state.isSending = true
        state.isRefused = false
        state.error = nil
    }

    private func clear(_ state: inout PrintProjectState) {
        let (successes, canChange) = (state.successes, state.canChange)
        state = PrintProjectState()
        state.successes = successes
        state.canChange = canChange
    }
}
