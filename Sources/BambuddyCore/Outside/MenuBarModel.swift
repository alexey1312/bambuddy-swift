import BambuddyAPI
import Foundation
import ReflexKit

public enum MenuBarAction: Sendable {
    case pause(Int)
    case resume(Int)
    case refresh
}

public enum MenuBarMessage: Sendable {
    case hub(HubState)
    case finished(printer: Int, APIError?)
}

public struct MenuBarState: Codable, Equatable, Sendable {
    /// What the item shows next to its icon.
    public enum Headline: Codable, Equatable, Sendable {
        case calm
        /// The print that ends first.
        case print(percent: Int)
        /// A printer needs a person, or the data is old.
        case problem
    }

    /// The button of a printer in the panel.
    public enum Button: String, Codable, Sendable {
        case pause, resume, open
    }

    public var printers: [PrinterSnapshot] = []
    public var hasLoaded = false
    public var isStale = false
    public var lastUpdate: Date?
    /// The printer that the app waits for.
    public var busy: Int?
    public var error: UserError?

    public var headline: Headline {
        if isStale || printers.contains(where: \.status.needsUser) {
            return .problem
        }
        let running = printers.map(\.status).filter { $0.phase == .printing || $0.phase == .preparing }
        let first = running.min { ($0.remainingMinutes ?? .max) < ($1.remainingMinutes ?? .max) }
        return first.map { .print(percent: Int(($0.progress ?? 0).rounded(.down))) } ?? .calm
    }

    /// A pause because of a problem needs the hands of a person first.
    public func button(for status: PrinterStatus) -> Button? {
        if status.allows(.pause) { return .pause }
        guard status.allows(.resume) else { return nil }
        return status.problems.contains(where: \.needsUser) ? .open : .resume
    }
}

/// The printers in the menu bar of a Mac.
public final class MenuBarModel: ScreenModel<MenuBarState, MenuBarAction, MenuBarMessage> {
    private let client: BambuddyClient
    var onRefresh: (@MainActor () -> Void)?

    init(client: BambuddyClient) {
        self.client = client
        super.init(initialState: MenuBarState())
    }

    override public func update(_ state: inout MenuBarState, _ event: Event) -> Effect<MenuBarMessage> {
        switch event {
        case let .action(.pause(id)): return perform(&state, .pause, id)
        case let .action(.resume(id)): return perform(&state, .resume, id)
        case .action(.refresh):
            state.error = nil
            return .run { [weak self] _ in self?.onRefresh?() }
        case let .message(.hub(hub)):
            state.printers = hub.printers.sorted(by: PrinterSnapshot.comesBefore)
            state.hasLoaded = hub.hasLoaded
            state.isStale = hub.isStale
            state.lastUpdate = hub.lastUpdate
        case let .message(.finished(printer, error)):
            guard state.busy == printer else { return .none }
            state.busy = nil
            state.error = error.map(UserError.init)
            return .run { [weak self] _ in self?.onRefresh?() }
        }
        return .none
    }

    private func perform(
        _ state: inout MenuBarState, _ command: PrinterCommand, _ id: Int,
    ) -> Effect<MenuBarMessage> {
        guard state.busy == nil, let status = state.printers.first(where: { $0.id == id })?.status,
              status.allows(command)
        else { return .none }
        state.busy = id
        state.error = nil
        return .run(id: "command") { [client] send in
            let result = await attempt { try await command.perform(client, printer: id, status: status) }
            if case let .failure(error) = result {
                send(.finished(printer: id, error))
            } else {
                send(.finished(printer: id, nil))
            }
        }
    }
}

extension MenuBarModel: IntrospectionProviding {
    var actions: [IntrospectionAction] {
        [
            IntrospectionAction("pauseInMenu", "id", Int.self) { self.send(.pause($0)) },
            IntrospectionAction("resumeInMenu", "id", Int.self) { self.send(.resume($0)) },
            IntrospectionAction("refreshMenu") { self.send(.refresh) },
        ]
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(name: "menuBar", state: state, actions: actions)
    }
}
