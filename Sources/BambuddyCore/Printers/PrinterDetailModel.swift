import BambuddyAPI
import ReflexKit

/// A command that the printer does some time after the server accepts it.
public enum PrinterCommand: Codable, Equatable, Sendable {
    case pause, resume, stop
    case light(Bool)
    case speed(PrintSpeed)
    case nozzle(Int)
    case bed(Int)
    case clearPlate
    case clearProblems

    /// The status shows the result of the command.
    func isDone(_ status: PrinterStatus) -> Bool {
        switch self {
        case .pause: status.phase != .printing && status.phase != .preparing
        case .resume: status.phase != .paused
        case .stop: !status.phase.hasPrint
        case let .light(isOn): status.isLightOn == isOn
        case let .speed(speed): status.speed == speed
        case let .nozzle(target): Int(status.nozzle?.target ?? 0) == target
        case let .bed(target): Int(status.bed?.target ?? 0) == target
        case .clearPlate: !status.needsClearPlate
        case .clearProblems: status.problems.isEmpty
        }
    }

    func isPossible(_ status: PrinterStatus) -> Bool {
        if self == .clearPlate {
            return status.needsClearPlate
        }
        guard status.phase != .offline else { return false }
        return switch self {
        case .pause: status.phase == .printing || status.phase == .preparing
        case .resume: status.phase == .paused
        case .stop: status.phase.hasPrint
        case .light: status.isLightOn != nil
        case .speed: status.phase == .printing || status.phase == .paused
        case .nozzle: status.canHeat && status.nozzle != nil && status.secondNozzle == nil
        case .bed: status.canHeat && status.bed != nil
        case .clearPlate: true
        case .clearProblems: !status.problems.isEmpty
        }
    }

    func perform(_ client: BambuddyClient, printer: Int) async throws {
        switch self {
        case .pause: try await client.pause(printer)
        case .resume: try await client.resume(printer)
        case .stop: try await client.stop(printer)
        case let .light(isOn): try await client.setLight(isOn, printer: printer)
        case let .speed(speed): try await client.setSpeed(speed, printer: printer)
        case let .nozzle(target): try await client.setNozzle(target, printer: printer)
        case let .bed(target): try await client.setBed(target, printer: printer)
        case .clearPlate: try await client.clearPlate(printer)
        case .clearProblems: try await client.clearProblems(printer)
        }
    }
}

public extension PrinterStatus {
    /// No print runs, so a change of the temperature cannot damage one.
    var canHeat: Bool {
        phase == .idle || phase == .finished || phase == .failed
    }

    func allows(_ command: PrinterCommand) -> Bool {
        command.isPossible(self)
    }
}

public enum PrinterDetailAction: Sendable {
    case pause, resume
    case requestStop, confirmStop, cancelStop
    case setLight(Bool)
    case setSpeed(PrintSpeed)
    case setNozzle(Int)
    case setBed(Int)
    case clearPlate, clearProblems
    case dismissError
}

public enum PrinterDetailMessage: Sendable {
    case snapshot(PrinterSnapshot)
    case accepted(Result<Bool, APIError>)
    case status(PrinterStatus)
    case timeout
}

public struct PrinterDetailState: Codable, Equatable, Sendable {
    public static let nozzleLimit = 300
    public static let bedLimit = 110

    public var snapshot: PrinterSnapshot
    /// The command that is in progress. The app sends no other command during this time.
    public var command: PrinterCommand?
    public var confirmsStop = false
    public var error: UserError?

    public var status: PrinterStatus {
        snapshot.status
    }

    /// The button for this command is active.
    public func canSend(_ command: PrinterCommand) -> Bool {
        self.command == nil && status.allows(command)
    }
}

public final class PrinterDetailModel: ScreenModel<PrinterDetailState, PrinterDetailAction, PrinterDetailMessage> {
    static let confirmationSeconds = 10

    private let client: BambuddyClient
    private let clock: any AppClock
    private let onStatus: @MainActor (PrinterStatus) -> Void

    init(
        snapshot: PrinterSnapshot, client: BambuddyClient, clock: any AppClock,
        onStatus: @escaping @MainActor (PrinterStatus) -> Void,
    ) {
        self.client = client
        self.clock = clock
        self.onStatus = onStatus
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
            return finishIfDone(&state)
        case .message(.accepted(.success)):
            return confirm(state.snapshot.id)
        case let .message(.accepted(.failure(error))):
            state.command = nil
            state.error = UserError(error)
        case let .message(.status(status)):
            state.snapshot.status = status
            // The list must show the same status.
            return .merge(finishIfDone(&state), .run { [onStatus] _ in onStatus(status) })
        case .message(.timeout):
            guard state.command != nil else { return .none }
            state.command = nil
            state.error = UserError(.notConfirmed)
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
        case let .setNozzle(target):
            return start(&state, .nozzle(target), within: 0 ... PrinterDetailState.nozzleLimit, target)
        case let .setBed(target):
            return start(&state, .bed(target), within: 0 ... PrinterDetailState.bedLimit, target)
        case .clearPlate: return start(&state, .clearPlate)
        case .clearProblems: return start(&state, .clearProblems)
        case .dismissError: state.error = nil
        }
        return .none
    }

    private func start(
        _ state: inout PrinterDetailState, _ command: PrinterCommand, within limits: ClosedRange<Int>, _ target: Int,
    ) -> Effect<PrinterDetailMessage> {
        guard limits.contains(target) else {
            state.error = UserError(.limit, reason: String(limits.upperBound))
            return .none
        }
        return start(&state, command)
    }

    private func start(
        _ state: inout PrinterDetailState, _ command: PrinterCommand,
    ) -> Effect<PrinterDetailMessage> {
        guard state.canSend(command), !command.isDone(state.status) else { return .none }
        state.command = command
        state.error = nil
        let printer = state.snapshot.id
        return .run(id: "command") { [client] send in
            await send(.accepted(attempt {
                try await command.perform(client, printer: printer)
                return true
            }))
        }
    }

    /// Reads the status each second until it shows the result.
    private func confirm(_ printer: Int) -> Effect<PrinterDetailMessage> {
        .run(id: "command") { [client, clock] send in
            for _ in 0 ..< Self.confirmationSeconds {
                if let status = try? await client.status(of: printer) {
                    send(.status(status))
                }
                guard await (try? clock.sleep(1)) != nil else { return }
            }
            send(.timeout)
        }
    }

    private func finishIfDone(_ state: inout PrinterDetailState) -> Effect<PrinterDetailMessage> {
        guard let command = state.command, command.isDone(state.status) else { return .none }
        state.command = nil
        return .cancel("command")
    }
}
