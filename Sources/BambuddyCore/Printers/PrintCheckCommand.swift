import BambuddyAPI
import ReflexKit

public extension PrinterDetailState {
    /// The value that a person selected, also while the printer did not confirm it.
    func isOn(_ check: PrintCheck) -> Bool {
        if case .check(check, let isOn, _) = command {
            return isOn
        }
        return status.checks?.isOn(check) ?? false
    }

    var sensitivity: CheckSensitivity {
        if case let .check(.spaghetti, _, sensitivity) = command {
            return sensitivity
        }
        return status.checks?.sensitivity ?? .medium
    }

    /// The app waits for the answer of the printer to this check.
    func isChanging(_ check: PrintCheck) -> Bool {
        if case .check(check, _, _) = command { true } else { false }
    }
}

extension PrinterDetailModel {
    /// For 3 seconds after a change, the server shows the wish of the person and ignores the printer.
    static let checkHold = 4.0
    static let checkAnswer = 2.0

    /// Asks the printer itself. An earlier status can only repeat the wish.
    func confirmCheck(_ printer: Int) -> Effect<PrinterDetailMessage> {
        .run(id: "command") { [client, clock] send in
            guard await (try? clock.sleep(Self.checkHold)) != nil else { return }
            // A server without this request still gets the regular reports of the printer.
            try? await client.refreshStatus(of: printer)
            guard await (try? clock.sleep(Self.checkAnswer)) != nil else { return }
            await send(.checked(attempt { try await client.status(of: printer) }))
        }
    }

    func finishCheck(
        _ state: inout PrinterDetailState, _ result: Result<PrinterStatus, APIError>,
    ) -> Effect<PrinterDetailMessage> {
        guard let command = state.command, command.isCheck else { return .none }
        state.command = nil
        guard case let .success(status) = result, status.phase != .offline else {
            state.error = UserError(.notConfirmed)
            return .none
        }
        state.snapshot.status = status
        if command.isDone(status) {
            state.successes += 1
        } else {
            state.error = UserError(.checkRefused)
        }
        return report(status)
    }
}
