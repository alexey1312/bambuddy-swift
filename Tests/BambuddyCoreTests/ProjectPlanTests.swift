import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Plan of a project")
    struct ProjectPlanTests {
        private func start(
            _ id: Int = 1, prepare: (DemoServer) async -> Void = { _ in },
        ) async throws -> (Driver, ProjectsModel) {
            let app = await Driver(prepare: prepare)
            app.open("models")
            app.perform("selectModelsPage", .object(["page": .string("projects")]))
            let projects = try #require(app.app.main?.projects)
            await app.until("the projects are there") { projects.state.hasLoaded }
            app.perform("openProject", id: id)
            await app.until("the project is there") {
                projects.state.project?.id == id && projects.state.plan.currency != nil
            }
            return (app, projects)
        }

        @Test("The costs have the sub-projects and the parts in the currency of the server")
        func costs() async throws {
            let (_, projects) = try await start()
            let costs = try #require(projects.state.project?.costs)
            #expect(abs(costs.parts - (12 * 0.1 + 9.5 + 4)) < 0.001)
            #expect(costs.filament > 0 && costs.energy > 0)
            #expect(costs.total == costs.filament + costs.energy + costs.wear + costs.parts)
            #expect(projects.state.plan.currency == "EUR")
        }

        @Test("The queue of a project has the names and opens the section")
        func queue() async throws {
            let (app, projects) = try await start()
            let items = try #require(projects.state.plan.queue)
            #expect(items.map(\.id) == [15] && items[0].name != "#15")
            #expect(projects.state.plan.events?.first?.kind == .queued)
            app.perform("openQueue")
            await app.until("the queue is open") { app.app.main?.state.section == .queue }
        }

        @Test("The page works when the account may not read the queue and the events")
        func refused() async throws {
            let (_, projects) = try await start {
                await $0.fail("projects/1/queue", status: 403)
                await $0.fail("projects/1/timeline", status: 403)
            }
            #expect(projects.state.plan.queue == nil && projects.state.plan.events == nil)
            #expect(projects.state.error == nil)
        }

        @Test("A project gets a parent, but never one that is below it")
        func parent() async throws {
            let (app, projects) = try await start()
            #expect(projects.state.children.map(\.id) == [4])
            app.perform("editProject")
            let form = try #require(app.app.main?.projectForm)
            await app.until("the form is open") { form.state.draft != nil }
            #expect(form.state.parents.map(\.id) == [2])
            var draft = try #require(form.state.draft)
            draft.parentID = 2
            form.send(.edit(draft))
            app.perform("saveProject")
            await app.until("the project has a parent") { projects.state.parent?.id == 2 }
            app.perform("editProject")
            await app.until("the form is open") { form.state.draft != nil }
            draft.parentID = nil
            form.send(.edit(draft))
            app.perform("saveProject")
            await app.until("the project has no parent") { projects.state.project?.parentID == nil }
            let last = await app.server.log.last { $0.method == "PATCH" }
            #expect(last.map { String(decoding: $0.body ?? Data(), as: UTF8.self) } == #"{"parent_id":0}"#)
        }

        @Test("An item of the queue goes into a project")
        func addItem() async throws {
            let app = await Driver()
            app.open("queue")
            let main = try #require(app.app.main)
            await app.until("the queue is there") { main.queue.state.hasLoaded }
            app.perform("chooseProjectForItem", id: 11)
            await app.until("the projects are there") { main.printProject.state.projects != nil }
            #expect(app.screen == "printProject")
            app.perform("selectProject", id: 2)
            await app.until("the choice is closed") { !main.printProject.state.isOpen }
            #expect(main.printProject.state.successes == 1)
            let log = await app.server.log
            #expect(log.contains { $0.path == "projects/2/add-queue" })
        }
    }
}
