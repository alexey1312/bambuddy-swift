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
    case slice
    case requestQueue
    case selectPrinter(Int)
    case confirmQueue
    case cancelQueue
    case requestRemoval
    case confirmRemoval
    case cancelRemoval
    case dismissError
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
    case queued(printer: String, APIError?)
    case removed(APIError?)
}

public struct LibraryContent: Codable, Equatable, Sendable {
    public var folders: [LibraryFolder] = []
    public var files: [StoredFile] = []
}

/// The dialog that selects a printer for a sliced file.
public struct QueueOrder: Codable, Equatable, Sendable {
    public var fileID: Int
    public var printerID: Int?
    public var isSending = false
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
    public var order: QueueOrder?
    public var asksRemoval = false
    public var isRemoving = false
    /// The name of the printer that got the last file. The screen shows it as a confirmation.
    public var sentTo: String?
    public var error: UserError?

    public init() {}

    public var openedFile: StoredFile? {
        content.files.first { $0.id == opened }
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

    /// nil when the file names no printer model.
    public func fits(_ file: StoredFile, _ printer: Printer) -> Bool? {
        file.fits(printer)
    }
}

/// The files on the server: folders, search, and the way to the slicer or to the queue.
public final class LibraryModel: ScreenModel<LibraryState, LibraryAction, LibraryMessage> {
    var onSlice: (@MainActor (LibraryFile) -> Void)?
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
        case .closeFile: closeFile(&state)
        case .slice:
            guard let file = state.openedFile, file.canSlice else { return .none }
            return .run { [weak self] _ in self?.onSlice?(file.file) }
        case .requestQueue, .selectPrinter, .confirmQueue, .cancelQueue: return order(&state, action)
        case .requestRemoval: state.asksRemoval = state.openedFile.map { !$0.isExternal } ?? false
        case .cancelRemoval: state.asksRemoval = false
        case .confirmRemoval:
            guard state.asksRemoval, !state.isRemoving, let id = state.opened else { return .none }
            state.asksRemoval = false
            state.isRemoving = true
            state.error = nil
            return .run(id: "remove") { [client] send in
                switch await attempt({ try await client.removeFile(id) }) {
                case .success: send(.removed(nil))
                case let .failure(error): send(.removed(error))
                }
            }
        case .dismissError: state.error = nil
        }
        return .none
    }

    private func openWaiting(_ state: inout LibraryState) {
        guard let file = state.content.files.first(where: { $0.id == state.waitsFor }) else { return }
        state.waitsFor = nil
        state.opened = file.id
        state.folder = file.folderID
    }

    private func closeFile(_ state: inout LibraryState) {
        state.opened = nil
        state.order = nil
        state.asksRemoval = false
        state.sentTo = nil
        state.error = nil
    }

    private func order(_ state: inout LibraryState, _ action: LibraryAction) -> Effect<LibraryMessage> {
        switch action {
        case .requestQueue:
            guard let file = state.openedFile, file.isSliced else { return .none }
            state.sentTo = nil
            state.error = nil
            let fitting = state.printers.first { state.fits(file, $0) == true }
            let only = state.printers.count == 1 ? state.printers.first : nil
            state.order = QueueOrder(fileID: file.id, printerID: (fitting ?? only)?.id)
        case let .selectPrinter(id):
            guard state.printers.contains(where: { $0.id == id }) else { return .none }
            state.order?.printerID = id
        case .cancelQueue: state.order = nil
        case .confirmQueue:
            guard let order = state.order, !order.isSending, let printer = order.printerID else { return .none }
            state.order?.isSending = true
            let name = state.printers.first { $0.id == printer }?.name ?? "#\(printer)"
            return .run(id: "queue") { [client] send in
                switch await attempt({ try await client.addToQueue(file: order.fileID, printer: printer) }) {
                case .success: send(.queued(printer: name, nil))
                case let .failure(error): send(.queued(printer: name, error))
                }
            }
        default: break
        }
        return .none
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
                state.order = nil
                state.asksRemoval = false
            }
        case .loaded(.failure(.cancelled)): break
        case let .loaded(.failure(error)): state.error = UserError(error)
        case let .queued(printer, error):
            state.order = nil
            state.error = error.map(UserError.init)
            state.sentTo = error == nil ? printer : nil
            state.successes += error == nil ? 1 : 0
        case let .removed(error):
            state.isRemoving = false
            guard let error else {
                state.content.files.removeAll { $0.id == state.opened }
                state.successes += 1
                closeFile(&state)
                return load()
            }
            state.error = UserError(error)
        }
        return .none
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
