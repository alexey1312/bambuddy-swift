import Foundation

/// An answer that the server sends to the printer. The raw values are the names of the API, also with their errors.
public enum ProblemAnswer: String, Codable, Sendable, CaseIterable {
    case resume = "RESUME_PRINTING"
    case resumeSolved = "RESUME_PRINTING_PROBELM_SOLVED"
    case solvedResume = "PROBLEM_SOLVED_RESUME"
    case loadedResume = "FILAMENT_LOAD_RESUME"
    case proceed = "PROCEED"
    case checkedResume = "DBL_CHECK_RESUME"
    case resumeWithDefect = "RESUME_PRINTING_DEFECTS"
    case ignoreResume = "IGNORE_RESUME"
    case ignoreAlways = "IGNORE_NO_REMINDER_NEXT_TIME"
    case ignoreNextTime = "DONT_REMIND_NEXT_TIME"
    case stop = "STOP_PRINTING"
    case filamentContinue = "CONTINUE"
    case retryExtruded = "RETRY_FILAMENT_EXTRUDED"
    case retrySolved = "RETRY_PROBLEM_SOLVED"
    case checkedRetry = "DBL_CHECK_RETRY"
    case extruded = "FILAMENT_EXTRUDED"
    case checkedDone = "DBL_CHECK_DONE"
    case abort = "ABORT"
    case confirm = "OK_BUTTON"
    case checkedConfirm = "DBL_CHECK_OK"
    case confirmAlways = "NO_REMINDER_NEXT_TIME"
    case readNozzle = "REFRESH_NOZZLE"
    case stopDrying = "STOP_DRYING"
    case stopPurification = "DISABLE_PURIFICATION"
    case silenceAlarm = "TURN_OFF_FIRE_ALARM"
    /// The app opens its camera. The printer gets no command.
    case camera = "JUMP_TO_LIVEVIEW"

    /// The answers of one group have the same button.
    public enum Group: Sendable {
        case resume, resumeWithDefect, ignore, stop, retry, done, abort, confirm
        case readNozzle, stopDrying, stopPurification, silenceAlarm, camera
    }

    public var group: Group {
        switch self {
        case .resume, .resumeSolved, .solvedResume, .loadedResume, .proceed, .checkedResume: .resume
        case .resumeWithDefect: .resumeWithDefect
        case .ignoreResume, .ignoreAlways, .ignoreNextTime: .ignore
        case .stop: .stop
        case .filamentContinue, .retryExtruded, .retrySolved, .checkedRetry: .retry
        case .extruded, .checkedDone: .done
        case .abort: .abort
        case .confirm, .checkedConfirm, .confirmAlways: .confirm
        case .readNozzle: .readNozzle
        case .stopDrying: .stopDrying
        case .stopPurification: .stopPurification
        case .silenceAlarm: .silenceAlarm
        case .camera: .camera
        }
    }

    /// The first answer of each group, in the order of the server. The app ignores a name that it does not know.
    static func known(_ names: [String]) -> [ProblemAnswer] {
        names.compactMap(ProblemAnswer.init).reduce(into: []) { answers, answer in
            if !answers.contains(where: { $0.group == answer.group }) {
                answers.append(answer)
            }
        }
    }
}

public extension PrinterProblem {
    /// The server accepts an answer only with a full code of 8 or 16 hexadecimal digits.
    var hasFullCode: Bool {
        (code.count == 8 || code.count == 16) && code.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    /// The printer waits for an answer that a person can give only on its display.
    var needsDisplay: Bool {
        hasFullCode && hasAction && answers.isEmpty
    }
}

public extension BambuddyClient {
    /// The server waits up to 2.5 seconds for the printer. It answers 502 when the printer sends nothing.
    func answer(_ answer: ProblemAnswer, code: String, job: String?, printer: Int) async throws {
        var body = ["print_error": code, "action": answer.rawValue]
        body["job_id"] = job
        _ = try await call("POST", "printers/\(printer)/hms/execute-action", body: body)
    }
}
