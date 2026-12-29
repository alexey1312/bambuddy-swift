import BambuddyAPI
import Foundation
import ReflexKit

/// A file of the device. The state of the screens has only its name: a path can contain private words.
public struct PickedFile: Equatable, Sendable {
    public var url: URL
    public var name: String
    /// The system made this copy for the app, so the app deletes it.
    public var isCopy: Bool

    public init(url: URL, name: String? = nil, isCopy: Bool = false) {
        self.url = url
        self.name = name ?? url.lastPathComponent
        self.isCopy = isCopy
    }
}

public enum UploadAction: Sendable {
    /// Shows the files of the device.
    case choose, cancelChoice
    /// The library opens the dialog for its open folder.
    case select(PickedFile)
    case selectFolder(Int?)
    case start
    /// Stops the transfer. The file stays selected.
    case stop
    case close
    case openUploaded
    /// Opens the file that has the same content.
    case openSame
}

public enum UploadMessage: Sendable {
    case open(PickedFile, folder: Int?)
    case folders([LibraryFolder])
    case read(Result<PickedContent, UploadFailure>)
    case progress(Double)
    case finished(Result<UploadedFile, UploadFailure>)
    case checking
    /// The files of the library before the transfer.
    case known(Set<Int>)
    /// The person stopped the transfer, and the library does not have the file.
    case stopped
}

public struct PickedContent: Equatable, Sendable {
    var url: URL
    var size: Int
    var problem: UploadProblem?
}

/// The app does not send this file.
public enum UploadProblem: String, Codable, Sendable {
    case type, plainGCode, damaged, empty

    init(_ problem: UploadCheck.Problem) {
        self = switch problem {
        case .type: .type
        case .plainGCode: .plainGCode
        case .damaged: .damaged
        case .empty: .empty
        }
    }
}

public enum UploadFailure: Error, Codable, Equatable, Sendable {
    /// The app cannot read the file on the device, or the device has no space for the copy.
    case unreadable
    /// The server or a proxy before it has a lower limit.
    case tooLarge
    /// The connection ended, and the file is not in the folder.
    case notArrived
    /// The connection ended, and the app cannot look in the folder.
    case unknown
    case server(UserError)
}

public struct UploadState: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case reading, ready, sending
        /// The answer is lost, so the app looks for the file.
        case checking
        case done
    }

    public var isOpen = false
    /// The system shows its files, and the person selects one.
    public var isChoosing = false
    /// The name on the server.
    public var name = ""
    /// The server does not accept the name of the file on the device.
    public var hasNewName = false
    public var size = 0
    public var folder: Int?
    public var folders: [LibraryFolder] = []
    public var phase = Phase.reading
    public var progress = 0.0
    public var problem: UploadProblem?
    public var failure: UploadFailure?
    public var uploaded: Int?
    public var sameAs: Int?
    public var successes = 0
    /// The files of the library before the transfer.
    var known: Set<Int> = []

    public init() {}

    public var isBusy: Bool {
        phase == .sending || phase == .checking
    }

    public var isFolderReadOnly: Bool {
        folders.first { $0.id == folder }?.isReadOnly == true
    }

    public var canStart: Bool {
        phase == .ready && problem == nil && !isFolderReadOnly && failure != .unreadable
    }

    public var isSliced: Bool {
        FileName.isSliced(name)
    }
}

/// Sends one file of the device to the library. Only the person starts a transfer, also after an error.
public final class UploadModel: ScreenModel<UploadState, UploadAction, UploadMessage> {
    /// The library has a new file.
    var onDone: (@MainActor () -> Void)?
    var onOpen: (@MainActor (_ file: Int, _ folder: Int?) -> Void)?
    /// The folder that the library shows now.
    var openFolder: (@MainActor () -> Int?)?

    private let client: BambuddyClient
    private let clock: any AppClock
    private var file: URL?
    private var copy: URL?

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: UploadState())
    }

    override public func update(_ state: inout UploadState, _ event: Event) -> Effect<UploadMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.open(file, folder)): return open(&state, file, folder: folder)
        case let .message(.folders(folders)): state.folders = folders
        case let .message(.read(.success(content))):
            guard state.phase == .reading else { return .none }
            file = content.url
            state.size = content.size
            state.problem = content.problem
            state.phase = .ready
        case let .message(.read(.failure(failure))):
            state.failure = failure
            state.phase = .ready
        case let .message(.progress(progress)):
            state.progress = max(state.progress, progress)
        case .message(.checking): state.phase = .checking
        case let .message(.known(files)): state.known = files
        case .message(.stopped): state.phase = .ready
        case let .message(.finished(result)): finish(&state, result)
        }
        return .none
    }

    private func act(_ state: inout UploadState, _ action: UploadAction) -> Effect<UploadMessage> {
        switch action {
        case let .select(file): return open(&state, file, folder: openFolder?())
        case let .selectFolder(folder):
            guard state.phase == .ready else { return .none }
            state.folder = folder
            state.failure = nil
        case .choose:
            // An open upload stays on the screen.
            state.isChoosing = !state.isOpen
        case .cancelChoice: state.isChoosing = false
        case .start: return start(&state)
        case .stop: return stop(&state)
        case .close:
            guard !state.isBusy else { return .none }
            clear(&state)
            return .cancel("read")
        case .openUploaded: return show(&state, state.uploaded, folder: state.folder)
        case .openSame: return show(&state, state.sameAs, folder: nil)
        }
        return .none
    }

    private func open(_ state: inout UploadState, _ picked: PickedFile, folder: Int?) -> Effect<UploadMessage> {
        // A second file does not stop the transfer of the first one.
        guard !state.isBusy else {
            if picked.isCopy {
                try? FileManager.default.removeItem(at: picked.url)
            }
            return .none
        }
        clear(&state)
        state.isOpen = true
        state.name = UploadCheck.acceptedName(picked.name)
        state.hasNewName = state.name != picked.name
        state.folder = folder
        if picked.isCopy {
            copy = picked.url
        }
        return .run(id: "read") { send in
            await send(.read(Self.read(picked)))
        }
    }

    private nonisolated static func read(_ picked: PickedFile) async -> Result<PickedContent, UploadFailure> {
        FileAccess.with(picked.url) {
            do {
                let handle = try FileHandle(forReadingFrom: picked.url)
                defer { try? handle.close() }
                let head = try handle.read(upToCount: 4) ?? Data()
                let size = try Int(handle.seekToEnd())
                let problem = UploadCheck.problem(name: picked.name, head: head, size: size)
                return .success(PickedContent(url: picked.url, size: size, problem: problem.map(UploadProblem.init)))
            } catch {
                return .failure(.unreadable)
            }
        }
    }

    private func start(_ state: inout UploadState) -> Effect<UploadMessage> {
        guard state.canStart, let file else { return .none }
        state.phase = .sending
        state.progress = 0
        state.failure = nil
        let (name, folder, size) = (state.name, state.folder, state.size)
        return .run(id: "send") { [client, clock] send in
            // These files are in the library before the upload.
            let old: Set<Int>
            switch await attempt({ try await client.files() }) {
            case let .success(files):
                old = Set(files.map(\.id))
                send(.known(old))
            case .failure(.cancelled): return
            case let .failure(error):
                send(.finished(.failure(.server(UserError(error)))))
                return
            }
            let body: UploadBody
            do {
                body = try FileAccess.with(file) { try UploadBody(source: file, name: name) }
            } catch {
                if !Task.isCancelled {
                    send(.finished(.failure(.unreadable)))
                }
                return
            }
            let result = await attempt {
                try await client.upload(body, folder: folder) { value in
                    Task { @MainActor in send(.progress(value)) }
                }
            }
            switch result {
            case let .success(file): send(.finished(.success(file)))
            case .failure(.cancelled): break
            case let .failure(.rejected(status, _)) where status == 413: send(.finished(.failure(.tooLarge)))
            case .failure(.unreachable):
                send(.checking)
                await send(.finished(Self.find(client, clock) {
                    $0.filename == name && $0.folderID == folder && $0.bytes == size && !old.contains($0.id)
                }))
            case let .failure(error): send(.finished(.failure(.server(UserError(error)))))
            }
        }
    }

    private func stop(_ state: inout UploadState) -> Effect<UploadMessage> {
        guard state.phase == .sending else { return .none }
        guard state.progress >= 1 else {
            state.phase = .ready
            return .cancel("send")
        }
        // The server has all bytes and can save the file, so the app looks for it.
        state.phase = .checking
        let (name, folder, size, old) = (state.name, state.folder, state.size, state.known)
        return .run(id: "send") { [client, clock] send in
            let result = await Self.find(client, clock) {
                $0.filename == name && $0.folderID == folder && $0.bytes == size && !old.contains($0.id)
            }
            if case .failure(.notArrived) = result {
                send(.stopped)
            } else {
                send(.finished(result))
            }
        }
    }

    /// The server can still save the file after the end of the connection.
    private nonisolated static func find(
        _ client: BambuddyClient, _ clock: any AppClock, _ isSame: @Sendable (StoredFile) -> Bool,
    ) async -> Result<UploadedFile, UploadFailure> {
        var hasList = false
        for _ in 0 ..< 4 {
            try? await clock.sleep(2)
            guard case let .success(files) = await attempt({ try await client.files() }) else { continue }
            hasList = true
            if let file = files.first(where: isSame) {
                return .success(UploadedFile(id: file.id))
            }
        }
        return .failure(hasList ? .notArrived : .unknown)
    }

    private func finish(_ state: inout UploadState, _ result: Result<UploadedFile, UploadFailure>) {
        switch result {
        case let .success(file):
            state.phase = .done
            state.progress = 1
            state.uploaded = file.id
            state.sameAs = file.sameAs
            state.failure = nil
            state.successes += 1
            removeCopy()
            onDone?()
        case let .failure(failure):
            state.phase = .ready
            state.failure = failure
        }
    }

    private func show(_ state: inout UploadState, _ id: Int?, folder: Int?) -> Effect<UploadMessage> {
        guard let id else { return .none }
        clear(&state)
        return .run { [weak self] _ in self?.onOpen?(id, folder) }
    }

    private func clear(_ state: inout UploadState) {
        removeCopy()
        file = nil
        let (folders, successes) = (state.folders, state.successes)
        state = UploadState()
        state.folders = folders
        state.successes = successes
    }

    private func removeCopy() {
        if let copy {
            try? FileManager.default.removeItem(at: copy)
        }
        copy = nil
    }

    override public func close() {
        super.close()
        removeCopy()
    }
}

/// The app can read a file outside its own folder only between these two calls of the system.
enum FileAccess {
    static func with<Value>(_ url: URL, _ work: () throws -> Value) rethrows -> Value {
        #if canImport(Darwin)
            let isOpen = url.startAccessingSecurityScopedResource()
            defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
        #endif
        return try work()
    }
}
