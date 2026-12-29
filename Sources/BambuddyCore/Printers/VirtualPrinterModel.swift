import BambuddyAPI
import Foundation
import ReflexKit

public enum VirtualPrinterAction: Sendable {
    case refresh
    /// Opens the review, or the section that has the files of this printer.
    case open(Int)
    case close
    case accept(Int)
    case requestDiscard(Int)
    case confirmDiscard
    case cancelDiscard
    case dismissError
}

public enum VirtualPrinterMessage: Sendable {
    case setVisible(Bool)
    case changed
    case loaded(VirtualPrinterContent)
    /// The server does not answer now: the old content stays.
    case failed
    case finished(accepted: String?, APIError?)
}

public struct VirtualPrinterContent: Codable, Equatable, Sendable {
    public var printers: [VirtualPrinter] = []
    public var uploads: [PendingUpload] = []
    public var queue: [QueueItem] = []
    /// The folder of each printer that saves its files in the library.
    public var folders: [Int: Int] = [:]
    /// The newest files of this folder.
    public var saved: [Int: [StoredFile]] = [:]
}

/// A model in the tray of a virtual printer.
public struct TrayItem: Codable, Equatable, Sendable, Identifiable {
    /// The kind and the identifier: two lists can have the same number.
    public var id: String
    public var name: String
    public var filename: String?
    public var uploadID: Int?
    public var archiveID: Int?
    public var fileID: Int?
    public var bytes: Int?
    public var date: Date?

    public init(
        id: String, name: String, filename: String? = nil, uploadID: Int? = nil, archiveID: Int? = nil,
        fileID: Int? = nil, bytes: Int? = nil, date: Date? = nil,
    ) {
        self.id = id
        self.name = name
        self.filename = filename
        self.uploadID = uploadID
        self.archiveID = archiveID
        self.fileID = fileID
        self.bytes = bytes
        self.date = date
    }
}

public struct VirtualPrinterState: Codable, Equatable, Sendable {
    public var content = VirtualPrinterContent()
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    public var isVisible = false
    public var opened: Int?
    /// A command is in progress for this file.
    public var busyUpload: Int?
    public var discard: Int?
    /// The name of the last accepted file. The screen shows it as a confirmation.
    public var accepted: String?
    public var error: UserError?

    public init() {}

    public var openedPrinter: VirtualPrinter? {
        content.printers.first { $0.id == opened }
    }

    public var discardUpload: PendingUpload? {
        content.uploads.first { $0.id == discard }
    }

    /// The models in the tray, the newest or the next one first.
    public func items(of printer: VirtualPrinter) -> [TrayItem] {
        switch printer.mode {
        case .review:
            content.uploads.map {
                TrayItem(
                    id: "upload-\($0.id)", name: $0.title, filename: $0.filename, uploadID: $0.id, bytes: $0.bytes,
                    date: $0.date,
                )
            }
        case .queue:
            content.queue.map {
                TrayItem(id: "queue-\($0.id)", name: $0.name, archiveID: $0.archiveID, fileID: $0.fileID)
            }
        case .library:
            (content.saved[printer.id] ?? []).map {
                TrayItem(
                    id: "file-\($0.id)", name: $0.title, filename: $0.filename, fileID: $0.hasImage ? $0.id : nil,
                    bytes: $0.bytes, date: $0.date,
                )
            }
        case .proxy, .other: []
        }
    }
}

/// The virtual printers of the server and the files that they received.
public final class VirtualPrinterModel: ScreenModel<
    VirtualPrinterState, VirtualPrinterAction, VirtualPrinterMessage
> {
    static let interval = 15.0
    nonisolated static let folderName = "Virtual Printer"

    var onWaiting: (@MainActor (Int) -> Void)?
    var onQueue: (@MainActor () -> Void)?
    var onLibrary: (@MainActor (Int?) -> Void)?

    private let client: BambuddyClient
    private let clock: any AppClock

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: VirtualPrinterState())
    }

    override public func update(
        _ state: inout VirtualPrinterState, _ event: Event,
    ) -> Effect<VirtualPrinterMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.setVisible(isVisible)):
            state.isVisible = isVisible
            return isVisible ? load() : .cancel("load")
        case .message(.changed):
            return state.isVisible && state.busyUpload == nil ? load() : .none
        case let .message(.loaded(content)):
            state.content = content
            if state.openedPrinter == nil {
                state.opened = nil
            }
            if state.discardUpload == nil {
                state.discard = nil
            }
        case .message(.failed): break
        case let .message(.finished(accepted, error)):
            if error == nil {
                // The file is not in the tray now. A second tap would give an error.
                state.content.uploads.removeAll { $0.id == state.busyUpload }
            }
            state.busyUpload = nil
            state.error = error.map(UserError.init)
            state.accepted = error == nil ? accepted : nil
            state.successes += error == nil ? 1 : 0
            return state.isVisible ? load() : .none
        }
        return .none
    }

    private func act(
        _ state: inout VirtualPrinterState, _ action: VirtualPrinterAction,
    ) -> Effect<VirtualPrinterMessage> {
        switch action {
        case .refresh: return state.isVisible ? load() : .none
        case let .open(id):
            guard let printer = state.content.printers.first(where: { $0.id == id }) else { return .none }
            switch printer.mode {
            case .queue: return .run { [weak self] _ in self?.onQueue?() }
            case .library:
                let folder = state.content.folders[id]
                return .run { [weak self] _ in self?.onLibrary?(folder) }
            case .review, .proxy, .other: state.opened = id
            }
            state.accepted = nil
            state.error = nil
        case .close:
            state.opened = nil
            state.discard = nil
        case let .accept(id):
            guard let upload = state.content.uploads.first(where: { $0.id == id }) else { return .none }
            return perform(&state, id, accepted: upload.title) { try await $0.acceptUpload(id) }
        case let .requestDiscard(id):
            state.discard = state.content.uploads.contains { $0.id == id } ? id : nil
        case .cancelDiscard: state.discard = nil
        case .confirmDiscard:
            guard let id = state.discard else { return .none }
            state.discard = nil
            return perform(&state, id) { try await $0.discardUpload(id) }
        case .dismissError: state.error = nil
        }
        return .none
    }

    private func perform(
        _ state: inout VirtualPrinterState, _ id: Int, accepted: String? = nil,
        _ command: @escaping @Sendable (BambuddyClient) async throws -> Void,
    ) -> Effect<VirtualPrinterMessage> {
        guard state.busyUpload == nil else { return .none }
        state.busyUpload = id
        state.error = nil
        state.accepted = nil
        return .merge(.cancel("load"), .run(id: "command") { [client] send in
            switch await attempt({ try await command(client) }) {
            case .success: send(.finished(accepted: accepted, nil))
            case let .failure(error): send(.finished(accepted: nil, error))
            }
        })
    }

    /// Reads now and then each 15 seconds: the server has no live message for a new file.
    private func load() -> Effect<VirtualPrinterMessage> {
        .run(id: "load") { [client, clock] send in
            repeat {
                let result = await attempt { try await Self.read(client) }
                guard !Task.isCancelled else { return }
                switch result {
                case let .success(content): send(.loaded(content))
                case .failure(.forbidden), .failure(.rejected(status: 404, message: _)):
                    // This server has no virtual printer for this account. The next visit asks again.
                    send(.loaded(VirtualPrinterContent()))
                    return
                case .failure: send(.failed)
                }
            } while await (try? clock.sleep(Self.interval)) != nil
        }
    }

    private nonisolated static func read(_ client: BambuddyClient) async throws -> VirtualPrinterContent {
        var content = try await VirtualPrinterContent(printers: client.virtualPrinters())
        let modes = Set(content.printers.map(\.mode))
        if modes.contains(.review) {
            content.uploads = try await client.pendingUploads()
        }
        if modes.contains(.queue) {
            content.queue = try await client.queue().filter { $0.status == .pending }
        }
        if modes.contains(.library) {
            let folders = try await client.folders()
            for printer in content.printers where printer.mode == .library {
                let shared = folders.first { $0.parentID == nil && $0.name == folderName }?.id
                if let folder = printer.folderID ?? shared {
                    content.folders[printer.id] = folder
                    content.saved[printer.id] = try await Array(client.files(folder: folder).prefix(20))
                }
            }
        }
        return content
    }

    override public func stateDidChange(from old: VirtualPrinterState, to new: VirtualPrinterState) {
        if old.content.uploads.count != new.content.uploads.count {
            onWaiting?(new.content.uploads.count)
        }
    }
}
