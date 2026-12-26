import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Answers to a problem")
    struct ProblemTests {
        private static let code = "0300010000010001"

        /// The printer 3 has a paused print and a problem with these answers of the server.
        private func open(
            _ actions: [String], code: String = code,
        ) async throws -> (Driver, PrinterDetailModel) {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            await app.server.change(printer: 3) {
                $0.problem = (code: code, severity: 1, text: "A simulated problem", actions: actions)
            }
            app.perform("openPrinter", id: 3)
            let model = try #require(app.app.main?.printers.detail)
            await app.until("the problem is visible") { model.state.status.problems.first?.code == code }
            return (app, model)
        }

        private func answer(_ app: Driver, _ answer: ProblemAnswer, code: String = code) {
            app.perform("answer", .object([
                "reply": .object(["code": .string(code), "answer": .string(answer.rawValue)]),
            ]))
        }

        private func bodies(_ app: Driver) async -> [[String: String]] {
            await app.requests("printers/3/hms/execute-action").map {
                (try? JSONDecoder().decode([String: String].self, from: $0.body ?? Data())) ?? [:]
            }
        }

        @Test("The answer goes to the server with the full code and the job, and the print continues")
        func solved() async throws {
            let (app, model) = try await open(["PROBLEM_SOLVED_RESUME", "STOP_PRINTING"])
            #expect(model.state.status.problems[0].answers == [.solvedResume, .stop])
            answer(app, .solvedResume)
            #expect(model.state.command != nil)
            await app.until("the print continues") { model.state.command == nil }
            #expect(model.state.status.phase == .printing)
            #expect(model.state.status.problems.isEmpty)
            #expect(model.state.error == nil)
            #expect(model.state.successes == 1)
            #expect(await bodies(app) == [
                ["print_error": Self.code, "action": "PROBLEM_SOLVED_RESUME", "job_id": "demo-3"],
            ])
        }

        @Test("An unknown answer and an answer of the display have no button")
        func unknown() async throws {
            let (app, model) = try await open(["CHECK_ASSISTANT", "NEW_THING"])
            #expect(model.state.status.problems[0].answers.isEmpty)
            #expect(model.state.status.problems[0].needsDisplay)
            answer(app, .solvedResume)
            #expect(model.state.command == nil)
            #expect(await bodies(app).isEmpty)
        }

        @Test("A problem without a full code has no answer")
        func shortCode() async throws {
            let (_, model) = try await open(["RESUME_PRINTING"], code: "0x20054")
            #expect(model.state.status.problems[0].answers.isEmpty)
            #expect(!model.state.status.problems[0].needsDisplay)
        }

        @Test("The camera opens in the app and sends nothing")
        func camera() async throws {
            let (app, model) = try await open(["JUMP_TO_LIVEVIEW"])
            answer(app, .camera)
            #expect(model.state.panel == .camera)
            #expect(model.state.command == nil)
            #expect(await bodies(app).isEmpty)
        }

        @Test("A risk needs a confirmation", arguments: [
            ("IGNORE_RESUME", ProblemAnswer.ignoreResume), ("STOP_PRINTING", .stop),
            ("RESUME_PRINTING_DEFECTS", .resumeWithDefect), ("ABORT", .abort),
            ("TURN_OFF_FIRE_ALARM", .silenceAlarm),
        ])
        func risk(name: String, reply: ProblemAnswer) async throws {
            let (app, model) = try await open([name])
            answer(app, reply)
            #expect(model.state.question?.answer == reply)
            app.perform("cancelAnswer")
            app.perform("confirmAnswer")
            #expect(model.state.question == nil)
            #expect(await bodies(app).isEmpty)
            answer(app, reply)
            app.perform("confirmAnswer")
            await app.until("the command ends") { model.state.command == nil }
            #expect(model.state.error == nil)
            #expect(await bodies(app).map { $0["action"] } == [name])
        }

        @Test("The question closes when the problem is gone")
        func late() async throws {
            let (app, model) = try await open(["IGNORE_RESUME"])
            answer(app, .ignoreResume)
            await app.server.change(printer: 3) { $0.problem = nil }
            await app.until("the question is closed") { model.state.question == nil }
            app.perform("confirmAnswer")
            #expect(await bodies(app).isEmpty)
        }

        @Test("The app does not send an answer again when the printer does not confirm it")
        func silent() async throws {
            let (app, model) = try await open(["PROBLEM_SOLVED_RESUME"])
            await app.server.fail("printers/3/hms/execute-action", status: 502)
            answer(app, .solvedResume)
            await app.until("the message is visible") { model.state.error?.kind == .notConfirmed }
            #expect(model.state.command == nil)
            #expect(await bodies(app).count == 1)
        }

        @Test("A late result of the printer is a success, also after the answer 502")
        func lateSuccess() async throws {
            let (app, model) = try await open(["PROBLEM_SOLVED_RESUME"])
            await app.server.fail("printers/3/hms/execute-action", status: 502)
            await app.server.setSocketAvailable(false)
            await app.server.change(printer: 3) { $0.problem = nil }
            answer(app, .solvedResume)
            #expect(model.state.command != nil)
            await app.until("the command ends") { model.state.command == nil }
            #expect(model.state.error == nil)
            #expect(await bodies(app).count == 1)
        }

        @Test("Hide does not continue the print")
        func hide() async throws {
            let (app, model) = try await open(["PROBLEM_SOLVED_RESUME"])
            app.perform("clearProblems")
            await app.until("the problem is hidden") { model.state.status.problems.isEmpty }
            #expect(model.state.status.phase == .paused)
        }

        @Test("A stop replaces an answer that waits")
        func stop() async throws {
            let (app, model) = try await open(["RETRY_PROBLEM_SOLVED"])
            await app.server.setIgnoresCommands(true)
            answer(app, .retrySolved)
            #expect(model.state.command != nil)
            app.perform("requestStop")
            #expect(model.state.confirmsStop)
        }
    }
}
