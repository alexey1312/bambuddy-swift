import BambuddyAPI
import Foundation
import ReflexKit

public enum ProjectTransferAction: Sendable {
    /// The app asks if the file contains the models.
    case requestExport(Project)
    case export(withFiles: Bool)
    case cancelExport
    /// The share sheet is closed. The app deletes its copy.
    case closeExport
    case selectImport(PickedFile)
    case confirmImport
    case closeImport
    /// A JPEG file that the app made. The model deletes it.
    case setPicture(URL, project: Int)
    case removePicture(project: Int)
    /// The device cannot read the photo.
    case pictureUnreadable
    case dismissPictureError
}

public enum ProjectTransferMessage: Sendable {
    case exported(Result<URL, APIError>)
    case read(Result<ProjectFile.Problem?, UploadFailure>)
    case imported(Result<Project, UploadFailure>)
    case pictureDone(APIError?)
}

public struct ProjectTransferState: Codable, Equatable, Sendable {
    public enum Import: String, Codable, Sendable {
        case reading, ready, sending
    }

    /// The project of the export.
    public var project: Project?
    public var asksExport = false
    public var isExporting = false
    /// The name of the file that is ready for the share sheet.
    public var exported: String?
    public var exportError: UserError?

    /// The import is open while this has a value.
    public var phase: Import?
    public var importName = ""
    public var problem: ProjectFile.Problem?
    public var failure: UploadFailure?

    public var isSendingPicture = false
    public var isPictureUnreadable = false
    public var pictureError: UserError?
    public var successes = 0

    public init() {}

    public var isExportOpen: Bool {
        asksExport || isExporting || exported != nil || exportError != nil
    }
}

/// Takes a project out of the server and into it, and sends its picture.
public final class ProjectTransferModel: ScreenModel<
    ProjectTransferState, ProjectTransferAction, ProjectTransferMessage
> {
    var onImported: (@MainActor (Project) -> Void)?
    /// The projects on the server can be different.
    var onChanged: (@MainActor () -> Void)?
    /// The copy for the share sheet. The state has only its name.
    public private(set) var file: URL?

    private let client: BambuddyClient
    private var picked: PickedFile?

    /// Only the app writes in this folder. `UploadBody.removeAll` cleans it at the start of the app.
    private nonisolated static var folder: URL {
        UploadBody.folder.appendingPathComponent("Export", isDirectory: true)
    }

    init(client: BambuddyClient) {
        self.client = client
        super.init(initialState: ProjectTransferState())
    }

    override public func update(
        _ state: inout ProjectTransferState, _ event: Event,
    ) -> Effect<ProjectTransferMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.exported(.success(file))):
            self.file = file
            state.isExporting = false
            state.exported = file.lastPathComponent
            state.successes += 1
        case let .message(.exported(.failure(error))):
            state.isExporting = false
            state.exportError = UserError(error)
        case let .message(.read(.success(problem))):
            state.phase = .ready
            state.problem = problem
        case let .message(.read(.failure(failure))):
            state.phase = .ready
            state.failure = failure
        case let .message(.imported(.success(project))):
            clearImport(&state)
            // The list of projects counts this success.
            return .run { [weak self] _ in self?.onImported?(project) }
        case let .message(.imported(.failure(failure))):
            state.phase = .ready
            state.failure = failure
            // The server can still have a new project after the end of the connection.
            return .run { [weak self] _ in self?.onChanged?() }
        case let .message(.pictureDone(error)):
            state.isSendingPicture = false
            state.pictureError = error.map(UserError.init)
            guard error == nil else { return .none }
            state.successes += 1
            return .run { [weak self] _ in self?.onChanged?() }
        }
        return .none
    }

    private func act(
        _ state: inout ProjectTransferState, _ action: ProjectTransferAction,
    ) -> Effect<ProjectTransferMessage> {
        switch action {
        case let .requestExport(project):
            guard !state.isExporting else { return .none }
            clearExport(&state)
            state.project = project
            state.asksExport = true
        case let .export(withFiles):
            guard state.asksExport, let project = state.project else { return .none }
            state.asksExport = false
            state.isExporting = true
            return export(project, withFiles: withFiles)
        case .cancelExport: state.asksExport = false
        case .closeExport:
            clearExport(&state)
            return .cancel("export")
        case .selectImport, .confirmImport, .closeImport: return actImport(&state, action)
        case let .setPicture(file, project):
            guard !state.isSendingPicture else {
                try? FileManager.default.removeItem(at: file)
                return .none
            }
            return changePicture(&state) { client in
                defer { try? FileManager.default.removeItem(at: file) }
                let body = try UploadBody(source: file, name: "picture.jpg")
                try await client.setProjectImage(project, body)
            }
        case let .removePicture(project):
            guard !state.isSendingPicture else { return .none }
            return changePicture(&state) { try await $0.removeProjectImage(project) }
        case .pictureUnreadable: state.isPictureUnreadable = true
        case .dismissPictureError:
            state.isPictureUnreadable = false
            state.pictureError = nil
        }
        return .none
    }

    private func changePicture(
        _ state: inout ProjectTransferState, _ work: @escaping @Sendable (BambuddyClient) async throws -> Void,
    ) -> Effect<ProjectTransferMessage> {
        state.isSendingPicture = true
        state.isPictureUnreadable = false
        state.pictureError = nil
        return .run(id: "picture") { [client] send in
            switch await attempt({ try await work(client) }) {
            case .success: send(.pictureDone(nil))
            case let .failure(error): send(.pictureDone(error))
            }
        }
    }

    // MARK: Export

    private func export(_ project: Project, withFiles: Bool) -> Effect<ProjectTransferMessage> {
        .run(id: "export") { [client] send in
            let letters = project.name.map { $0.isLetter || $0.isNumber || " -_".contains($0) ? $0 : "_" }
            let name = String(letters.prefix(80)) + (withFiles ? ".zip" : ".json")
            let place = Self.folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let file = place.appendingPathComponent(name)
            let result = await attempt {
                try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
                try await client.exportProject(project.id, withFiles: withFiles, to: file)
                return file
            }
            if Task.isCancelled || (try? result.get()) == nil {
                try? FileManager.default.removeItem(at: place)
            }
            guard !Task.isCancelled else { return }
            send(.exported(result))
        }
    }

    private func clearExport(_ state: inout ProjectTransferState) {
        if let file {
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        file = nil
        state.project = nil
        state.asksExport = false
        state.isExporting = false
        state.exported = nil
        state.exportError = nil
    }

    // MARK: Import

    private func actImport(
        _ state: inout ProjectTransferState, _ action: ProjectTransferAction,
    ) -> Effect<ProjectTransferMessage> {
        guard state.phase != .sending else {
            if case let .selectImport(file) = action, file.isCopy {
                try? FileManager.default.removeItem(at: file.url)
            }
            return .none
        }
        switch action {
        case let .selectImport(file):
            clearImport(&state)
            picked = file
            state.phase = .reading
            state.importName = file.name
            return .run(id: "read") { send in
                send(.read(FileAccess.with(file.url) {
                    Result { try ProjectFile.problem(file.url, name: file.name) }.mapError { _ in .unreadable }
                }))
            }
        case .confirmImport:
            guard state.phase == .ready, state.problem == nil, state.failure != .unreadable, let picked
            else { return .none }
            state.phase = .sending
            state.failure = nil
            return send(picked)
        default:
            clearImport(&state)
            return .cancel("read")
        }
    }

    private func send(_ file: PickedFile) -> Effect<ProjectTransferMessage> {
        .run(id: "import") { [client] send in
            let body: UploadBody
            do {
                // The server looks only at the ending.
                let name = file.name.lowercased().hasSuffix(".zip") ? "project.zip" : "project.json"
                body = try FileAccess.with(file.url) { try UploadBody(source: file.url, name: name) }
            } catch {
                send(.imported(.failure(.unreadable)))
                return
            }
            switch await attempt({ try await client.importProject(body) }) {
            case let .success(project): send(.imported(.success(project)))
            case let .failure(.rejected(status, _)) where status == 413: send(.imported(.failure(.tooLarge)))
            case .failure(.unreachable): send(.imported(.failure(.unknown)))
            case let .failure(error): send(.imported(.failure(.server(UserError(error)))))
            }
        }
    }

    private func clearImport(_ state: inout ProjectTransferState) {
        if let picked, picked.isCopy {
            try? FileManager.default.removeItem(at: picked.url)
        }
        picked = nil
        state.phase = nil
        state.importName = ""
        state.problem = nil
        state.failure = nil
    }

    override public func close() {
        super.close()
        if let file {
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        if let picked, picked.isCopy {
            try? FileManager.default.removeItem(at: picked.url)
        }
    }
}
