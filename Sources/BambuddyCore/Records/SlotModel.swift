import BambuddyAPI
import ReflexKit

public enum SlotAction: Sendable {
    /// Opens the list of spools for a slot, or the list of slots for a spool.
    case choose(SlotChoice)
    case selectSpool(Int)
    case selectSlot(SlotPlace)
    case remove(SlotPlace)
    case confirm, cancel
    case close
}

public enum SlotMessage: Sendable {
    case setVisible(Bool)
    case changed
    case printers([PrinterSnapshot])
    case loaded(Result<[SlotAssignment], APIError>, usesSpoolman: Bool?)
    case spools(Result<[Spool], APIError>)
    case assigned(SlotAssignment, Result<SlotDelivery, APIError>)
    case removed(SlotPlace, Result<Bool, APIError>)
}

/// What the person looks for.
public enum SlotChoice: Codable, Equatable, Sendable {
    case spool(for: SlotPlace)
    case slot(for: Int)
}

/// The app asks before it moves a spool, and before it changes the slot of a print.
public struct SlotQuestion: Codable, Equatable, Sendable {
    public var place: SlotPlace
    /// nil removes the spool.
    public var spool: Spool?
    /// The spool leaves this slot.
    public var from: SlotPlace?
    public var isPrinting: Bool
}

public struct SlotResult: Codable, Equatable, Sendable {
    public var place: SlotPlace
    public var delivery: SlotDelivery
}

public struct SlotState: Codable, Equatable, Sendable {
    /// nil when the server gives no list: an old version, or an account without this right.
    public var assignments: [SlotAssignment]?
    public var printers: [PrinterSnapshot] = []
    public var isVisible = false
    public var usesSpoolman = false
    /// The server refused a change. The assignments stay visible.
    public var lacksRight = false
    public var choice: SlotChoice?
    /// nil until the list is there.
    public var spools: [Spool]?
    public var question: SlotQuestion?
    public var isSaving = false
    public var result: SlotResult?
    public var error: UserError?
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0

    public var canChange: Bool {
        assignments != nil && !usesSpoolman && !lacksRight && !isSaving
    }

    public func spool(at place: SlotPlace) -> Spool? {
        assignments?.first { $0.place == place }?.spool
    }

    public func place(of spool: Int) -> SlotPlace? {
        assignments?.first { $0.spool.id == spool }?.place
    }

    public func slot(at place: SlotPlace) -> FilamentSlot? {
        printers.first { $0.id == place.printer }?.status.slot(at: place)
    }

    /// The print takes its filament from this slot now.
    func isPrinting(_ place: SlotPlace) -> Bool {
        guard let status = printers.first(where: { $0.id == place.printer })?.status else { return false }
        return status.phase.hasPrint && (status.slot(at: place)?.isLoaded ?? false)
    }

    /// The spools with the material and the color of the slot come first.
    public func candidates(for place: SlotPlace) -> [Spool] {
        let own = spool(at: place)?.id
        let spools = (spools ?? []).filter { !$0.isArchived && $0.id != own }
        guard let slot = slot(at: place), !slot.isEmpty else { return spools }
        func rank(_ spool: Spool) -> (Int, Int) {
            let isSame = spool.material.uppercased() == slot.material?.uppercased()
            return (isSame ? 0 : 1, Self.distance(spool.color, slot.color))
        }
        return spools.enumerated().sorted { left, right in
            let ranks = (rank(left.element), rank(right.element))
            return ranks.0 == ranks.1 ? left.offset < right.offset : ranks.0 < ranks.1
        }.map(\.element)
    }

    /// How different two colors are. An unknown color is far from each other one.
    private static func distance(_ left: String?, _ right: String?) -> Int {
        guard let left = left.flatMap({ Int($0, radix: 16) }), let right = right.flatMap({ Int($0, radix: 16) })
        else { return Int.max }
        return [16, 8, 0].reduce(0) { sum, shift in
            let step = (left >> shift & 0xFF) - (right >> shift & 0xFF)
            return sum + step * step
        }
    }
}

/// The spools of the inventory in the slots of all printers. The page of a printer and "Filament" share it.
public final class SlotModel: ScreenModel<SlotState, SlotAction, SlotMessage> {
    private let client: BambuddyClient

    init(client: BambuddyClient) {
        self.client = client
        super.init(initialState: SlotState())
    }

    override public func update(_ state: inout SlotState, _ event: Event) -> Effect<SlotMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.setVisible(isVisible)):
            state.isVisible = isVisible
            return isVisible && !state.isSaving ? load() : .none
        case .message(.changed):
            return state.isVisible && !state.isSaving ? load() : .none
        case let .message(.printers(printers)): state.printers = printers
        case let .message(.loaded(result, usesSpoolman)):
            state.usesSpoolman = usesSpoolman ?? state.usesSpoolman
            // A failed read keeps the last list. The section of the screen shows the problem of the connection.
            if case let .success(assignments) = result {
                state.assignments = assignments
            }
        case let .message(.spools(.success(spools))): state.spools = spools
        case let .message(.spools(.failure(error))):
            state.spools = state.spools ?? []
            state.error = UserError(error)
        case let .message(.assigned(assignment, result)):
            state.isSaving = false
            switch result {
            case let .success(delivery):
                state.assignments?.removeAll { $0.place == assignment.place || $0.spool.id == assignment.spool.id }
                state.assignments?.append(assignment)
                finish(&state, SlotResult(place: assignment.place, delivery: delivery))
            case let .failure(error): refuse(&state, error)
            }
            return load()
        case let .message(.removed(place, result)):
            state.isSaving = false
            switch result {
            case .success:
                state.assignments?.removeAll { $0.place == place }
                finish(&state, nil)
            case let .failure(error): refuse(&state, error)
            }
            return load()
        }
        return .none
    }

    private func act(_ state: inout SlotState, _ action: SlotAction) -> Effect<SlotMessage> {
        switch action {
        case let .choose(choice):
            guard state.canChange else { return .none }
            reset(&state)
            state.choice = choice
            return .run(id: "spools") { [client] send in
                await send(.spools(attempt { try await client.spools() }))
            }
        case let .selectSpool(id):
            guard case let .spool(place) = state.choice,
                  let spool = state.candidates(for: place).first(where: { $0.id == id })
            else { return .none }
            return request(&state, spool, place)
        case let .selectSlot(place):
            guard case let .slot(id) = state.choice, state.slot(at: place) != nil,
                  state.spool(at: place)?.id != id,
                  let spool = state.spools?.first(where: { $0.id == id }) else { return .none }
            return request(&state, spool, place)
        case let .remove(place):
            guard state.canChange, state.spool(at: place) != nil else { return .none }
            return request(&state, nil, place)
        case .confirm:
            guard let question = state.question else { return .none }
            state.question = nil
            return save(&state, question.spool, question.place)
        case .cancel: state.question = nil
        case .close: reset(&state)
        }
        return .none
    }

    private func reset(_ state: inout SlotState) {
        state.choice = nil
        state.question = nil
        state.result = nil
        state.error = nil
    }

    private func request(_ state: inout SlotState, _ spool: Spool?, _ place: SlotPlace) -> Effect<SlotMessage> {
        guard state.canChange else { return .none }
        let from = spool.flatMap { state.place(of: $0.id) }
        let isPrinting = state.isPrinting(place) || (from.map(state.isPrinting) ?? false)
        guard from == nil, !isPrinting else {
            state.question = SlotQuestion(place: place, spool: spool, from: from, isPrinting: isPrinting)
            return .none
        }
        return save(&state, spool, place)
    }

    private func save(_ state: inout SlotState, _ spool: Spool?, _ place: SlotPlace) -> Effect<SlotMessage> {
        guard state.canChange else { return .none }
        state.isSaving = true
        state.error = nil
        state.result = nil
        // A read that started before the change has old data.
        return .merge(.cancel("load"), .run(id: "save") { [client] send in
            if let spool {
                await send(.assigned(
                    SlotAssignment(place: place, spool: spool),
                    attempt { try await client.assign(spool: spool.id, to: place) },
                ))
            } else {
                await send(.removed(place, attempt {
                    try await client.unassign(place)
                    return true
                }))
            }
        })
    }

    private func finish(_ state: inout SlotState, _ result: SlotResult?) {
        state.choice = nil
        state.result = result
        state.successes += 1
    }

    private func refuse(_ state: inout SlotState, _ error: APIError) {
        if error == .forbidden {
            state.lacksRight = true
            state.choice = nil
        } else {
            state.error = UserError(error)
        }
    }

    private func load() -> Effect<SlotMessage> {
        .run(id: "load") { [client] send in
            // An account that cannot read the settings gets the answer of the server at the first change.
            let usesSpoolman = try? await client.usesSpoolman()
            await send(.loaded(attempt { try await client.slotAssignments() }, usesSpoolman: usesSpoolman))
        }
    }
}

extension SlotModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(name: "slots", state: state, actions: actions)
    }

    /// The main screen lends these actions, because two sections have the same slots.
    var actions: [IntrospectionAction] {
        [
            IntrospectionAction("chooseSpool", "place", SlotPlace.self) { self.send(.choose(.spool(for: $0))) },
            IntrospectionAction("chooseSlot", "spool", Int.self) { self.send(.choose(.slot(for: $0))) },
            IntrospectionAction("selectSpool", "id", Int.self) { self.send(.selectSpool($0)) },
            IntrospectionAction("selectSlot", "place", SlotPlace.self) { self.send(.selectSlot($0)) },
            IntrospectionAction("removeSpool", "place", SlotPlace.self) { self.send(.remove($0)) },
            IntrospectionAction("confirmSlot") { self.send(.confirm) },
            IntrospectionAction("cancelSlot") { self.send(.cancel) },
            IntrospectionAction("closeSlots") { self.send(.close) },
        ]
    }
}
