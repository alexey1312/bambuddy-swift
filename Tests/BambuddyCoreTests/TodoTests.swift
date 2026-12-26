import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("What to do now")
    struct TodoTests {
        private func queue(_ prepare: (DemoServer) async -> Void = { _ in }) async throws -> (Driver, QueueModel) {
            let app = await Driver(prepare: prepare)
            app.open("queue")
            let queue = try #require(app.app.main?.queue)
            await app.until("the queue is loaded") { queue.state.hasLoaded }
            return (app, queue)
        }

        @Test("The list has the printers with a task, and what they need")
        func list() async throws {
            let (app, queue) = try await queue()
            await app.until("the list is loaded") { !queue.state.todo.isEmpty }
            #expect(queue.state.todo.map(\.name) == ["Studio", "Office"])
            #expect(queue.state.todo.flatMap(\.entries).map(\.kind) == [.start, .loadFilament])
            #expect(queue.state.taskCount == 2)
            let filament = try #require(queue.state.todo.last?.entries.first?.filaments.first)
            #expect(filament.isShort)
            #expect(filament.slots.map(\.slot) == [3])
            #expect(filament.slots.first?.remainingGrams == 40)
        }

        @Test("The app asks before it tells the server that the plate is clear")
        func clearPlate() async throws {
            let (app, queue) = try await queue {
                await $0.change(printer: 1) {
                    $0.activity = .finished
                    $0.needsClearPlate = true
                }
            }
            let task = TodoTask.clearPlate(printer: 1)
            func isListed() -> Bool {
                queue.state.todo.contains { group in group.entries.contains { TodoTask($0, in: group) == task } }
            }
            await app.until("the plate needs a person") { isListed() }
            queue.send(.requestTask(task))
            #expect(queue.state.task == task)
            app.perform("cancelTask")
            #expect(await app.requests("printers/1/clear-plate").isEmpty)
            queue.send(.requestTask(task))
            app.perform("confirmTask")
            await app.until("the task is gone") { queue.state.busyTask == nil && !isListed() }
            #expect(await app.requests("printers/1/clear-plate").count == 1)
            #expect(queue.state.successes == 1)
        }

        @Test("A refused command keeps the task and shows the reason")
        func refusal() async throws {
            let (app, queue) = try await queue { await $0.hold(model: "P1S") }
            await app.until("the list is loaded") { queue.state.todo.count == 3 }
            #expect(queue.state.todo.last?.name == "P1S")
            #expect(queue.state.todo.last?.entries.first?.printers == ["Office"])
            await app.server.fail("queue/model/P1S/resume", status: 403)
            queue.send(.requestTask(.resumeModel("P1S")))
            app.perform("confirmTask")
            await app.until("the reason is there") { queue.state.error?.kind == .forbidden }
            #expect(queue.state.todo.count == 3)
        }

        @Test("The queue continues for a model after a failed print")
        func resume() async throws {
            let (app, queue) = try await queue { await $0.hold(model: "P1S") }
            await app.until("the list is loaded") { queue.state.todo.count == 3 }
            queue.send(.requestTask(.resumeModel("P1S")))
            app.perform("confirmTask")
            await app.until("the model is gone") { queue.state.todo.count == 2 }
        }

        @Test("An old server has a queue and no list")
        func oldServer() async throws {
            let (app, queue) = try await queue { await $0.removeTodo() }
            await app.until("the app asks") { await !app.requests("queue/todo").isEmpty }
            #expect(queue.state.todo.isEmpty)
            #expect(queue.state.error == nil)
        }

        @Test("An unknown kind does not break the list")
        func unknownKind() throws {
            let text = """
            {"printer_id": null, "printer_name": "", "target_model": "X1C", "entries": [
                {"kind": "feed_the_cat", "jobs": []},
                {"kind": "restore_file", "jobs": [{"id": 1, "name": "Hook"}], "detail": "Hook.3mf"}
            ]}
            """
            let group = try JSONDecoder().decode(TodoGroup.self, from: Data(text.utf8))
            #expect(group.printer == nil)
            #expect(group.entries.map(\.kind) == [.missingFile])
            #expect(group.entries.first?.detail == "Hook.3mf")
        }
    }
}
