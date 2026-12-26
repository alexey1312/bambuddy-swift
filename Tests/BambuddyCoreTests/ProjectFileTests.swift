import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Templates and files of a project")
    struct ProjectFileTests {
        private func start(
            _ id: Int? = 1, prepare: (DemoServer) async -> Void = { _ in },
        ) async throws -> (Driver, ProjectsModel, ProjectTransferModel) {
            let app = await Driver(prepare: prepare)
            app.open("models")
            app.perform("selectModelsPage", .object(["page": .string("projects")]))
            let main = try #require(app.app.main)
            await app.until("the projects are there") { main.projects.state.hasLoaded }
            if let id {
                app.perform("openProject", id: id)
                await app.until("the project is there") {
                    main.projects.state.project?.id == id && main.projects.state.plan.files != nil
                }
            }
            return (app, main.projects, main.projectTransfer)
        }

        private func file(_ name: String, _ text: String) throws -> URL {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try Data(text.utf8).write(to: url)
            return url
        }

        private func changes(_ app: Driver) async -> [String] {
            await app.server.log.filter { $0.method != "GET" }.map { $0.method + " " + $0.path }
        }

        // MARK: Templates

        @Test("A template is not between the projects, and a new project gets its parts")
        func useTemplate() async throws {
            let (app, projects, _) = try await start(nil)
            #expect(!projects.state.projects.contains { $0.id == 5 })
            #expect(projects.state.templates.map(\.templateName) == ["Birthday box"])
            app.perform("chooseTemplate", id: 5)
            app.perform("useTemplate")
            await app.until("the new project is open") { projects.state.project?.name == "Birthday box" }
            await app.until("the parts are there") { projects.state.parts?.isEmpty == false }
            #expect(projects.state.parts?.map(\.acquired) == [0])
            #expect(projects.state.templates.count == 1)
        }

        @Test("A person makes a template from a project and deletes it")
        func makeTemplate() async throws {
            let (app, projects, _) = try await start()
            app.perform("makeTemplate")
            await app.until("the template is there") { projects.state.hasNewTemplate }
            let template = try #require(projects.state.templates.first { $0.templateName == "Desk lamp" })
            #expect(projects.state.opened == 1)
            app.perform("chooseTemplate", id: template.id)
            app.perform("cancelTemplate")
            app.perform("deleteTemplate")
            #expect(await changes(app) == ["POST projects/1/create-template"])
            app.perform("chooseTemplate", id: template.id)
            app.perform("deleteTemplate")
            await app.until("the template is gone") { !projects.state.templates.contains { $0.id == template.id } }
        }

        // MARK: Folders

        @Test("The files of a project open in the library")
        func opensFile() async throws {
            let (app, projects, _) = try await start()
            #expect(Set(projects.state.plan.files?.map(\.id) ?? []) == [204, 205, 208])
            #expect(projects.state.plan.counts[205] == 1)
            app.perform("openProjectFile", id: 205)
            let main = try #require(app.app.main)
            await app.until("the file is open") { main.library.state.openedFile?.id == 205 }
            #expect(main.state.modelsPage == .library && main.library.state.folder == 2)
        }

        @Test("A folder gets a project, loses it, and leaves a different project only after a confirmation")
        func folders() async throws {
            let (app, projects, _) = try await start(2)
            app.perform("chooseFolder")
            await app.until("the folders are there") { projects.state.folderChoice != nil }
            app.perform("selectFolder", id: 2)
            #expect(projects.state.project(of: projects.state.movedFolder)?.id == 1)
            app.perform("cancelFolder")
            app.perform("confirmFolder")
            #expect(await app.server.folderProject(2) == 1)
            app.perform("selectFolder", id: 3)
            await app.until("the folder has the project") { projects.state.plan.folders?.map(\.id) == [3] }
            await app.until("the list is new") { projects.state.folderChoice?.contains { $0.projectID == 2 } == true }
            app.perform("selectFolder", id: 3)
            await app.until("the folder has no project") { projects.state.plan.folders?.isEmpty == true }
            #expect(await app.server.folderProject(3) == nil)
        }

        @Test("Without the right for the library, the app shows the files and offers no connection")
        func noRight() async throws {
            let (app, projects, _) = try await start()
            var rights = ProjectRights()
            rights.connectsFolders = false
            projects.receive(.rights(rights))
            app.perform("chooseFolder")
            #expect(!projects.state.isChoosingFolder)
            #expect(projects.state.plan.files?.isEmpty == false)
        }

        // MARK: Picture

        @Test("A new picture has a new name, and the app deletes its copy")
        func picture() async throws {
            let (app, projects, transfer) = try await start()
            let photo = try file("photo.jpg", "jpeg")
            app.perform("setPicture", .object(["path": .string(photo.path)]))
            await app.until("the upload runs") { transfer.state.isSendingPicture }
            for _ in 0 ..< 15 where transfer.state.isSendingPicture {
                await app.clock.advance(1)
            }
            await app.until("the picture is there") { projects.state.project?.image != nil }
            #expect(!FileManager.default.fileExists(atPath: photo.path))
            app.perform("removePicture")
            await app.until("the picture is gone") { projects.state.project?.image == nil }
        }

        // MARK: Export and import

        @Test("An export asks for the models, and the copy goes away after the share sheet", arguments: [true, false])
        func export(withFiles: Bool) async throws {
            let (app, _, transfer) = try await start()
            app.perform("requestExport")
            #expect(app.screen == "projectTransfer")
            app.perform("exportProject", .object(["withFiles": .bool(withFiles)]))
            await app.until("the file is there") { transfer.state.exported != nil }
            #expect(transfer.state.exported == (withFiles ? "Desk lamp.zip" : "Desk lamp.json"))
            let copy = try #require(transfer.file)
            #expect(try ProjectFile.problem(copy, name: copy.lastPathComponent) == nil)
            app.perform("closeExport")
            #expect(transfer.file == nil && !FileManager.default.fileExists(atPath: copy.path))
        }

        private func select(_ app: Driver, _ transfer: ProjectTransferModel, _ url: URL) async {
            app.perform("selectImport", .object(["path": .string(url.path)]))
            await app.until("the app read the file") { transfer.state.phase == .ready }
        }

        private func finish(_ app: Driver, _ transfer: ProjectTransferModel) async {
            app.perform("confirmImport")
            for _ in 0 ..< 15 where transfer.state.phase == .sending {
                await app.clock.advance(1)
            }
            await app.until("the import ended") { transfer.state.phase != .sending }
        }

        @Test("An import needs a confirmation, and the app opens the new project")
        func importProject() async throws {
            let (app, projects, transfer) = try await start(nil)
            try await select(app, transfer, file("Shelf.json", #"{"name": "Shelf", "bom_items": []}"#))
            #expect(transfer.state.problem == nil)
            #expect(await changes(app).isEmpty)
            await finish(app, transfer)
            await app.until("the project is open") { projects.state.project?.name == "Imported shelf" }
            #expect(transfer.state.phase == nil)
        }

        @Test("The app does not send a file without a project", arguments: [
            ("a.zip", "PK", ProjectFile.Problem.noProject), ("a.json", #"{"name": "Router"}"#, .noProject),
            ("a.json", "[]", .noProject), ("a.3mf", "PK", .type),
        ])
        func otherFile(name: String, text: String, problem: ProjectFile.Problem) async throws {
            let (app, _, transfer) = try await start(nil)
            try await select(app, transfer, file(name, text))
            #expect(transfer.state.problem == problem)
            app.perform("confirmImport")
            #expect(transfer.state.phase == .ready)
            #expect(await changes(app).isEmpty)
        }

        @Test("After a lost answer, the app reads the projects and does not send the file again")
        func lostAnswer() async throws {
            let (app, projects, transfer) = try await start(nil) { await $0.loseNextUploadAnswer() }
            try await select(app, transfer, file("Shelf.zip", "PK project.json"))
            await finish(app, transfer)
            #expect(transfer.state.failure == .unknown)
            await app.until("the list is new") { projects.state.projects.contains { $0.name == "Imported shelf" } }
            #expect(await changes(app) == ["POST projects/import/file"])
        }
    }
}
