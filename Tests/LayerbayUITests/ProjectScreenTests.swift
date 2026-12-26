#if os(macOS)
    @testable import BambuddyCore
    import BambuddyDemo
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

        private func wait(_ condition: () -> Bool) async throws {
            for _ in 0 ..< 200 where !condition() {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(condition())
        }
    }
#endif
