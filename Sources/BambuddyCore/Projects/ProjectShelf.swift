import BambuddyAPI
import Foundation
import ReflexKit

public extension Project {
    /// The server adds an English word to the name of a template.
    var templateName: String {
        let ending = " (Template)"
        return name.hasSuffix(ending) ? String(name.dropLast(ending.count)) : name
    }
}

public extension ProjectsState {
    var chosenTemplate: Project? {
        templates.first { $0.id == template }
    }

    /// The folder that leaves a different project after a confirmation.
    var movedFolder: LibraryFolder? {
        folderChoice?.first { $0.id == folderToMove }
    }

    func project(of folder: LibraryFolder?) -> Project? {
        projects.first { $0.id == folder?.projectID }
    }
}

/// The templates, and the folders of the opened project.
extension ProjectsModel {
    func shelf(_ state: inout ProjectsState, _ action: ProjectsAction) -> Effect<ProjectsMessage> {
        switch action {
        case .makeTemplate:
            guard state.rights.creates, let id = state.opened, !state.isCopying else { return .none }
            state.isCopying = true
            state.error = nil
            return .run(id: "copy") { [client] send in
                await send(.templateMade(attempt { try await client.makeTemplate(fromProject: id) }))
            }
        case let .chooseTemplate(id): state.template = state.templates.contains { $0.id == id } ? id : nil
        case .cancelTemplate: state.template = nil
        case .useTemplate:
            guard state.rights.creates, let id = state.template, !state.isCopying else { return .none }
            state.template = nil
            state.isCopying = true
            state.shelfError = nil
            return .run(id: "copy") { [client] send in
                await send(.templateUsed(attempt { try await client.addProject(fromTemplate: id) }))
            }
        case .deleteTemplate:
            guard state.rights.deletes, let id = state.template, !state.isCopying else { return .none }
            state.template = nil
            state.isCopying = true
            state.shelfError = nil
            return .run(id: "copy") { [client] send in
                await send(.templateDeleted(id, attempt { try await client.deleteProject(id) }))
            }
        case let .openFile(id):
            guard let file = state.plan.files?.first(where: { $0.id == id }) else { return .none }
            return .run { [weak self] _ in self?.onFile?(file) }
        case .chooseFolder:
            guard state.rights.connectsFolders, state.opened != nil else { return .none }
            state.isChoosingFolder = true
            state.shelfError = nil
            return loadFolders()
        case .closeFolders:
            state.isChoosingFolder = false
            state.folderChoice = nil
            state.folderToMove = nil
        case let .selectFolder(id):
            guard let folder = state.folderChoice?.first(where: { $0.id == id }), state.busyFolder == nil
            else { return .none }
            if folder.projectID != nil, folder.projectID != state.opened {
                state.folderToMove = id
                return .none
            }
            return connect(&state, folder)
        case .confirmFolder:
            guard let folder = state.movedFolder else { return .none }
            return connect(&state, folder)
        case .cancelFolder: state.folderToMove = nil
        case .dismissShelfError: state.shelfError = nil
        default: break
        }
        return .none
    }

    private func connect(_ state: inout ProjectsState, _ folder: LibraryFolder) -> Effect<ProjectsMessage> {
        guard let project = state.opened else { return .none }
        state.folderToMove = nil
        state.busyFolder = folder.id
        state.shelfError = nil
        let target = folder.projectID == project ? nil : project
        return .run(id: "folder") { [client] send in
            await send(.folderConnected(attempt { try await client.connectFolder(folder.id, toProject: target) }))
        }
    }

    private func loadFolders() -> Effect<ProjectsMessage> {
        .run(id: "folders") { [client] send in
            await send(.folders(attempt { try await client.folders() }))
        }
    }

    func handleShelf(_ state: inout ProjectsState, _ message: ProjectsMessage) -> Effect<ProjectsMessage> {
        switch message {
        case let .templateMade(result):
            state.isCopying = false
            switch result {
            case let .success(template):
                state.successes += 1
                state.templates.append(template)
                state.hasNewTemplate = true
            case let .failure(error): state.error = UserError(error)
            }
        case let .templateUsed(result):
            state.isCopying = false
            switch result {
            case let .success(project): return .run { send in send(.saved(project)) }
            case let .failure(error): state.shelfError = UserError(error)
            }
        case let .templateDeleted(id, result):
            state.isCopying = false
            switch result {
            case .success:
                state.successes += 1
                state.templates.removeAll { $0.id == id }
            case let .failure(error): state.shelfError = UserError(error)
            }
        case let .folders(result):
            guard state.isChoosingFolder else { return .none }
            switch result {
            case let .success(folders): state.folderChoice = folders
            case let .failure(error): state.shelfError = UserError(error)
            }
        case let .folderConnected(result):
            state.busyFolder = nil
            switch result {
            case .success:
                state.successes += 1
                guard let id = state.opened else { return .none }
                return .merge(state.isChoosingFolder ? loadFolders() : .none, loadPlan(id, state.plan))
            case let .failure(error): state.shelfError = UserError(error)
            }
        default: break
        }
        return .none
    }
}
