import BambuddyAPI
import ReflexKit

public enum CalibrationAction: Sendable {
    case toggle(CalibrationPart)
    case request, confirm, cancel
    case dismissError
}

public enum CalibrationMessage: Sendable {
    case status(PrinterStatus)
    /// The status directly before the command does not permit a calibration.
    case blocked(PrinterStatus)
    case failed(APIError)
    case timeout
}

/// Why the app does not offer a calibration now.
public enum CalibrationObstacle: String, Codable, Sendable {
    case offline, inUse, plate
}

public struct CalibrationState: Codable, Equatable, Sendable {
    public var parts: [CalibrationPart]
    public var selection: Set<CalibrationPart> = [.bedLevel, .vibration]
    public var status: PrinterStatus
    /// The app asks if the plate is empty.
    public var isAsking = false
    /// The server has the command, and the printer did not show a step yet.
    public var isStarting = false
    /// The person saw a calibration, and it ended.
    public var hasEnded = false
    public var error: UserError?

    public var isRunning: Bool {
        status.isCalibrating
    }

    /// nil when a calibration can start.
    public var obstacle: CalibrationObstacle? {
        status.calibrationObstacle
    }

    public var canStart: Bool {
        obstacle == nil && !selection.isEmpty && !isStarting
    }
}

extension PrinterStatus {
    /// The server does not check this, so the app is the only guard.
    var calibrationObstacle: CalibrationObstacle? {
        if phase == .offline { return .offline }
        if needsClearPlate { return .plate }
        return canHeat && !isChangingFilament ? nil : .inUse
    }
}

/// Starts a calibration and shows its step. A person can stop it only on the display of the printer.
public final class CalibrationModel: ScreenModel<CalibrationState, CalibrationAction, CalibrationMessage> {
    static let confirmationSeconds = 20

    private let printer: Int
    private let client: BambuddyClient
    private let clock: any AppClock
    private let onStatus: @MainActor (PrinterStatus) -> Void

    init(
        snapshot: PrinterSnapshot, client: BambuddyClient, clock: any AppClock,
        onStatus: @escaping @MainActor (PrinterStatus) -> Void,
    ) {
        printer = snapshot.id
        self.client = client
        self.clock = clock
        self.onStatus = onStatus
        super.init(initialState: CalibrationState(
            parts: CalibrationPart.parts(
                of: snapshot.printer.model, hasTwoNozzles: snapshot.status.secondNozzle != nil,
            ),
            status: snapshot.status,
        ))
    }

    override public func update(_ state: inout CalibrationState, _ event: Event) -> Effect<CalibrationMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.status(status)):
            let wasRunning = state.isRunning
            state.status = status
            state.isAsking = state.isAsking && state.obstacle == nil
            if state.isRunning {
                state.hasEnded = false
                guard state.isStarting else { return .none }
                state.isStarting = false
                return .cancel("start")
            }
            if wasRunning, status.phase != .offline {
                state.hasEnded = true
            }
        case let .message(.blocked(status)):
            state.isStarting = false
            state.status = status
        case let .message(.failed(error)):
            state.isStarting = false
            state.error = UserError(error)
        case .message(.timeout):
            guard state.isStarting else { return .none }
            state.isStarting = false
            state.error = UserError(.notConfirmed)
        }
        return .none
    }

    private func act(_ state: inout CalibrationState, _ action: CalibrationAction) -> Effect<CalibrationMessage> {
        switch action {
        case let .toggle(part) where state.parts.contains(part) && !state.isStarting:
            if state.selection.remove(part) == nil {
                state.selection.insert(part)
            }
        case .toggle: break
        case .request: state.isAsking = state.canStart
        case .cancel: state.isAsking = false
        case .confirm:
            guard state.isAsking, state.canStart else { return .none }
            state.isAsking = false
            state.isStarting = true
            state.hasEnded = false
            state.error = nil
            return start(state.selection)
        case .dismissError: state.error = nil
        }
        return .none
    }

    /// A print can start on the server while the question is open, so the app reads the status first.
    private func start(_ parts: Set<CalibrationPart>) -> Effect<CalibrationMessage> {
        .run(id: "start") { [client, clock, printer, onStatus] send in
            let result = await attempt {
                let status = try await client.status(of: printer)
                guard status.calibrationObstacle == nil else { return status as PrinterStatus? }
                try await client.calibrate(parts, printer: printer)
                return nil
            }
            switch result {
            case let .failure(error): return send(.failed(error))
            case let .success(status?): return send(.blocked(status))
            case .success(nil): break
            }
            for _ in 0 ..< Self.confirmationSeconds {
                guard await (try? clock.sleep(1)) != nil else { return }
                if let status = try? await client.status(of: printer), status.isCalibrating {
                    onStatus(status)
                    return send(.status(status))
                }
            }
            send(.timeout)
        }
    }
}
