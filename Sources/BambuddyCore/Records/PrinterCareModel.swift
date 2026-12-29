import BambuddyAPI
import Foundation
import ReflexKit

public enum PrinterCareAction: Sendable {
    case refresh
    case openTasks, closeTasks
    case requestDone(Int), confirmDone, cancelDone
    case setPower(Bool), confirmOff, cancelOff
    case dismissError
}

public enum PrinterCareMessage: Sendable {
    case status(PrinterStatus)
    case tasks([CareTask]?)
    case plug(SmartPlug?)
    case finished(Result<Bool, APIError>)
    case switched(Bool, Result<Bool, APIError>)
}

public struct PrinterCareState: Codable, Equatable, Sendable {
    /// nil when the server gives no tasks to this account.
    public var tasks: [CareTask]?
    public var plug: SmartPlug?
    public var isOpen = false
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    /// The task that waits for a confirmation.
    public var question: Int?
    public var busyTask: Int?
    public var asksOff = false
    public var isSwitching = false
    public var status: PrinterStatus
    public var error: UserError?

    /// The tasks that are due first, then the ones with the least time left.
    public var sorted: [CareTask] {
        (tasks ?? []).sorted { left, right in
            if left.isDue != right.isDue {
                return left.isDue
            }
            return left.usedPart != right.usedPart ? left.usedPart > right.usedPart : left.id < right.id
        }
    }

    public var dueCount: Int {
        (tasks ?? []).count(where: \.isDue)
    }

    public var askedTask: CareTask? {
        tasks?.first { $0.id == question }
    }

    /// The power stays on during a print: a cut damages the print and can block the nozzle.
    public var canSwitch: Bool {
        guard let plug, plug.hasSwitch, !isSwitching, let isOn = plug.isOn else { return false }
        return !isOn || !(status.phase.hasPrint || status.phase == .busy || status.isChangingFilament)
    }

    /// The fan of the nozzle needs power until the nozzle is cool.
    public var isHot: Bool {
        status.phase != .offline
            && [status.nozzle, status.secondNozzle].contains { ($0?.current ?? 0) > 50 }
    }
}

/// The maintenance tasks and the plug of one printer.
public final class PrinterCareModel: ScreenModel<PrinterCareState, PrinterCareAction, PrinterCareMessage> {
    static let plugSeconds = 15.0

    private let printer: Int
    private let client: BambuddyClient
    private let clock: any AppClock

    init(printer: Int, status: PrinterStatus, client: BambuddyClient, clock: any AppClock) {
        self.printer = printer
        self.client = client
        self.clock = clock
        super.init(initialState: PrinterCareState(status: status))
    }

    override public func update(_ state: inout PrinterCareState, _ event: Event) -> Effect<PrinterCareMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.status(status)):
            state.status = status
            // A print can start while the question is open.
            state.asksOff = state.asksOff && state.canSwitch
        case let .message(.tasks(tasks)): state.tasks = tasks
        case let .message(.plug(plug)):
            // An old answer must not turn the switch back.
            if !state.isSwitching {
                state.plug = plug
            }
        case let .message(.finished(result)):
            state.busyTask = nil
            switch result {
            case .success: state.successes += 1
            case let .failure(error): state.error = UserError(error)
            }
            return readTasks()
        case let .message(.switched(isOn, result)):
            state.isSwitching = false
            switch result {
            case .success:
                state.plug?.isOn = isOn
                state.plug?.watts = nil
                state.successes += 1
                // This ends a read that started before the switch: its answer is old.
                return readPlug(waitsFirst: true)
            case let .failure(error):
                state.error = UserError(error)
                return readPlug()
            }
        }
        return .none
    }

    private func act(_ state: inout PrinterCareState, _ action: PrinterCareAction) -> Effect<PrinterCareMessage> {
        switch action {
        case .refresh: return .merge(readTasks(), readPlug())
        case .openTasks: state.isOpen = state.tasks != nil
        case .closeTasks:
            state.isOpen = false
            state.question = nil
            state.error = nil
        case let .requestDone(id):
            guard state.busyTask == nil, state.tasks?.contains(where: { $0.id == id }) == true else { return .none }
            state.question = id
        case .cancelDone: state.question = nil
        case .confirmDone:
            guard let id = state.question else { return .none }
            state.question = nil
            state.busyTask = id
            state.error = nil
            return .run(id: "done") { [client] send in
                await send(.finished(attempt {
                    try await client.finishCareTask(id)
                    return true
                }))
            }
        case let .setPower(isOn):
            guard state.canSwitch, state.plug?.isOn != isOn else { return .none }
            if isOn {
                return switchPlug(&state, true)
            }
            state.asksOff = true
        case .cancelOff: state.asksOff = false
        case .confirmOff:
            guard state.asksOff, state.canSwitch else { return .none }
            state.asksOff = false
            return switchPlug(&state, false)
        case .dismissError: state.error = nil
        }
        return .none
    }

    private func switchPlug(_ state: inout PrinterCareState, _ isOn: Bool) -> Effect<PrinterCareMessage> {
        guard let plug = state.plug else { return .none }
        state.isSwitching = true
        state.error = nil
        return .run(id: "switch") { [client] send in
            await send(.switched(isOn, attempt {
                try await client.setPlug(plug.id, isOn: isOn)
                return true
            }))
        }
    }

    /// An error hides this part: an account without the permission needs no message about it.
    private func readTasks() -> Effect<PrinterCareMessage> {
        .run(id: "tasks") { [client, printer] send in
            let tasks = try? await client.careTasks(of: printer)
            send(.tasks(tasks))
        }
    }

    private func readPlug(waitsFirst: Bool = false) -> Effect<PrinterCareMessage> {
        .run(id: "plug") { [client, clock, printer] send in
            var hasPlug = waitsFirst
            if waitsFirst {
                guard await (try? clock.sleep(Self.plugSeconds)) != nil else { return }
            }
            while !Task.isCancelled {
                switch await attempt({ try await client.plug(of: printer) }) {
                case let .success(plug?):
                    hasPlug = true
                    send(.plug(plug))
                case .success(nil): return send(.plug(nil))
                // A short loss of the network does not remove the plug from the screen.
                case .failure where hasPlug: break
                case .failure: return
                }
                guard await (try? clock.sleep(Self.plugSeconds)) != nil else { return }
            }
        }
    }
}
