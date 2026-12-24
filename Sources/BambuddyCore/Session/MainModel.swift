import BambuddyAPI
import Foundation
import ReflexKit

public enum Section: String, Codable, Sendable, CaseIterable, Identifiable {
    case printers, queue, makerWorld, archive, filament

    public var id: String {
        rawValue
    }
}

public enum MainAction: Sendable {
    case selectSection(Section)
    case openSettings
    case closeSettings
    /// Reads the data of the section in focus again.
    case refresh
}

public enum MainMessage: Sendable {
    case activate
    case deactivate
    case hub(HubState)
    /// A text from the share sheet of the system.
    case shared(String)
}

public struct MainState: Codable, Equatable, Sendable {
    public var section = Section.printers
    public var isSettingsOpen = false
    public var isActive = false
    public var isDemo: Bool
    public var serverName: String
    /// The number of printers that need the user: the badge of the section.
    public var attention = 0
    /// The data is old, and the last reads failed.
    public var isStale = false
    public var lastUpdate: Date?
}

/// The sections of a server and the live data that they share.
public final class MainModel: ScreenModel<MainState, MainAction, MainMessage> {
    public let printers: PrinterListModel
    public let queue: QueueModel
    public let archive: ArchiveModel
    public let filament: FilamentModel
    public let browse: BrowseModel
    public let importer: ImportModel
    public let settings: SettingsModel
    public let images: ImageLibrary
    let hub: PrinterHub

    private let client: BambuddyClient
    private let clock: any AppClock
    private var cameras: [Int: CameraModel] = [:]

    init(session: SavedSession, services: AppServices, report: @escaping @MainActor @Sendable (AppMessage) -> Void) {
        let client = services.client(for: session) {
            Task { @MainActor in report(.sessionEnded) }
        }
        self.client = client
        clock = services.clock
        hub = PrinterHub(client: client, clock: services.clock)
        images = ImageLibrary(client: client)
        printers = PrinterListModel(client: client, clock: services.clock)
        queue = QueueModel(client: client, clock: services.clock)
        archive = ArchiveModel(client: client, clock: services.clock)
        filament = FilamentModel(client: client)
        browse = BrowseModel(isDemo: session.isDemo, open: services.open)
        importer = ImportModel(client: client, clock: services.clock, open: services.open)
        settings = SettingsModel(session: session, client: client) { report(.signedOut) }
        super.init(initialState: MainState(isDemo: session.isDemo, serverName: session.address.displayName))
        hub.onChange = { [weak self] in
            guard let self else { return }
            receive(.hub(hub.state))
        }
        hub.onEvent = { [weak self] in self?.forward($0) }
        browse.onImport = { [weak self] in self?.importer.receive(.open($0)) }
        printers.onRefresh = { [weak self] in self?.hub.send(.refresh) }
        printers.onStatus = { [weak self] in self?.hub.receive(.status(printerID: $0, $1)) }
    }

    /// The camera of a printer. The list and the detail screen share it.
    public func camera(for printer: Int) -> CameraModel {
        if let camera = cameras[printer] {
            return camera
        }
        let camera = CameraModel(printer: printer, client: client, clock: clock)
        cameras[printer] = camera
        return camera
    }

    override public func update(_ state: inout MainState, _ event: Event) -> Effect<MainMessage> {
        switch event {
        case let .action(.selectSection(section)): state.section = section
        case .action(.openSettings): state.isSettingsOpen = true
        case .action(.closeSettings): state.isSettingsOpen = false
        case .action(.refresh): refresh(state.section)
        case .message(.activate): state.isActive = true
        case .message(.deactivate): state.isActive = false
        case let .message(.shared(text)):
            state.section = .makerWorld
            state.isSettingsOpen = false
            importer.receive(.openText(text))
        case let .message(.hub(hub)):
            state.attention = hub.printers.count(where: \.status.needsUser)
            state.isStale = hub.isStale
            state.lastUpdate = hub.lastUpdate
            printers.receive(.hub(hub))
            archive.receive(.printers(hub.printers.map(\.printer)))
            importer.receive(.printers(hub.printers.map(\.printer)))
        }
        return .none
    }

    override public func stateDidChange(from old: MainState, to new: MainState) {
        if old.isActive != new.isActive {
            hub.send(new.isActive ? .start : .stop)
            for camera in cameras.values {
                camera.receive(.setActive(new.isActive))
            }
        }
        if old.isActive != new.isActive || old.section != new.section {
            queue.receive(.setVisible(new.isActive && new.section == .queue))
            archive.receive(.setVisible(new.isActive && new.section == .archive))
            filament.receive(.setVisible(new.isActive && new.section == .filament))
            browse.receive(.setVisible(new.isActive && new.section == .makerWorld))
            if new.isActive, new.section == .makerWorld {
                importer.receive(.loadRecent)
            }
        }
        if new.isSettingsOpen, !old.isSettingsOpen {
            settings.receive(.appeared)
        }
    }

    private func refresh(_ section: Section) {
        switch section {
        case .printers: hub.send(.refresh)
        case .queue: queue.send(.refresh)
        case .archive: archive.send(.refresh)
        case .filament: filament.send(.refresh)
        case .makerWorld:
            browse.send(.reload)
            importer.receive(.loadRecent)
        }
    }

    private func forward(_ event: ServerEvent) {
        switch event {
        case .queueChanged: queue.receive(.changed)
        case .archiveChanged:
            queue.receive(.changed)
            archive.receive(.changed)
        case .inventoryChanged: filament.receive(.changed)
        case .status, .other: break
        }
    }

    override public func close() {
        super.close()
        hub.close()
        printers.close()
        queue.close()
        archive.close()
        filament.close()
        browse.close()
        importer.close()
        settings.close()
        for camera in cameras.values {
            camera.close()
        }
    }
}
