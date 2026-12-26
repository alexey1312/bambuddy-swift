import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Projects")
    struct ProjectModelTests {
        private func start(prepare: (DemoServer) async -> Void = { _ in }) async throws -> (Driver, ProjectsModel) {
            let app = await Driver(prepare: prepare)
            app.open("models")
            app.perform("selectModelsPage", .object(["page": .string("projects")]))
            let projects = try #require(app.app.main?.projects)
            await app.until("the projects are there") { projects.state.hasLoaded || projects.state.listError != nil }
            return (app, projects)
        }

        private func open(_ app: Driver, _ projects: ProjectsModel, _ id: Int) async {
            app.perform("openProject", id: id)
            await app.until("the project is there") {
                projects.state.project?.id == id && projects.state.parts != nil && projects.state.hasPrints
            }
        }

        private func changes(_ app: Driver) async -> [DemoServer.Entry] {
            await app.server.log.filter { $0.path.hasPrefix("projects/") && $0.method != "GET" }
        }

        private func bodies(_ app: Driver) async -> [String] {
            await changes(app).map { String(decoding: $0.body ?? Data(), as: UTF8.self) }
        }

        private func step(_ app: Driver, _ id: Int, _ number: Int) {
            app.perform("changePart", .object(["step": .object([
                "id": .number(Double(id)), "by": .number(Double(number)),
            ])]))
        }

        // MARK: List and prints

        @Test("The list shows the active projects, and all of them on demand")
        func list() async throws {
            let (app, projects) = try await start()
            #expect(projects.state.visible.map(\.status).allSatisfy { $0 == .active })
            app.perform("showAll", .object(["isOn": .bool(true)]))
            #expect(projects.state.visible.last?.status == .completed)
            let garden = try #require(projects.state.projects.first { $0.id == 2 })
            #expect(garden.progress == nil)
        }

        @Test("A project with many prints loads them in parts")
        func manyPrints() async throws {
            let (app, projects) = try await start { await $0.fillProject(2, prints: 130) }
            await open(app, projects, 2)
            #expect(projects.state.prints.count == 100 && projects.state.hasMorePrints)
            #expect(!projects.state.hidesPrints)
            app.perform("showMorePrints")
            await app.until("all prints are there") { !projects.state.hasMorePrints }
            #expect(projects.state.prints.count > 130 - 1)
            #expect(Set(projects.state.prints.map(\.id)).count == projects.state.prints.count)
        }

        @Test("The app says that the account may not see some prints")
        func hiddenPrints() async throws {
            let (app, projects) = try await start {
                await $0.fillProject(2, prints: 3)
                let id = await $0.newestPrint(ofProject: 2)
                await $0.hidePrint(id)
            }
            await open(app, projects, 2)
            #expect(projects.state.hidesPrints)
        }

        @Test("A print of a project opens in the history")
        func openPrint() async throws {
            let (app, projects) = try await start { await $0.fillProject(2, prints: 60) }
            await open(app, projects, 2)
            let print = try #require(projects.state.prints.last)
            app.perform("openPrint", id: print.id)
            let archive = try #require(app.app.main?.archive)
            await app.until("the print is open") { archive.state.openedPrint?.id == print.id }
            #expect(app.app.main?.state.section == .history)
            await app.until("the history is there") { archive.state.hasLoaded }
            #expect(archive.state.openedPrint?.id == print.id)
        }

        // MARK: Parts

        @Test("Some taps on plus send one request with the complete number")
        func count() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            for _ in 0 ..< 3 {
                step(app, 1, 1)
            }
            #expect(projects.state.parts?.first?.acquired == 11)
            #expect(await changes(app).isEmpty)
            await app.clock.advance(1)
            await app.until("the server has the number") { projects.state.unsent.isEmpty }
            #expect(await bodies(app) == [#"{"quantity_acquired":11}"#])
            app.perform("completePart", id: 1)
            #expect(projects.state.parts?.first?.isComplete == true)
        }

        @Test("A number does not go below zero")
        func lowerLimit() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            step(app, 3, -1)
            await app.clock.advance(1)
            #expect(projects.state.parts?.last?.acquired == 0)
            #expect(await changes(app).isEmpty)
        }

        @Test("After a refusal, the row shows the number of the server")
        func refusedCount() async throws {
            let (app, projects) = try await start { await $0.fail("projects/1/bom/1", status: 403) }
            await open(app, projects, 1)
            step(app, 1, 1)
            await app.clock.advance(1)
            await app.until("the number is old again") { projects.state.parts?.first?.acquired == 8 }
            #expect(projects.state.error?.kind == .forbidden)
        }

        @Test("The app sends a number when the person leaves the page early", arguments: [true, false])
        func leavesEarly(closes: Bool) async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            step(app, 1, 1)
            if closes {
                app.perform("closeProject")
            } else {
                app.open("queue")
            }
            await app.until("the server has the number") { await !changes(app).isEmpty }
            #expect(await bodies(app) == [#"{"quantity_acquired":9}"#])
        }

        @Test("A part gets a new value, and a delete needs a confirmation")
        func editPart() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            app.perform("addPart")
            projects.send(.savePart)
            #expect(await changes(app).isEmpty)
            var draft = PartDraft()
            draft.name = "Glue"
            draft.price = "3,5"
            draft.link = "ftp://example.com"
            projects.send(.changePartForm(draft))
            #expect(projects.state.part?.hasWrongLink == true)
            draft.link = "https://example.com"
            projects.send(.changePartForm(draft))
            app.perform("savePart")
            await app.until("the part is there") { projects.state.parts?.last?.name == "Glue" }
            #expect(projects.state.parts?.last?.price == 3.5)
            #expect(projects.state.part == nil)
            let id = try #require(projects.state.parts?.last?.id)
            app.perform("editPart", id: id)
            app.perform("confirmDeletePart")
            #expect(await changes(app).count == 1)
            app.perform("requestDeletePart")
            app.perform("confirmDeletePart")
            await app.until("the part is gone") { projects.state.parts?.contains { $0.id == id } == false }
        }

        @Test("A link of a part that is not a web page has no button")
        func unsafeLink() async throws {
            let (app, projects) = try await start {
                await $0.setPart(1, ofProject: 1, link: "javascript:alert(1)")
            }
            await open(app, projects, 1)
            #expect(projects.state.parts?.first?.link != nil)
            #expect(projects.state.parts?.first?.page == nil)
            #expect(projects.state.parts?[1].page != nil)
        }

        // MARK: Form

        @Test("A new project needs only a name, and the app opens it")
        func newProject() async throws {
            let (app, projects) = try await start()
            app.perform("newProject")
            let form = try #require(app.app.main?.projectForm)
            await app.until("the form is open") { form.state.draft != nil }
            #expect(app.screen == "projectForm")
            app.perform("saveProject")
            #expect(await changes(app).isEmpty)
            var draft = try #require(form.state.draft)
            draft.name = " Shelf "
            form.send(.edit(draft))
            app.perform("saveProject")
            await app.until("the project is open") { projects.state.project?.name == "Shelf" }
            #expect(form.state.draft == nil)
        }

        @Test("A change of the date sends no other value")
        func onlyDate() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            app.perform("editProject")
            let form = try #require(app.app.main?.projectForm)
            await app.until("the form is open") { form.state.draft != nil }
            var draft = try #require(form.state.draft)
            draft.dueDay = "2027-02-01"
            form.send(.edit(draft))
            app.perform("saveProject")
            await app.until("the date is new") { projects.state.project?.dueDay == "2027-02-01" }
            #expect(await bodies(app) == [#"{"due_date":"2027-02-01T00:00:00"}"#])
        }

        @Test("An empty field removes the value on the server")
        func clears() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            app.perform("editProject")
            let form = try #require(app.app.main?.projectForm)
            await app.until("the form is open") { form.state.draft != nil }
            var draft = try #require(form.state.draft)
            (draft.dueDay, draft.tags, draft.budget, draft.link) = (nil, "", "", "")
            form.send(.edit(draft))
            app.perform("saveProject")
            await app.until("the form is closed") { form.state.draft == nil }
            await app.until("the values are gone") { projects.state.project?.dueDay == nil }
            let project = try #require(projects.state.project)
            #expect(project.tags.isEmpty && project.budget == nil && project.link == nil)
        }

        @Test("The form keeps a goal that the server cannot remove")
        func goalStays() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            app.perform("editProject")
            let form = try #require(app.app.main?.projectForm)
            await app.until("the form is open") { form.state.draft != nil }
            var draft = try #require(form.state.draft)
            draft.partGoal = ""
            form.send(.edit(draft))
            #expect(form.state.keepsPartGoal)
            app.perform("saveProject")
            #expect(form.state.draft?.partGoal == "10")
            #expect(await changes(app).isEmpty)
        }

        @Test("A wrong link stays in the form, and a refusal keeps the values")
        func refusals() async throws {
            let (app, _) = try await start { await $0.fail("projects/", status: 400) }
            // The list has the same path, so it comes after the repair.
            await app.server.heal()
            app.perform("refresh")
            app.perform("newProject")
            let form = try #require(app.app.main?.projectForm)
            await app.until("the form is open") { form.state.draft != nil }
            var draft = try #require(form.state.draft)
            draft.name = "Shelf"
            draft.link = "javascript:alert(1)"
            form.send(.edit(draft))
            app.perform("saveProject")
            #expect(form.state.draft?.hasWrongLink == true)
            #expect(await changes(app).isEmpty)
            draft.link = ""
            form.send(.edit(draft))
            await app.server.fail("projects/", status: 400, body: #"{"detail":"Name is taken"}"#)
            app.perform("saveProject")
            await app.until("the reason is there") { form.state.error?.reason == "Name is taken" }
            #expect(form.state.draft?.name == "Shelf")
            app.perform("closeForm")
            #expect(form.state.asksDiscard)
        }

        @Test("A delete needs a confirmation, and the prints and the sub-projects stay")
        func delete() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            let print = try #require(projects.state.prints.first?.id)
            app.perform("editProject")
            let form = try #require(app.app.main?.projectForm)
            await app.until("the form is open") { form.state.draft != nil }
            app.perform("requestDelete")
            app.perform("cancelDelete")
            app.perform("confirmDelete")
            #expect(await changes(app).isEmpty)
            app.perform("requestDelete")
            app.perform("confirmDelete")
            await app.until("the project is gone") { !projects.state.projects.contains { $0.id == 1 } }
            #expect(projects.state.opened == nil)
            await app.until("the sub-project has no parent") {
                projects.state.projects.first { $0.id == 4 }?.parentID == nil
            }
            #expect(await app.server.hasPrint(print))
        }

        @Test("A person completes a project and opens it again")
        func status() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 2)
            app.perform("setStatus", .object(["status": .string("completed")]))
            await app.until("the project is complete") { projects.state.project?.status == .completed }
            #expect(!projects.state.visible.contains { $0.id == 2 })
            app.perform("setStatus", .object(["status": .string("active")]))
            await app.until("the project is active") { projects.state.project?.status == .active }
        }

        // MARK: Rights

        @Test("An account without the right sees the projects and changes nothing")
        func readOnly() async throws {
            let (app, projects) = try await start()
            await open(app, projects, 1)
            var rights = ProjectRights()
            (rights.changes, rights.creates, rights.deletes) = (false, false, false)
            projects.receive(.rights(rights))
            step(app, 1, 1)
            for action in ["newProject", "editProject", "addPart"] {
                app.perform(action)
            }
            await app.clock.advance(1)
            #expect(projects.state.parts?.first?.acquired == 8)
            #expect(projects.state.part == nil)
            #expect(app.app.main?.projectForm.state.draft == nil)
            #expect(await changes(app).isEmpty)
        }

        @Test("A refused list shows its reason, and the library works")
        func refusedList() async throws {
            let (app, projects) = try await start { await $0.fail("projects/", status: 403) }
            #expect(projects.state.listError?.kind == .forbidden)
            app.perform("selectModelsPage", .object(["page": .string("library")]))
            let library = try #require(app.app.main?.library)
            await app.until("the library is there") { library.state.hasLoaded }
        }
    }

    @MainActor
    @Suite("Project of a print")
    struct PrintProjectTests {
        private func start(
            _ print: (ArchivedPrint) -> Bool, prepare: (DemoServer) async -> Void = { _ in },
        ) async throws -> (Driver, PrintProjectModel, Int) {
            let app = await Driver(prepare: prepare)
            app.open("history")
            let main = try #require(app.app.main)
            await app.until("the history is there") { main.archive.state.hasLoaded }
            let id = try #require(main.archive.state.prints.first(where: print)?.id)
            app.perform("openPrint", id: id)
            app.perform("chooseProject")
            await app.until("the projects are there") { main.printProject.state.projects != nil }
            return (app, main.printProject, id)
        }

        private func project(_ app: Driver, of id: Int) -> Int? {
            app.app.main?.archive.state.prints.first { $0.id == id }?.projectID
        }

        @Test("A print goes into a project, and out of it")
        func addsAndRemoves() async throws {
            let (app, choice, id) = try await start { $0.projectID == nil }
            #expect(app.screen == "printProject")
            app.perform("selectProject", id: 2)
            await app.until("the print is in the project") { project(app, of: id) == 2 }
            #expect(choice.state.print == nil && choice.state.successes == 1)
            app.perform("chooseProject")
            await app.until("the projects are there") { choice.state.projects != nil }
            app.perform("removeFromProject")
            await app.until("the print has no project") { project(app, of: id) == nil }
            #expect(await app.server.project(ofPrint: id) == nil)
        }

        @Test("A move from a different project needs a confirmation")
        func moves() async throws {
            let (app, choice, id) = try await start { $0.projectID == 1 }
            app.perform("selectProject", id: 2)
            #expect(choice.state.moveTo == 2)
            #expect(choice.state.print?.projectName == "Desk lamp")
            app.perform("cancelMove")
            app.perform("confirmMove")
            #expect(await app.server.project(ofPrint: id) == 1)
            app.perform("selectProject", id: 2)
            app.perform("confirmMove")
            await app.until("the print is in the new project") { project(app, of: id) == 2 }
        }

        @Test("The app says that the account may not change this print")
        func refused() async throws {
            let (app, choice, id) = try await start { $0.projectID == nil }
            await app.server.lockPrint(id)
            app.perform("selectProject", id: 2)
            await app.until("the refusal is there") { choice.state.isRefused }
            #expect(project(app, of: id) == nil)
        }
    }
}
