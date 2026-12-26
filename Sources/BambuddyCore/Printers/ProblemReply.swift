import BambuddyAPI
import ReflexKit

/// The answer of a person to one problem.
public struct ProblemReply: Codable, Equatable, Sendable {
    public var code: String
    public var job: String?
    public var answer: ProblemAnswer
    /// The phase when the person selected the answer. A different phase shows that the printer did it.
    public var phase: PrinterPhase

    func isOpen(in status: PrinterStatus) -> Bool {
        status.problems.contains { $0.code == code && $0.job == job && $0.answers.contains(answer) }
    }

    func isDone(_ status: PrinterStatus) -> Bool {
        status.phase != phase || !status.problems.contains { $0.code == code && $0.job == job }
    }
}

public extension ProblemAnswer {
    /// The app asks before it sends this answer.
    var hasRisk: Bool {
        switch group {
        case .stop, .ignore, .resumeWithDefect, .abort, .silenceAlarm: true
        default: false
        }
    }

    /// The problem can stay after this answer, so the answer of the printer is the only result.
    internal var hasNoResult: Bool {
        switch group {
        case .confirm, .readNozzle, .stopDrying, .stopPurification, .silenceAlarm: true
        default: false
        }
    }

    /// The AMS moves the filament after this answer.
    internal var movesFilament: Bool {
        switch group {
        case .retry, .done, .abort: true
        default: false
        }
    }
}

public extension PrinterDetailState {
    /// The button for this answer is active.
    func canAnswer(_ problem: PrinterProblem, _ answer: ProblemAnswer) -> Bool {
        guard status.phase != .offline else { return false }
        return answer == .camera || canSend(.answer(reply(problem, answer)))
    }

    func isSending(_ problem: PrinterProblem, _ answer: ProblemAnswer) -> Bool {
        guard case let .answer(reply) = command else { return false }
        return reply.code == problem.code && reply.answer == answer
    }

    internal func reply(_ problem: PrinterProblem, _ answer: ProblemAnswer) -> ProblemReply {
        ProblemReply(code: problem.code, job: problem.job, answer: answer, phase: status.phase)
    }
}

extension PrinterDetailModel {
    func answer(_ state: inout PrinterDetailState, _ action: PrinterDetailAction) -> Effect<PrinterDetailMessage> {
        switch action {
        case let .answer(code, answer):
            guard let problem = state.status.problems.first(where: { $0.code == code }),
                  problem.answers.contains(answer), state.canAnswer(problem, answer)
            else { return .none }
            if answer == .camera {
                return open(&state, .camera)
            }
            let reply = state.reply(problem, answer)
            guard answer.hasRisk else { return start(&state, .answer(reply)) }
            state.question = reply
        case .confirmAnswer:
            guard let reply = state.question else { return .none }
            state.question = nil
            return start(&state, .answer(reply))
        case .cancelAnswer: state.question = nil
        default: break
        }
        return .none
    }

    /// The printer can be late, so the status decides. The app does not send the answer again.
    func checkAfterSilence(_ printer: Int) -> Effect<PrinterDetailMessage> {
        .run(id: "command") { [client] send in
            if let status = try? await client.status(of: printer) {
                send(.status(status))
            }
            send(.timeout)
        }
    }

    func closeOldQuestion(_ state: inout PrinterDetailState) {
        guard let reply = state.question else { return }
        if !state.status.allows(.answer(reply)) || reply.isDone(state.status) {
            state.question = nil
        }
    }
}
