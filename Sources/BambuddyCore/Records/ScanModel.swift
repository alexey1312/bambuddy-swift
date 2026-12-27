import BambuddyAPI
import ReflexKit

public enum ScanAction: Sendable {
    case open, close
    /// The camera read a code.
    case readCode(String)
    /// The reader read the number of a tag.
    case readTag(String)
    case report(ScanProblem)
    /// Leaves the result and scans again.
    case again
    /// Asks the server for the last code again.
    case retry
    case search(String)
    case select(Int)
    /// Links the new tag to the selected spool.
    case link
    case confirmMove, cancelMove
    case openSpool
}

public enum ScanMessage: Sendable {
    case found(ScanQuery, Result<[Spool], APIError>)
    case linked(SpoolTag, Int, Result<TagLink, APIError>)
}

public enum ScanQuery: Codable, Equatable, Sendable {
    case label(SpoolLabel)
    case tag(SpoolTag)
}

/// The scanner continues with each of them.
public enum ScanProblem: String, Codable, Sendable {
    case noCamera, noPermission, noReader, readerIsOff
    /// The code is not from a label of the server.
    case otherCode
}

public enum ScanResult: Codable, Equatable, Sendable {
    case spool(Int)
    /// No spool has this tag. The person can select one.
    case newTag(SpoolTag)
    /// The label has a number that the inventory does not have.
    case noSpool(Int)
}

public struct ScanState: Codable, Equatable, Sendable {
    public var isOpen = false
    public var isBusy = false
    public var problem: ScanProblem?
    public var result: ScanResult?
    public var spools: [Spool] = []
    /// What the camera or the reader found last.
    public var query: ScanQuery?
    /// The text above the list of the spools for a new tag.
    public var text = ""
    public var selected: Int?
    /// The label has this address, and it is not the address of the open server.
    public var otherHost: String?
    /// The tag belongs to a different spool.
    public var question: Question?
    public var error: UserError?
    /// Counts the scans and the links that succeeded. The device answers each one with a tap.
    public var successes = 0

    public struct Question: Codable, Equatable, Sendable {
        public var spool: Int
        public var owner: Int
    }

    /// The camera and the reader work.
    public var isScanning: Bool {
        isOpen && !isBusy && result == nil && error == nil
    }

    /// The spools for a new tag.
    public var visible: [Spool] {
        spools.filter { $0.matches(text) }
    }

    public var spool: Spool? {
        guard case let .spool(id) = result else { return nil }
        return spools.first { $0.id == id }
    }
}

/// Finds a spool by the code of its label or by its tag.
public final class ScanModel: ScreenModel<ScanState, ScanAction, ScanMessage> {
    var onOpenSpool: (@MainActor (Int) -> Void)?

    private let client: BambuddyClient
    private let host: String

    init(client: BambuddyClient, host: String) {
        self.client = client
        self.host = host.lowercased()
        super.init(initialState: ScanState())
    }

    override public func update(_ state: inout ScanState, _ event: Event) -> Effect<ScanMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.found(query, .success(spools))):
            state.isBusy = false
            state.spools = spools.filter { !$0.isArchived }
            show(&state, query)
        case let .message(.linked(_, spool, .success(.linked(changed)))):
            state.isBusy = false
            state.spools = state.spools.map { $0.id == changed.id ? changed : $0 }
            state.result = .spool(spool)
            state.successes += 1
        case let .message(.linked(_, spool, .success(.taken(owner)))):
            state.isBusy = false
            state.question = .init(spool: spool, owner: owner)
        case let .message(.found(_, .failure(error))), let .message(.linked(_, _, .failure(error))):
            state.isBusy = false
            state.error = UserError(error)
        }
        return .none
    }

    private func act(_ state: inout ScanState, _ action: ScanAction) -> Effect<ScanMessage> {
        switch action {
        case .open:
            state = ScanState()
            state.isOpen = true
        case .close:
            state = ScanState()
            return .cancel("work")
        case .again:
            guard !state.isBusy else { return .none }
            state = ScanState()
            state.isOpen = true
        case let .report(problem):
            guard state.isScanning else { return .none }
            state.problem = problem
        case let .readCode(text):
            guard state.isScanning else { return .none }
            guard let label = SpoolLabel(text) else {
                state.problem = .otherCode
                return .none
            }
            state.otherHost = label.host == host ? nil : label.host
            return find(&state, .label(label))
        case let .readTag(text):
            guard state.isScanning, let tag = SpoolTag(text) else { return .none }
            state.otherHost = nil
            return find(&state, .tag(tag))
        case .retry:
            guard state.error != nil, state.result == nil, let query = state.query else { return .none }
            return find(&state, query)
        case let .search(text): state.text = text
        case let .select(id):
            guard state.spools.contains(where: { $0.id == id }) else { return .none }
            state.selected = id
        case .link:
            guard let id = state.selected else { return .none }
            return link(&state, id, from: nil)
        case .confirmMove:
            guard let question = state.question else { return .none }
            state.question = nil
            return link(&state, question.spool, from: question.owner)
        case .cancelMove: state.question = nil
        case .openSpool:
            guard let id = state.spool?.id else { return .none }
            state = ScanState()
            return .run { [weak self] _ in self?.onOpenSpool?(id) }
        }
        return .none
    }

    private func find(_ state: inout ScanState, _ query: ScanQuery) -> Effect<ScanMessage> {
        // A camera reads the same code many times each second. Only the first one starts a request.
        state.isBusy = true
        state.query = query
        state.error = nil
        state.problem = nil
        return .run(id: "work") { [client] send in
            await send(.found(query, attempt { try await client.spools() }))
        }
    }

    private func show(_ state: inout ScanState, _ query: ScanQuery) {
        switch query {
        case let .label(label):
            let isKnown = state.spools.contains { $0.id == label.spool }
            state.result = isKnown ? .spool(label.spool) : .noSpool(label.spool)
        case let .tag(tag):
            state.result = state.spools.first(where: tag.isTag).map { .spool($0.id) } ?? .newTag(tag)
        }
        state.successes += 1
    }

    private func link(_ state: inout ScanState, _ spool: Int, from owner: Int?) -> Effect<ScanMessage> {
        guard case let .newTag(tag) = state.result, !state.isBusy else { return .none }
        state.isBusy = true
        state.error = nil
        return .run(id: "work") { [client] send in
            await send(.linked(tag, spool, attempt { try await client.link(tag, to: spool, from: owner) }))
        }
    }
}

extension ScanModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(name: "scan", state: state, actions: actions)
    }

    var actions: [IntrospectionAction] {
        [
            IntrospectionAction("closeScan") { self.send(.close) },
            IntrospectionAction("scanAgain") { self.send(.again) },
            IntrospectionAction("readCode", "text", String.self) { self.send(.readCode($0)) },
            IntrospectionAction("readTag", "text", String.self) { self.send(.readTag($0)) },
            IntrospectionAction("reportScan", "problem", ScanProblem.self) { self.send(.report($0)) },
            IntrospectionAction("retryScan") { self.send(.retry) },
            IntrospectionAction("searchSpool", "text", String.self) { self.send(.search($0)) },
            IntrospectionAction("selectSpool", "id", Int.self) { self.send(.select($0)) },
            IntrospectionAction("linkTag") { self.send(.link) },
            IntrospectionAction("confirmTagMove") { self.send(.confirmMove) },
            IntrospectionAction("cancelTagMove") { self.send(.cancelMove) },
            IntrospectionAction("openScannedSpool") { self.send(.openSpool) },
        ]
    }
}
