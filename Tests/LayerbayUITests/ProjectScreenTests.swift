#if os(macOS)
    import BambuddyAPI
    @testable import BambuddyCore
    import BambuddyDemo
    import ImageIO
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        /// The projects with a page, the forms and the choice for a print.
        @Test func projects() async throws {
            let app = try await demo()
            let main = try #require(app.main)
            main.send(.selectSection(.models))
            main.send(.selectModelsPage(.projects))
            let projects = main.projects
            try await wait { projects.state.hasLoaded }
            projects.send(.showAll(true))
            let models = ModelsView(main: main, isWide: false)
            try await draw("projects", CGSize(width: 393, height: 852), models)
            projects.send(.open(1))
            try await wait { projects.state.hasPrints && projects.state.parts != nil && projects.state.project != nil }
            try await wait { projects.state.plan.events != nil }
            let project = try #require(projects.state.openedProject)
            let page = ProjectDetailView(project: project, main: main, store: Store.of(projects))
            try await draw("project", CGSize(width: 393, height: 2300), page)
            try await draw("project-large", CGSize(width: 393, height: 3000), page.dynamicTypeSize(.accessibility2))
            try await draw("projects-wide", CGSize(width: 1100, height: 760), ModelsView(main: main, isWide: true))
            projects.send(.chooseFolder)
            try await wait { projects.state.folderChoice != nil }
            try await draw("project-folders", CGSize(width: 440, height: 560), FolderChoice(store: Store.of(projects)))
            projects.send(.closeFolders)
            try await transfers(main, project)
            projects.send(.editPart(1))
            try await draw("project-part", CGSize(width: 440, height: 700), PartForm(store: Store.of(projects)))
            projects.send(.closePart)
            projects.send(.editProject)
            try await wait { main.projectForm.state.draft != nil }
            var draft = try #require(main.projectForm.state.draft)
            draft.partGoal = ""
            draft.link = "lamp"
            main.projectForm.send(.edit(draft))
            try await draw(
                "project-form", CGSize(width: 440, height: 1320), ProjectForm(store: Store.of(main.projectForm)),
            )
            let print = try #require(projects.state.prints.first)
            main.printProject.send(.choose(print))
            try await wait { main.printProject.state.projects != nil }
            let choice = PrintProjectSheet(store: Store.of(main.printProject))
            try await draw("print-project", CGSize(width: 440, height: 620), choice)
            app.close()
        }

        private func transfers(_ main: MainModel, _ project: Project) async throws {
            let transfer = main.projectTransfer
            let size = CGSize(width: 440, height: 420)
            transfer.send(.requestExport(project))
            try await draw("project-export", size, ProjectExportView(model: transfer))
            transfer.send(.export(withFiles: true))
            try await wait { transfer.state.exported != nil }
            try await draw("project-exported", size, ProjectExportView(model: transfer))
            transfer.send(.closeExport)
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("Router.json")
            try Data("{}".utf8).write(to: file)
            transfer.send(.selectImport(PickedFile(url: file)))
            try await wait { transfer.state.phase == .ready }
            try await draw("project-import", size, ProjectImportView(store: Store.of(transfer)))
            transfer.send(.closeImport)
        }

        /// A photo has a place, and the picture for the server has none.
        @Test func photoLosesItsPlace() throws {
            let photo = NSMutableData()
            let context = try #require(CGContext(
                data: nil, width: 3000, height: 2000, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue,
            ))
            let target = try #require(CGImageDestinationCreateWithData(photo, "public.heic" as CFString, 1, nil))
            let place = [kCGImagePropertyGPSLatitude: 43.2, kCGImagePropertyGPSLatitudeRef: "N"] as [CFString: Any]
            try CGImageDestinationAddImage(
                target, #require(context.makeImage()), [kCGImagePropertyGPSDictionary: place] as CFDictionary,
            )
            #expect(CGImageDestinationFinalize(target))
            #expect(try properties(photo as Data)[kCGImagePropertyGPSDictionary] != nil)
            let file = try #require(ProjectPhoto.file(photo as Data))
            defer { try? FileManager.default.removeItem(at: file) }
            let result = try Data(contentsOf: file)
            #expect(result.starts(with: [0xFF, 0xD8]))
            #expect(try properties(result)[kCGImagePropertyGPSDictionary] == nil)
            #expect(try properties(result)[kCGImagePropertyPixelWidth] as? Int == ProjectPhoto.side)
            #expect(ProjectPhoto.file(Data("text".utf8)) == nil)
        }

        private func properties(_ data: Data) throws -> [CFString: Any] {
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        }

        private func wait(_ condition: () -> Bool) async throws {
            for _ in 0 ..< 200 where !condition() {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(condition())
        }
    }
#endif
