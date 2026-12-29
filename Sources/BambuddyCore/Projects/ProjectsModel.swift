import BambuddyAPI
import Foundation
import ReflexKit

public enum ProjectsAction: Sendable {
    case refresh
    case showAll(Bool)
    case open(Int), close
    case newProject, editProject
    case setStatus(Project.Status)
    case showMorePrints
    case openPrint(Int)
    case openQueue
    case showAllEvents
    /// Adds this number to the pieces that are there.
    case changePart(Int, by: Int)
    /// All pieces are there.
    case completePart(Int)
    case addPart, editPart(Int), changePartForm(PartDraft), savePart, closePart
    case requestDeletePart, confirmDeletePart, cancelDeletePart
    case dismissError
    case makeTemplate
    /// A template asks what to do with it.
    case chooseTemplate(Int), useTemplate, deleteTemplate, cancelTemplate
    case openFile(Int)
    /// Opens the list of all folders.
    case chooseFolder, closeFolders
    /// Connects a folder, or ends its connection with this project.
    case selectFolder(Int)
    /// The folder leaves a different project.
    case confirmFolder, cancelFolder
    case dismissShelfError
}

public enum ProjectsMessage: Sendable {
    case setVisible(Bool)
    case changed
    case rights(ProjectRights)
    case loaded(Result<[Project], APIError>)
    case project(Int, Result<Project, APIError>)
    case prints(Int, Result<[ArchivedPrint], APIError>, offset: Int)
    case parts(Int, Result<[ProjectPart], APIError>)
    case plan(Int, ProjectPlan)
    case counted(Int, sent: Int, Result<ProjectPart, APIError>)
    case savedPart(project: Int, Result<ProjectPart, APIError>)
    case deletedPart(Int, APIError?)
    case statusSet(Int, Result<Project, APIError>)
    /// The form saved this project.
    case saved(Project)
    case deleted(Int)
    case templateMade(Result<Project, APIError>)
    case templateUsed(Result<Project, APIError>)
    case templateDeleted(Int, Result<Void, APIError>)
    case folders(Result<[LibraryFolder], APIError>)
    case folderConnected(Result<Void, APIError>)
}

public final class ProjectsModel: ScreenModel<ProjectsState, ProjectsAction, ProjectsMessage> {
    /// A person taps some times for one number.
    static let countDelay = 0.6

    var onEdit: (@MainActor (Project?) -> Void)?
    var onPrint: (@MainActor (ArchivedPrint) -> Void)?
    var onFile: (@MainActor (StoredFile) -> Void)?
    var onQueue: (@MainActor () -> Void)?

    let client: BambuddyClient
    private let clock: any AppClock

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: ProjectsState())
    }

    override public func update(_ state: inout ProjectsState, _ event: Event) -> Effect<ProjectsMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    private func act(_ state: inout ProjectsState, _ action: ProjectsAction) -> Effect<ProjectsMessage> {
        switch action {
        case .refresh: return .merge(load(), loadOpened(state))
        case let .showAll(isOn): state.showsAll = isOn
        case let .open(id): return open(&state, id)
        case .close: return close(&state)
        case .newProject:
            guard state.rights.creates else { return .none }
            return .run { [weak self] _ in self?.onEdit?(nil) }
        case .editProject:
            // The form needs the notes, and the list does not have them.
            guard state.rights.changes, let project = state.project else { return .none }
            return .run { [weak self] _ in self?.onEdit?(project) }
        case let .setStatus(status):
            guard state.rights.changes, let project = state.project, project.status != status else { return .none }
            var change = ProjectChange()
            change.status = status
            return .run(id: "status-\(project.id)") { [client, change] send in
                await send(.statusSet(project.id, attempt { try await client.changeProject(project.id, change) }))
            }
        case .showMorePrints:
            guard let id = state.opened, state.hasMorePrints, !state.isLoadingPrints else { return .none }
            state.isLoadingPrints = true
            return loadPrints(id, offset: state.prints.count)
        case let .openPrint(id):
            guard let print = state.prints.first(where: { $0.id == id }) else { return .none }
            return .run { [weak self] _ in self?.onPrint?(print) }
        case .openQueue: return .run { [weak self] _ in self?.onQueue?() }
        case .showAllEvents: state.showsAllEvents = true
        case let .changePart(id, step):
            guard let part = state.parts?.first(where: { $0.id == id }) else { return .none }
            return count(&state, part, max(part.acquired + step, 0))
        case let .completePart(id):
            guard let part = state.parts?.first(where: { $0.id == id }) else { return .none }
            return count(&state, part, max(part.needed, part.acquired))
        case .dismissError: state.error = nil
        case .addPart, .editPart, .changePartForm, .savePart, .closePart,
             .requestDeletePart, .confirmDeletePart, .cancelDeletePart: return form(&state, action)
        default: return shelf(&state, action)
        }
        return .none
    }

    // MARK: Number of a part

    private func count(_ state: inout ProjectsState, _ part: ProjectPart, _ number: Int) -> Effect<ProjectsMessage> {
        guard state.rights.changes, let project = state.opened, number != part.acquired,
              let index = state.parts?.firstIndex(where: { $0.id == part.id }) else { return .none }
        state.parts?[index].acquired = number
        state.unsent[part.id] = number
        return sendCount(part.id, project, number, delay: Self.countDelay)
    }

    private func sendCount(_ part: Int, _ project: Int, _ number: Int, delay: Double) -> Effect<ProjectsMessage> {
        .run(id: "count-\(part)") { [client, clock] send in
            if delay > 0 {
                guard await (try? clock.sleep(delay)) != nil else { return }
            }
            var change = PartChange()
            change.acquired = number
            let result = await attempt { [change] in
                try await client.changePart(part, ofProject: project, change)
            }
            send(.counted(part, sent: number, result))
        }
    }

    /// The person leaves the page before the delay ends.
    private func sendCountsNow(_ state: ProjectsState) -> Effect<ProjectsMessage> {
        guard let project = state.opened else { return .none }
        // The numbers of a project that the person left are already on their way.
        let own = state.unsent.filter { number in state.parts?.contains { $0.id == number.key } == true }
        return own.reduce(.none) { .merge($0, sendCount($1.key, project, $1.value, delay: 0)) }
    }

    // MARK: Form of a part

    private func form(_ state: inout ProjectsState, _ action: ProjectsAction) -> Effect<ProjectsMessage> {
        guard state.rights.changes, let project = state.opened, !state.isSavingPart else { return .none }
        switch action {
        case .addPart: openPart(&state, PartDraft())
        case let .editPart(id):
            guard let part = state.parts?.first(where: { $0.id == id }) else { return .none }
            openPart(&state, PartDraft(part))
        case let .changePartForm(draft):
            guard state.part?.id == draft.id, state.part != nil else { return .none }
            state.part = draft
        case .closePart: openPart(&state, nil)
        case .savePart:
            guard let draft = state.part, draft.isComplete else { return .none }
            let change = draft.change(from: state.parts?.first { $0.id == draft.id })
            guard !change.isEmpty else {
                openPart(&state, nil)
                return .none
            }
            state.isSavingPart = true
            state.partError = nil
            return .run(id: "part") { [client] send in
                await send(.savedPart(project: project, attempt {
                    if let id = draft.id {
                        try await client.changePart(id, ofProject: project, change)
                    } else {
                        try await client.addPart(change, toProject: project)
                    }
                }))
            }
        case .requestDeletePart: state.asksDeletePart = state.part?.id != nil
        case .cancelDeletePart: state.asksDeletePart = false
        case .confirmDeletePart:
            guard state.asksDeletePart, let id = state.part?.id else { return .none }
            state.asksDeletePart = false
            state.isSavingPart = true
            return .run(id: "part") { [client] send in
                switch await attempt({ try await client.deletePart(id, ofProject: project) }) {
                case .success: send(.deletedPart(id, nil))
                case let .failure(error): send(.deletedPart(id, error))
                }
            }
        default: break
        }
        return .none
    }

    private func openPart(_ state: inout ProjectsState, _ draft: PartDraft?) {
        state.part = draft
        state.originalPart = draft
        state.asksDeletePart = false
        state.partError = nil
    }

    // MARK: Messages

    private func handle(_ state: inout ProjectsState, _ message: ProjectsMessage) -> Effect<ProjectsMessage> {
        switch message {
        case let .setVisible(isVisible):
            guard state.isVisible != isVisible else { return .none }
            state.isVisible = isVisible
            guard isVisible else { return sendCountsNow(state) }
            return state.hasLoaded ? .merge(load(), loadOpened(state)) : .merge(load(), loadRights())
        case .changed:
            guard state.hasLoaded, state.isVisible else { return .none }
            return .merge(load(), loadOpened(state))
        case let .rights(rights): state.rights = rights
        case let .loaded(.success(projects)):
            state.projects = projects.filter { !$0.isTemplate }
            state.templates = projects.filter(\.isTemplate)
            state.hasLoaded = true
            state.listError = nil
        case let .loaded(.failure(error)): state.listError = UserError(error)
        case let .project(id, result): showProject(&state, id, result)
        case let .prints(id, result, offset): showPrints(&state, id, result, offset: offset)
        case let .parts(id, .success(parts)) where id == state.opened:
            // The person changed a number, and the server does not have it yet.
            state.parts = parts.map { part in
                var part = part
                part.acquired = state.unsent[part.id] ?? part.acquired
                return part
            }
        case let .parts(id, .failure(error)) where id == state.opened: state.error = UserError(error)
        case .parts: break
        case let .plan(id, plan): if id == state.opened { state.plan = plan }
        case let .counted(id, sent, result): return counted(&state, id, sent, result)
        case .savedPart, .deletedPart: return closePart(&state, message)
        case let .statusSet(_, .success(project)):
            state.successes += 1
            show(&state, project)
        case let .statusSet(id, .failure(error)):
            if state.opened == id {
                state.error = UserError(error)
            } else {
                state.lateError = UserError(error)
            }
        case let .saved(project):
            state.successes += 1
            show(&state, project)
            return state.opened == project.id ? load() : .merge(load(), open(&state, project.id))
        case let .deleted(id):
            state.successes += 1
            state.projects.removeAll { $0.id == id }
            return .merge(load(), state.opened == id ? close(&state) : .none)
        default: return handleShelf(&state, message)
        }
        return .none
    }

    private func closePart(_ state: inout ProjectsState, _ message: ProjectsMessage) -> Effect<ProjectsMessage> {
        state.isSavingPart = false
        switch message {
        case let .savedPart(project, .success(part)):
            state.successes += 1
            // The person can be in a different project now.
            guard state.opened == project else { return .none }
            openPart(&state, nil)
            if let index = state.parts?.firstIndex(where: { $0.id == part.id }) {
                state.parts?[index] = part
                state.parts?[index].acquired = state.unsent[part.id] ?? part.acquired
            } else {
                state.parts?.append(part)
            }
        case let .savedPart(project, .failure(error)):
            guard state.opened == project else {
                state.lateError = UserError(error)
                return .none
            }
            state.partError = UserError(error)
        case let .deletedPart(id, error):
            state.partError = error.map(UserError.init)
            guard error == nil else { return .none }
            state.parts?.removeAll { $0.id == id }
            state.unsent[id] = nil
            state.successes += 1
            openPart(&state, nil)
            return .cancel("count-\(id)")
        default: break
        }
        return .none
    }

    private func counted(
        _ state: inout ProjectsState, _ id: Int, _ sent: Int, _ result: Result<ProjectPart, APIError>,
    ) -> Effect<ProjectsMessage> {
        // A newer number is on its way.
        guard state.unsent[id] == sent else { return .none }
        state.unsent[id] = nil
        let index = state.parts?.firstIndex { $0.id == id }
        switch result {
        case let .success(part):
            state.successes += 1
            if let index {
                state.parts?[index] = part
            }
        case let .failure(error):
            if index == nil {
                // The person left the project.
                state.lateError = UserError(error)
            } else {
                state.error = UserError(error)
            }
        }
        // A read that started before this answer has the old number.
        return state.opened.map(loadParts) ?? .none
    }

    private func showProject(_ state: inout ProjectsState, _ id: Int, _ result: Result<Project, APIError>) {
        guard state.opened == id else { return }
        switch result {
        case let .success(project): show(&state, project)
        case let .failure(error): state.error = UserError(error)
        }
    }

    /// The answer for one project has no pictures of its prints.
    private func show(_ state: inout ProjectsState, _ project: Project) {
        var project = project
        if let index = state.projects.firstIndex(where: { $0.id == project.id }) {
            project.previews = state.projects[index].previews
            state.projects[index] = project
        } else {
            state.projects.insert(project, at: 0)
        }
        if state.opened == project.id {
            state.project = project
        }
    }

    private func showPrints(
        _ state: inout ProjectsState, _ id: Int, _ result: Result<[ArchivedPrint], APIError>, offset: Int,
    ) {
        guard state.opened == id else { return }
        state.isLoadingPrints = false
        switch result {
        case let .success(page):
            let known = offset == 0 ? [] : Set(state.prints.map(\.id))
            state.prints = (offset == 0 ? [] : state.prints) + page.filter { !known.contains($0.id) }
            state.hasMorePrints = page.count == BambuddyClient.projectPage
            state.hasPrints = true
        case let .failure(error): state.error = UserError(error)
        }
    }

    // MARK: Requests

    private func open(_ state: inout ProjectsState, _ id: Int) -> Effect<ProjectsMessage> {
        guard state.opened != id, state.projects.contains(where: { $0.id == id }) else { return .none }
        let last = close(&state)
        state.opened = id
        state.lateError = nil
        return .merge(last, loadOpened(state))
    }

    private func close(_ state: inout ProjectsState) -> Effect<ProjectsMessage> {
        let last = sendCountsNow(state)
        state.opened = nil
        state.project = nil
        state.prints = []
        state.hasPrints = false
        state.hasMorePrints = false
        state.isLoadingPrints = false
        state.parts = nil
        // The currency is the same for all projects.
        let currency = state.plan.currency
        state.plan = ProjectPlan()
        state.plan.currency = currency
        state.hasNewTemplate = false
        state.isChoosingFolder = false
        state.folderChoice = nil
        state.folderToMove = nil
        state.showsAllEvents = false
        state.error = nil
        openPart(&state, nil)
        return last
    }

    private func load() -> Effect<ProjectsMessage> {
        .run(id: "load") { [client] send in
            await send(.loaded(attempt { try await client.projects() }))
        }
    }

    private func loadRights() -> Effect<ProjectsMessage> {
        .run(id: "rights") { [client] send in
            if let rights = try? await client.rights() {
                send(.rights(ProjectRights(rights)))
            }
        }
    }

    private func loadOpened(_ state: ProjectsState) -> Effect<ProjectsMessage> {
        guard let id = state.opened else { return .none }
        return .merge(
            .run(id: "project") { [client] send in
                await send(.project(id, attempt { try await client.project(id) }))
            },
            loadPrints(id, offset: 0), loadParts(id), loadPlan(id, state.plan),
        )
    }

    private func loadPrints(_ id: Int, offset: Int) -> Effect<ProjectsMessage> {
        .run(id: "prints") { [client] send in
            await send(.prints(id, attempt { try await client.prints(ofProject: id, offset: offset) }, offset: offset))
        }
    }

    private func loadParts(_ id: Int) -> Effect<ProjectsMessage> {
        .run(id: "parts") { [client] send in
            await send(.parts(id, attempt { try await client.parts(ofProject: id) }))
        }
    }
}
