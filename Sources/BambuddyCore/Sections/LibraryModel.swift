import BambuddyAPI
import Foundation
import ReflexKit

public enum LibraryAction: Sendable {
    case refresh
    case openFolder(Int)
    /// Goes to the folder that has the open one.
    case closeFolder
    case search(String)
    case showMore
    case openFile(Int)
    case closeFile
    /// The next three are for the open file. The menu of a card names its file.
    case slice
    /// Opens the screen that starts a print.
    case requestQueue
    case openLayers
    case requestRemoval
    case sliceFile(Int)
    case requestFileQueue(Int)
    case requestFileRemoval(Int)
    case requestRename(Int)
    case setName(String)
    case confirmRename
    case cancelRename
    case confirmRemoval
    case cancelRemoval
    case dismissError
    case dismissSent
}

public enum LibraryMessage: Sendable {
    case setVisible(Bool)
    case changed
    case printers([Printer])
    /// Shows a folder that a different section knows. The next answer of the server confirms it.
    case showFolder(Int?)
    /// Opens a file. A new file comes with the next answer of the server.
    case showFile(Int, folder: Int?)
    case loaded(Result<LibraryContent, APIError>)
    /// The print is in the queue of this printer.
    case queued(file: Int?, printer: String)
    case removed(Int, APIError?)
    case renamed(Int, name: String, APIError?)
}

public struct LibraryContent: Codable, Equatable, Sendable {
    public var folders: [LibraryFolder] = []
    public var files: [StoredFile] = []
}

public struct LibraryState: Codable, Equatable, Sendable {
    public static let pageSize = 60

    public var content = LibraryContent()
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    public var printers: [Printer] = []
    public var hasLoaded = false
    public var isVisible = false
    /// nil is the start of the library.
    public var folder: Int?
    public var query = ""
    public var limit = pageSize
    public var opened: Int?
    /// This file opens when it is in the list.
    public var waitsFor: Int?
    public var asksRemoval = false
    public var isRemoving = false
    /// The file of the question about the trash and of the running removal.
    public var removing: Int?
    /// The new name of a file, without the ending. nil when the person does not change a name.
    public var rename: Rename?
    /// The file that gets its new name now.
    public var renaming: Int?
    /// The error of a change whose file is not open. The list shows it.
    public var listError: UserError?
    /// The name of the printer that got the last file. The screen shows it as a confirmation.
    public var sentTo: String?
    public var sentFile: Int?
    public var error: UserError?

    public struct Rename: Codable, Equatable, Sendable {
        public var file: Int
        public var name: String
    }

    public init() {}

    public var openedFile: StoredFile? {
        file(opened)
    }

    public func file(_ id: Int?) -> StoredFile? {
        content.files.first { $0.id == id }
    }

    /// The complete new name of the file. nil when it is not correct or not new.
    public var newFilename: String? {
        guard let rename, let file = file(rename.file) else { return nil }
        let name = rename.name.trimmingCharacters(in: .whitespacesAndNewlines)
        // The ending tells the server and the app the type of the file, so it stays.
        let filename = name + file.filename.dropFirst(file.title.count)
        let isCorrect = !name.isEmpty && !name.contains("/") && !name.contains("\\") && filename.count <= 255
        return isCorrect && filename != file.filename ? filename : nil
    }

    public var openedFolder: LibraryFolder? {
        content.folders.first { $0.id == folder }
    }

    /// The text of the search; nil when the person looks at the folders.
    public var activeQuery: String? {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    /// The folders in the open folder. A search has no folders.
    public var folders: [LibraryFolder] {
        guard activeQuery == nil else { return [] }
        return content.folders.filter { $0.parentID == folder }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public var files: [StoredFile] {
        if let activeQuery {
            return content.files.filter { $0.filename.localizedStandardContains(activeQuery) }
        }
        return content.files.filter { $0.folderID == folder }
    }

    /// The newest files of a folder and of the folders in it.
    public func preview(of folder: LibraryFolder) -> [StoredFile] {
        var ids: Set<Int> = [folder.id]
        // The server puts each parent before its children.
        for child in content.folders where child.parentID.map(ids.contains) == true {
            ids.insert(child.id)
        }
        return Array(content.files.lazy.filter { $0.hasImage && $0.folderID.map(ids.contains) == true }.prefix(3))
    }
}

/// The files on the server: folders, search, and the way to the slicer or to the queue.
public final class LibraryModel: ScreenModel<LibraryState, LibraryAction, LibraryMessage> {
    var onSlice: (@MainActor (LibraryFile) -> Void)?
    var onPrint: (@MainActor (PrintJob) -> Void)?
    var onLayers: (@MainActor (LayersFile) -> Void)?
    var onFolders: (@MainActor ([LibraryFolder]) -> Void)?

    private let client: BambuddyClient

    init(client: BambuddyClient) {
        self.client = client
        super.init(initialState: LibraryState())
    }

    override public func update(_ state: inout LibraryState, _ event: Event) -> Effect<LibraryMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    private func act(_ state: inout LibraryState, _ action: LibraryAction) -> Effect<LibraryMessage> {
        switch action {
        case .refresh: return load()
        case let .openFolder(id):
            guard state.content.folders.contains(where: { $0.id == id }) else { return .none }
            state.folder = id
            state.query = ""
            state.limit = LibraryState.pageSize
        case .closeFolder:
            state.folder = state.openedFolder?.parentID
            state.limit = LibraryState.pageSize
        case let .search(text):
            state.query = text
            state.limit = LibraryState.pageSize
        case .showMore: state.limit += LibraryState.pageSize
        case let .openFile(id):
            guard state.content.files.contains(where: { $0.id == id }) else { return .none }
            closeFile(&state)
            state.opened = id
        case .closeFile:
            closeFile(&state)
            state.error = state.listError
            state.listError = nil
        case .slice: return state.opened.map { act(&state, .sliceFile($0)) } ?? .none
        case .requestQueue: return state.opened.map { act(&state, .requestFileQueue($0)) } ?? .none
        case .requestRemoval: return state.opened.map { act(&state, .requestFileRemoval($0)) } ?? .none
        case let .sliceFile(id):
            guard let file = state.file(id), file.canSlice else { return .none }
            return .run { [weak self] _ in self?.onSlice?(file.file) }
        case let .requestFileQueue(id):
            guard let file = state.file(id), file.isSliced else { return .none }
            state.sentTo = nil
            state.error = nil
            let job = PrintJob(origin: .library, source: .file(file.id), name: file.title, model: file.printerModel)
            return .run { [weak self] _ in self?.onPrint?(job) }
        case let .requestFileRemoval(id):
            guard !state.isRemoving, let file = state.file(id), !file.isExternal else { return .none }
            state.rename = nil
            state.removing = id
            state.asksRemoval = true
        case .openLayers:
            guard let file = state.openedFile, file.isSliced else { return .none }
            let layers = LayersFile(origin: .library, source: .file(file.id), name: file.title)
            return .run { [weak self] _ in self?.onLayers?(layers) }
        case .cancelRemoval: state.asksRemoval = false
        case .requestRename, .setName, .confirmRename, .cancelRename: return rename(&state, action)
        case .dismissSent: state.sentTo = nil
        case .confirmRemoval: return remove(&state)
        case .dismissError:
            if state.error == nil {
                state.listError = nil
            }
            state.error = nil
        }
        return .none
    }

    private func remove(_ state: inout LibraryState) -> Effect<LibraryMessage> {
        guard state.asksRemoval, !state.isRemoving, let id = state.removing else { return .none }
        state.asksRemoval = false
        state.isRemoving = true
        state.error = nil
        state.listError = nil
        return .run(id: "remove") { [client] send in
            switch await attempt({ try await client.removeFile(id) }) {
            case .success: send(.removed(id, nil))
            case let .failure(error): send(.removed(id, error))
            }
        }
    }

    private func rename(_ state: inout LibraryState, _ action: LibraryAction) -> Effect<LibraryMessage> {
        switch action {
        case let .requestRename(id):
            guard state.renaming == nil, let file = state.file(id), !file.isExternal else { return .none }
            state.asksRemoval = false
            state.rename = LibraryState.Rename(file: id, name: file.title)
        case let .setName(name): state.rename?.name = name
        case .confirmRename:
            guard state.renaming == nil, let id = state.rename?.file, let name = state.newFilename else {
                return .none
            }
            state.rename = nil
            state.renaming = id
            state.error = nil
            state.listError = nil
            return .run(id: "rename") { [client] send in
                switch await attempt({ try await client.renameFile(id, to: name) }) {
                case .success: send(.renamed(id, name: name, nil))
                case let .failure(error): send(.renamed(id, name: name, error))
                }
            }
        default: state.rename = nil
        }
        return .none
    }

    /// The person can look at a different file when the answer comes.
    private func fail(_ state: inout LibraryState, _ file: Int, _ error: APIError) {
        if state.opened != nil, state.opened != file {
            state.listError = UserError(error)
        } else {
            state.error = UserError(error)
        }
    }

    private func openWaiting(_ state: inout LibraryState) {
        guard let file = state.content.files.first(where: { $0.id == state.waitsFor }) else { return }
        state.waitsFor = nil
        state.opened = file.id
        state.folder = file.folderID
    }

    private func closeFile(_ state: inout LibraryState) {
        state.opened = nil
        state.asksRemoval = false
        state.rename = nil
        state.sentTo = nil
        state.error = nil
    }

    private func handle(_ state: inout LibraryState, _ message: LibraryMessage) -> Effect<LibraryMessage> {
        switch message {
        case let .setVisible(isVisible):
            state.isVisible = isVisible
            return isVisible ? load() : .none
        case .changed: return state.isVisible ? load() : .none
        case let .printers(printers): state.printers = printers
        case let .showFolder(folder):
            closeFile(&state)
            state.folder = folder
            state.query = ""
            state.limit = LibraryState.pageSize
        case let .showFile(id, folder):
            closeFile(&state)
            state.query = ""
            state.limit = LibraryState.pageSize
            state.folder = folder ?? state.content.files.first { $0.id == id }?.folderID
            state.waitsFor = id
            openWaiting(&state)
            return state.waitsFor == nil ? .none : load()
        case let .loaded(.success(content)):
            state.content = content
            onFolders?(content.folders)
            openWaiting(&state)
            state.hasLoaded = true
            if state.error?.kind == .unreachable {
                state.error = nil
            }
            if state.openedFolder == nil {
                state.folder = nil
            }
            if state.openedFile == nil {
                state.opened = nil
            }
            if state.file(state.removing) == nil {
                state.asksRemoval = false
            }
            if state.file(state.rename?.file) == nil {
                state.rename = nil
            }
        case .loaded(.failure(.cancelled)): break
        case let .loaded(.failure(error)): state.error = UserError(error)
        case let .queued(file, printer):
            state.sentTo = printer
            state.sentFile = file
            state.successes += 1
        case .removed, .renamed: return finish(&state, message)
        }
        return .none
    }

    /// The end of a change of one file.
    private func finish(_ state: inout LibraryState, _ message: LibraryMessage) -> Effect<LibraryMessage> {
        switch message {
        case let .removed(id, error):
            state.isRemoving = false
            if let error {
                fail(&state, id, error)
                return .none
            }
            state.content.files.removeAll { $0.id == id }
            state.successes += 1
            if state.opened == id {
                closeFile(&state)
            }
            return load()
        case let .renamed(id, name, error):
            state.renaming = nil
            if let error {
                fail(&state, id, error)
                return .none
            }
            if let index = state.content.files.firstIndex(where: { $0.id == id }) {
                state.content.files[index].filename = name
                state.content.files[index].title = FileName.title(name)
            }
            state.successes += 1
            return load()
        default: return .none
        }
    }

    private func load() -> Effect<LibraryMessage> {
        .run(id: "load") { [client] send in
            await send(.loaded(attempt {
                async let folders = client.folders()
                async let files = client.files()
                return try await LibraryContent(folders: folders, files: files)
            }))
        }
    }
}
