import BambuddyAPI
import ReflexKit

public enum PrinterDetailAction: Sendable {
    case pause, resume
    case requestStop, confirmStop, cancelStop
    case setLight(Bool)
    case setSpeed(PrintSpeed)
    case setTemperature(Heater, Int)
    case setFan(Fan, Int)
    case openPanel(PrinterPanel), closePanel
    case load(Int), unload(Int)
    case setDrying(temperature: Int, hours: Int)
    case startDrying, stopDrying
    /// The hours until the start; 0 starts now.
    case setDryingDelay(Int)
    case cancelPlanned(Int)
    case toggleObject(Int)
    case requestSkip, confirmSkip, cancelSkip
    case move(PrinterMove)
    case clearPlate, clearProblems
    /// The code of the problem and the answer to it.
    case answer(String, ProblemAnswer)
    case confirmAnswer, cancelAnswer
    case setCheck(PrintCheck, Bool)
    case setSensitivity(CheckSensitivity)
    case dismissError
}

public enum PrinterDetailMessage: Sendable {
    case snapshot(PrinterSnapshot)
    case accepted(Result<Bool, APIError>)
    case status(PrinterStatus)
    case timeout
    /// The status after a change of a check.
    case checked(Result<PrinterStatus, APIError>)
    case plan(Result<DryingPlan, APIError>)
    /// The dryings that start later, as the server had them when the panel opened.
    case plannedList([PlannedDrying])
    /// The end of a change: the new list, when the server gave one, and the error.
    case planned([PlannedDrying]?, APIError?)
    case objects(Result<[PrintObject], APIError>)
}

/// A panel over the screen of a printer.
public enum PrinterPanel: Codable, Equatable, Sendable {
    case slot(Int)
    case dryer(Int)
    case heater(Heater)
    case fan(Fan)
    case objects
    case movement
    /// The camera on the full screen.
    case camera
    /// The alarms of the failure detection.
    case watch
    /// The checks that the printer does itself.
    case checks
    case calibration
    case firmware
}

/// The values of the dryer before the start.
public struct DryingDraft: Codable, Equatable, Sendable {
    public static let lowest = 45
    public static let hourRange = 1 ... 24
    public static let delayRange = 0 ... 24

    public var temperature = DryingDraft.lowest
    public var hours = 8
    public var delay = 0
    /// The highest value that the server recommends for the spools in the unit.
    public var recommended: Int?
    public var isReady = false
}

/// The objects of the current print.
public struct SkipDraft: Codable, Equatable, Sendable {
    public var objects: [PrintObject]?
    public var selected: [Int] = []
    public var asksConfirmation = false

    public var rest: [PrintObject] {
        (objects ?? []).filter { !$0.isSkipped }
    }

    /// The last object stays: a stop ends the complete print.
    public var canSkip: Bool {
        !selected.isEmpty && selected.count < rest.count
    }
}

/// The app does not know the position of an axis, so it counts from the start position.
public struct Movement: Codable, Equatable, Sendable {
    public var isAtStart = false
    /// The distance in mm that the app opened between the nozzle and the bed.
    public var gap = 0

    public func allows(_ move: PrinterMove) -> Bool {
        switch move {
        case .start: true
        case let .close(step): isAtStart && (step <= 1 || step <= gap)
        default: isAtStart && PrinterMove.steps.contains(move.distance)
        }
    }

    mutating func record(_ move: PrinterMove) {
        switch move {
        case .start:
            isAtStart = true
            gap = 0
        case let .open(step): gap += step
        case let .close(step): gap = max(gap - step, 0)
        default: break
        }
    }
}

public struct PrinterDetailState: Codable, Equatable, Sendable {
    public var snapshot: PrinterSnapshot
    /// The command that is in progress. Only a pause or a stop can replace it.
    public var command: PrinterCommand?
    public var confirmsStop = false
    /// The app asks before it sends this answer to a problem.
    public var question: ProblemReply?
    public var error: UserError?
    public var panel: PrinterPanel?
    public var drying = DryingDraft()
    public var skip = SkipDraft()
    public var movement = Movement()
    /// The dryings of all units that the server starts later.
    public var planned: [PlannedDrying] = []
    public var isPlanning = false
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0

    public var status: PrinterStatus {
        snapshot.status
    }

    /// The button for this command is active.
    public func canSend(_ command: PrinterCommand) -> Bool {
        guard status.allows(command) else { return false }
        return self.command.map { command.replaces($0) } ?? true
    }

    public func canMove(_ move: PrinterMove) -> Bool {
        canSend(.move(move)) && movement.allows(move)
    }
}

public final class PrinterDetailModel: ScreenModel<PrinterDetailState, PrinterDetailAction, PrinterDetailMessage> {
    /// The maintenance and the plug of this printer.
    public let care: PrinterCareModel
    public let calibration: CalibrationModel
    public let firmware: FirmwareModel

    let client: BambuddyClient
    let clock: any AppClock
    private let onStatus: @MainActor (PrinterStatus) -> Void

    init(
        snapshot: PrinterSnapshot, client: BambuddyClient, clock: any AppClock,
        onStatus: @escaping @MainActor (PrinterStatus) -> Void,
    ) {
        self.client = client
        self.clock = clock
        self.onStatus = onStatus
        care = PrinterCareModel(printer: snapshot.id, status: snapshot.status, client: client, clock: clock)
        calibration = CalibrationModel(snapshot: snapshot, client: client, clock: clock, onStatus: onStatus)
        firmware = FirmwareModel(snapshot: snapshot, client: client)
        super.init(initialState: PrinterDetailState(snapshot: snapshot))
    }

    override public func update(_ state: inout PrinterDetailState, _ event: Event) -> Effect<PrinterDetailMessage> {
        switch event {
        case let .action(action):
            return act(&state, action)
        case let .message(.snapshot(snapshot)):
            state.snapshot = snapshot
            if state.confirmsStop, !snapshot.status.allows(.stop) {
                state.confirmsStop = false
            }
            closeOldQuestion(&state)
            closeOldPanel(&state)
            return finishIfDone(&state)
        case .message(.accepted(.success)):
            guard let command = state.command else { return .none }
            if command.isCheck { return confirmCheck(state.snapshot.id) }
            guard command.hasNoResult else { return confirm(command, state.snapshot.id) }
            return complete(&state, command)
        case let .message(.accepted(.failure(error))):
            if case .answer = state.command, case .rejected(502, _) = error {
                return checkAfterSilence(state.snapshot.id)
            }
            state.command = nil
            state.error = UserError(error)
        case let .message(.status(status)):
            state.snapshot.status = status
            closeOldQuestion(&state)
            closeOldPanel(&state)
            return .merge(finishIfDone(&state), report(status))
        case let .message(.checked(result)): return finishCheck(&state, result)
        case .message(.timeout):
            guard state.command != nil else { return .none }
            state.command = nil
            state.error = UserError(.notConfirmed)
        case let .message(.plan(result)):
            state.drying.isReady = true
            // Without a plan, the lowest temperature is safe for each material.
            guard case let .success(plan) = result, case let .dryer(unit) = state.panel else { return .none }
            let limit = state.status.dryer(unit)?.limit ?? DryingDraft.lowest
            state.drying.recommended = plan.temperature.map { min(max($0, DryingDraft.lowest), limit) }
            state.drying.temperature = state.drying.recommended ?? DryingDraft.lowest
            state.drying.hours = min(max(plan.hours ?? 8, 1), DryingDraft.hourRange.upperBound)
        case let .message(.plannedList(planned)): state.planned = planned
        case let .message(.planned(planned, error)):
            state.successes += error == nil ? 1 : 0
            state.isPlanning = false
            state.planned = planned ?? state.planned
            state.error = error.map(UserError.init) ?? state.error
            if error == nil {
                state.drying.delay = 0
            }
        case let .message(.objects(.success(objects))):
            state.skip.objects = objects
            let rest = Set(state.skip.rest.map(\.id))
            state.skip.selected.removeAll { !rest.contains($0) }
        case let .message(.objects(.failure(error))):
            state.skip.objects = state.skip.objects ?? []
            state.error = UserError(error)
        }
        return .none
    }

    private func act(
        _ state: inout PrinterDetailState, _ action: PrinterDetailAction,
    ) -> Effect<PrinterDetailMessage> {
        switch action {
        case .pause: return start(&state, .pause)
        case .resume: return start(&state, .resume)
        case .requestStop: state.confirmsStop = state.canSend(.stop)
        case .cancelStop: state.confirmsStop = false
        case .confirmStop:
            guard state.confirmsStop else { return .none }
            state.confirmsStop = false
            return start(&state, .stop)
        case let .setLight(isOn): return start(&state, .light(isOn))
        case let .setSpeed(speed): return start(&state, .speed(speed))
        case let .setTemperature(heater, target):
            return start(&state, .heat(heater, target), within: 0 ... heater.limit, target)
        case let .setFan(fan, speed): return start(&state, .fan(fan, speed), within: 0 ... 100, speed)
        case let .openPanel(panel): return open(&state, panel)
        case .closePanel: close(&state)
        case let .load(slot): return start(&state, .load(slot))
        case let .unload(slot): return start(&state, .unload(slot))
        case .setDrying, .startDrying, .stopDrying, .setDryingDelay, .cancelPlanned: return dry(&state, action)
        case .toggleObject, .requestSkip, .confirmSkip, .cancelSkip: return skip(&state, action)
        case let .move(move):
            guard state.panel == .movement, state.movement.allows(move) else { return .none }
            return start(&state, .move(move))
        case .clearPlate: return start(&state, .clearPlate)
        case .clearProblems: return start(&state, .clearProblems)
        case .answer, .confirmAnswer, .cancelAnswer: return answer(&state, action)
        case let .setCheck(check, isOn):
            return start(&state, .check(check, isOn, state.sensitivity))
        case let .setSensitivity(sensitivity) where state.isOn(.spaghetti):
            return start(&state, .check(.spaghetti, true, sensitivity))
        case .setSensitivity: break
        case .dismissError: state.error = nil
        }
        return .none
    }

    // MARK: Panels

    func open(_ state: inout PrinterDetailState, _ panel: PrinterPanel) -> Effect<PrinterDetailMessage> {
        guard state.status.phase != .offline || panel == .firmware else { return .none }
        close(&state)
        state.error = nil
        state.panel = panel
        let printer = state.snapshot.id
        switch panel {
        case let .dryer(unit):
            return .run(id: "panel") { [client] send in
                await send(.plan(attempt { try await client.dryingPlan(unit: unit, printer: printer) }))
                // A server without this function has no such dryings.
                if let planned = try? await client.plannedDryings(printer: printer) {
                    send(.plannedList(planned))
                }
            }
        case .objects: return readObjects(printer)
        default: return .none
        }
    }

    private func close(_ state: inout PrinterDetailState) {
        state.panel = nil
        state.drying = DryingDraft()
        state.skip = SkipDraft()
        // A person can move the printer by hand while the panel is closed.
        state.movement = Movement()
    }

    /// The printer can start or end a print while a panel is open.
    private func closeOldPanel(_ state: inout PrinterDetailState) {
        let isPossible = switch state.panel {
        case .movement: state.status.canHeat
        case .objects: state.status.phase == .printing || state.status.phase == .paused
        case nil, .firmware: true
        default: state.status.phase != .offline
        }
        if !isPossible {
            close(&state)
        }
    }

    private func readObjects(_ printer: Int) -> Effect<PrinterDetailMessage> {
        .run(id: "panel") { [client] send in
            await send(.objects(attempt { try await client.objects(printer: printer) }))
        }
    }

    private func dry(_ state: inout PrinterDetailState, _ action: PrinterDetailAction) -> Effect<PrinterDetailMessage> {
        guard case let .dryer(unit) = state.panel else { return .none }
        let limit = state.status.dryer(unit)?.limit ?? DryingDraft.lowest
        switch action {
        case let .setDrying(temperature, hours):
            state.drying.temperature = min(max(temperature, DryingDraft.lowest), limit)
            state.drying.hours = min(max(hours, 1), DryingDraft.hourRange.upperBound)
        case let .setDryingDelay(hours):
            state.drying.delay = min(max(hours, 0), DryingDraft.delayRange.upperBound)
        case .startDrying where state.drying.isReady && state.drying.delay > 0:
            let draft = state.drying
            let start = clock.now().addingTimeInterval(Double(draft.delay) * 3600)
            return plan(&state) { client, printer in
                try await client.planDrying(
                    unit: unit, temperature: draft.temperature, hours: draft.hours, start: start, printer: printer,
                )
            }
        case let .cancelPlanned(id):
            guard state.planned.contains(where: { $0.id == id }) else { return .none }
            return plan(&state) { client, _ in try await client.cancelPlannedDrying(id) }
        case .startDrying where state.drying.isReady:
            return start(
                &state, .dry(unit: unit, temperature: state.drying.temperature, hours: state.drying.hours),
            )
        case .stopDrying: return start(&state, .stopDrying(unit))
        default: break
        }
        return .none
    }

    /// Changes the plan of the server and reads it again.
    private func plan(
        _ state: inout PrinterDetailState,
        _ change: @escaping @Sendable (BambuddyClient, Int) async throws -> Void,
    ) -> Effect<PrinterDetailMessage> {
        guard !state.isPlanning else { return .none }
        state.isPlanning = true
        state.error = nil
        let printer = state.snapshot.id
        return .run(id: "plan") { [client] send in
            let result = await attempt { try await change(client, printer) }
            let planned = try? await client.plannedDryings(printer: printer)
            if case let .failure(error) = result {
                send(.planned(planned, error))
            } else {
                send(.planned(planned, nil))
            }
        }
    }

    private func skip(
        _ state: inout PrinterDetailState,
        _ action: PrinterDetailAction,
    ) -> Effect<PrinterDetailMessage> {
        switch action {
        case let .toggleObject(id) where state.command == nil && state.skip.rest.contains { $0.id == id }:
            if state.skip.selected.contains(id) {
                state.skip.selected.removeAll { $0 == id }
            } else {
                state.skip.selected.append(id)
            }
        case .requestSkip: state.skip.asksConfirmation = state.skip.canSkip && state.canSend(.skip([]))
        case .cancelSkip: state.skip.asksConfirmation = false
        case .confirmSkip where state.skip.asksConfirmation && state.skip.canSkip:
            state.skip.asksConfirmation = false
            return start(&state, .skip(state.skip.selected))
        default: break
        }
        return .none
    }

    /// The server accepted a command that has no result in the status.
    private func complete(
        _ state: inout PrinterDetailState, _ command: PrinterCommand,
    ) -> Effect<PrinterDetailMessage> {
        state.command = nil
        // A person moves an axis many times one after the other, so a step gives no signal.
        if !command.isMove { state.successes += 1 }
        switch command {
        case let .move(move): state.movement.record(move)
        case .skip:
            state.skip.selected = []
            // A different panel has its own read.
            return state.panel == .objects ? readObjects(state.snapshot.id) : .none
        default: break
        }
        return .none
    }

    // MARK: Commands

    private func start(
        _ state: inout PrinterDetailState, _ command: PrinterCommand, within limits: ClosedRange<Int>, _ target: Int,
    ) -> Effect<PrinterDetailMessage> {
        guard limits.contains(target) else {
            state.error = UserError(.limit, reason: String(limits.upperBound))
            return .none
        }
        return start(&state, command)
    }

    func start(
        _ state: inout PrinterDetailState, _ command: PrinterCommand,
    ) -> Effect<PrinterDetailMessage> {
        guard state.canSend(command), !command.isDone(state.status) else { return .none }
        state.command = command
        state.error = nil
        let printer = state.snapshot.id
        let status = state.status
        return .run(id: "command") { [client] send in
            await send(.accepted(attempt {
                try await command.perform(client, printer: printer, status: status)
                return true
            }))
        }
    }

    /// The list must show the same status.
    func report(_ status: PrinterStatus) -> Effect<PrinterDetailMessage> {
        .run { [onStatus] _ in onStatus(status) }
    }

    /// Reads the status each second until it shows the result.
    private func confirm(_ command: PrinterCommand, _ printer: Int) -> Effect<PrinterDetailMessage> {
        .run(id: "command") { [client, clock] send in
            for _ in 0 ..< command.confirmationSeconds {
                if let status = try? await client.status(of: printer) {
                    send(.status(status))
                }
                guard await (try? clock.sleep(1)) != nil else { return }
            }
            send(.timeout)
        }
    }

    private func finishIfDone(_ state: inout PrinterDetailState) -> Effect<PrinterDetailMessage> {
        guard let command = state.command, !command.isCheck, command.isDone(state.status) else { return .none }
        state.command = nil
        state.successes += 1
        return .cancel("command")
    }

    override public func stateDidChange(from old: PrinterDetailState, to new: PrinterDetailState) {
        if old.snapshot.status != new.snapshot.status {
            care.receive(.status(new.snapshot.status))
            calibration.receive(.status(new.snapshot.status))
            firmware.receive(.status(new.snapshot.status))
        }
    }

    override public func close() {
        super.close()
        care.close()
        calibration.close()
        firmware.close()
    }
}
