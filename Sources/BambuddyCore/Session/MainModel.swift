import BambuddyAPI
import Foundation
import ReflexKit

public enum Section: String, Codable, Sendable, CaseIterable, Identifiable {
    case printers, queue, models, history, filament

    public var id: String {
        rawValue
    }
}

/// The places of a model: the library of the server, the site and the projects.
public enum ModelsPage: String, Codable, Sendable, CaseIterable, Identifiable {
    case library, makerWorld, projects

    public var id: String {
        rawValue
    }
}

/// The two pages of the past.
public enum HistoryPage: String, Codable, Sendable, CaseIterable, Identifiable {
    case prints, statistics

    public var id: String {
        rawValue
    }
}

public enum MainAction: Sendable {
    case selectSection(Section)
    case selectModelsPage(ModelsPage)
    case selectHistoryPage(HistoryPage)
    case openSettings
    case closeSettings
    /// Reads the data of the section in focus again.
    case refresh
    /// The window for a rating was visible.
    case ratingShown
    /// A different server of the list, by its address.
    case openServer(String)
    case addServer
    case requestServerRemoval(ServerEntry)
    case confirmServerRemoval, cancelServerRemoval
    /// The result of a slice whose card is closed, by the number of the source.
    case showSlice(Int)
    case dismissSlice(Int)
}

public enum MainMessage: Sendable {
    case renamed(SavedSession)
    case activate
    case deactivate
    case hub(HubState)
    /// The number of files that wait for a decision.
    case waitingFiles(Int)
    /// A text from the share sheet of the system.
    case shared(String)
    /// A different app opened a file with this app.
    case openFile(PickedFile)
    case openPrinter(Int, asksStop: Bool)
    case openPlace(AppPlace)
    case servers([ServerEntry])
    case sliced(SliceResult)
}

public struct MainState: Codable, Equatable, Sendable {
    public var section = Section.printers
    public var modelsPage = ModelsPage.library
    public var historyPage = HistoryPage.prints
    public var isSettingsOpen = false
    public var isActive = false
    public var isDemo: Bool
    public var serverName: String
    /// The title of the printers on a phone. nil when the server has no name.
    public var heading: String?
    /// The number of printers that need the user: the badge of the section.
    public var attention = 0
    /// The files that a virtual printer received and that wait for a decision.
    public var waitingFiles = 0
    /// The slices that ended after their card closed. Each one stays until the person closes it.
    public var slices: [SliceResult] = []
    /// The data is old, and the last reads failed.
    public var isStale = false
    public var lastUpdate: Date?
    /// The view shows the window of the system for a rating.
    public var asksForRating = false
    /// The servers of this device, with this one.
    public var servers: [ServerEntry] = []
    public var address = ""
    /// The app asks before it removes this server.
    public var removing: ServerEntry?

    /// One server needs no menu.
    public var hasServerMenu: Bool {
        servers.count > 1 || isDemo && !servers.isEmpty
    }
}

/// The sections of a server and the live data that they share.
public final class MainModel: ScreenModel<MainState, MainAction, MainMessage> {
    public let printers: PrinterListModel
    public let watch: WatchModel
    public let virtualPrinters: VirtualPrinterModel
    public let queue: QueueModel
    /// The screen before a print. The library, the history and the import open it.
    public let printStart: PrintStartModel
    public let layers: LayersModel
    public let library: LibraryModel
    /// Sends a file of the device to the library.
    public let upload: UploadModel
    public let projects: ProjectsModel
    public let projectForm: ProjectFormModel
    public let projectTransfer: ProjectTransferModel
    /// The project of an old print.
    public let printProject: PrintProjectModel
    public let archive: ArchiveModel
    public let statistics: StatisticsModel
    public let filament: FilamentModel
    public let stock: StockModel
    /// The spools in the slots of the printers.
    public let slots: SlotModel
    /// A spool by its code or its tag.
    public let scan: ScanModel
    public let browse: BrowseModel
    public let importer: ImportModel
    public let settings: SettingsModel
    /// The printers in the menu bar of a Mac.
    public let menuBar: MenuBarModel
    /// Adds a printer. Its account is also in the settings.
    public let setup: PrinterSetupModel
    public let images: ImageLibrary
    let hub: PrinterHub
    var onPrinters: (@MainActor ([PrinterSnapshot]) -> Void)?
    private let report: @MainActor @Sendable (AppMessage) -> Void

    private let client: BambuddyClient
    private let clock: any AppClock
    /// nil when the app does not ask for a rating here.
    private var rating: RatingMemory?
    private let preferences: any PreferenceStore
    private var cameras: [Int: CameraModel] = [:]

    init(session: SavedSession, services: AppServices, report: @escaping @MainActor @Sendable (AppMessage) -> Void) {
        let client = services.client(for: session) {
            Task { @MainActor in report(.sessionEnded) }
        }
        self.client = client
        self.report = report
        clock = services.clock
        preferences = services.preferences
        rating = services.hasRating && !session.isDemo ? services.preferences.loadRating() : nil
        hub = PrinterHub(client: client, clock: services.clock)
        images = ImageLibrary(client: client)
        menuBar = MenuBarModel(client: client)
        printers = PrinterListModel(client: client, clock: services.clock)
        watch = WatchModel(client: client, clock: services.clock)
        queue = QueueModel(client: client, clock: services.clock)
        printStart = PrintStartModel(client: client, clock: services.clock)
        layers = LayersModel(client: client)
        virtualPrinters = VirtualPrinterModel(client: client, clock: services.clock)
        library = LibraryModel(client: client)
        upload = UploadModel(client: client, clock: services.clock)
        projects = ProjectsModel(client: client, clock: services.clock)
        projectForm = ProjectFormModel(client: client)
        projectTransfer = ProjectTransferModel(client: client)
        printProject = PrintProjectModel(client: client)
        archive = ArchiveModel(client: client, clock: services.clock, reader: services.searchReader)
        statistics = StatisticsModel(client: client, clock: services.clock)
        filament = FilamentModel(client: client)
        stock = StockModel(client: client, clock: services.clock)
        slots = SlotModel(client: client)
        scan = ScanModel(client: client, host: session.address.host)
        browse = BrowseModel(isDemo: session.isDemo, open: services.open)
        importer = ImportModel(client: client, clock: services.clock, open: services.open)
        setup = PrinterSetupModel(
            client: client, account: AccountModel(address: session.address, services: services),
            clock: services.clock, open: services.open,
        )
        settings = SettingsModel(
            session: session, client: client, services: services,
        ) { report(.signedOut) }
        super.init(initialState: MainState(
            isDemo: session.isDemo, serverName: session.title, heading: session.isDemo ? nil : session.heading,
            address: session.isDemo ? "" : session.address.text,
        ))
        connectHub()
        connectLibrary()
        connectPrintStart()
        connectProjects()
        connectVirtualPrinters()
        browse.onImport = { [weak self] in self?.importer.receive(.open($0)) }
        settings.onName = { report(.renamed($0)) }
        settings.onLanguage = { report(.language($0)) }
        stock.onForecast = { [weak self] in self?.filament.receive(.forecast($0)) }
        printers.onRefresh = { [weak self] in
            self?.hub.send(.refresh)
            self?.virtualPrinters.send(.refresh)
        }
        setup.onAdded = { [weak self] in self?.hub.send(.refresh) }
        setup.onFinish = { [weak self] in self?.printers.receive(.open($0, asksStop: false)) }
        printers.onStatus = { [weak self] in self?.hub.receive(.status(printerID: $0, $1)) }
    }

    private func connectHub() {
        menuBar.onRefresh = { [weak self] in self?.hub.send(.refresh) }
        settings.onMenuBar = { [report] in report(.menuBar($0)) }
        hub.onChange = { [weak self] in
            guard let self else { return }
            receive(.hub(hub.state))
            if hub.state.hasLoaded {
                onPrinters?(hub.state.printers)
            }
        }
        hub.onEvent = { [weak self] in self?.forward($0) }
    }

    private func connectVirtualPrinters() {
        virtualPrinters.onWaiting = { [weak self] in self?.receive(.waitingFiles($0)) }
        virtualPrinters.onQueue = { [weak self] in self?.send(.selectSection(.queue)) }
        virtualPrinters.onLibrary = { [weak self] folder in
            self?.library.receive(.showFolder(folder))
            self?.send(.selectModelsPage(.library))
            self?.send(.selectSection(.models))
        }
    }

    private func connectProjects() {
        projects.onEdit = { [weak self] project in
            guard let self else { return }
            projectForm.receive(.open(
                project, parents: projects.state.parents(for: project), canDelete: projects.state.rights.deletes,
            ))
        }
        projects.onPrint = { [weak self] print in
            self?.archive.receive(.show(print))
            self?.send(.selectHistoryPage(.prints))
            self?.send(.selectSection(.history))
        }
        projects.onFile = { [weak self] file in
            self?.library.receive(.showFile(file.id, folder: file.folderID))
            self?.send(.selectModelsPage(.library))
        }
        projectTransfer.onImported = { [weak self] in self?.projects.receive(.saved($0)) }
        projectTransfer.onChanged = { [weak self] in self?.projects.receive(.changed) }
        projects.onQueue = { [weak self] in self?.send(.selectSection(.queue)) }
        projectForm.onSaved = { [weak self] in self?.projects.receive(.saved($0)) }
        projectForm.onDeleted = { [weak self] in self?.projects.receive(.deleted($0)) }
        printProject.onMoved = { [weak self] in self?.archive.receive(.project(print: $0, $1)) }
    }

    private func connectLibrary() {
        library.onSlice = { [weak self] in self?.importer.receive(.openFile($0)) }
        library.onLayers = { [weak self] in self?.layers.receive(.open($0)) }
        importer.onLayers = { [weak self] in self?.layers.receive(.open($0)) }
        importer.onClose = { [weak self] in self?.library.receive(.changed) }
        importer.onShow = { [weak self] in self?.showFile($0) }
        importer.onResult = { [weak self] in
            self?.receive(.sliced($0))
            self?.library.receive(.changed)
        }
        library.onFolders = { [weak self] in self?.upload.receive(.folders($0)) }
        upload.openFolder = { [weak self] in self?.library.state.folder }
        upload.onDone = { [weak self] in self?.library.receive(.changed) }
        upload.onOpen = { [weak self] in self?.library.receive(.showFile($0, folder: $1)) }
    }

    private func connectPrintStart() {
        scan.onOpenSpool = { [weak self] in self?.filament.send(.openSpool($0)) }
        library.onPrint = { [weak self] in self?.printStart.receive(.open($0)) }
        archive.onPrint = { [weak self] in self?.printStart.receive(.open($0)) }
        importer.onPrint = { [weak self] in self?.printStart.receive(.open($0)) }
        printStart.onSent = { [weak self] job, printer in
            switch job.origin {
            case .library: self?.library.receive(.queued(file: job.source.fileID, printer: printer))
            case .history: self?.archive.receive(.queued(printer: printer))
            case .importer: self?.importer.receive(.queued)
            }
        }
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
        case let .action(.selectModelsPage(page)): state.modelsPage = page
        case let .action(.selectHistoryPage(page)): state.historyPage = page
        case .action(.openSettings): state.isSettingsOpen = true
        case .action(.closeSettings): state.isSettingsOpen = false
        case .action(.refresh): refresh(state)
        case .action(.ratingShown): state.asksForRating = false
        case let .action(.openServer(address)): return tell(.openServer(address))
        case .action(.addServer): return tell(.addServer)
        case let .action(.requestServerRemoval(server)): state.removing = server.id == state.address ? nil : server
        case .action(.cancelServerRemoval): state.removing = nil
        case .action(.dismissSlice), .action(.showSlice), .message(.sliced): return changeSlices(&state, event)
        case .action(.confirmServerRemoval):
            guard let server = state.removing else { return .none }
            state.removing = nil
            return tell(.removeServer(server.id))
        case let .message(.servers(servers)): state.servers = servers
        case .message(.activate): state.isActive = true
        case let .message(.renamed(session)):
            state.serverName = session.title
            state.heading = session.isDemo ? nil : session.heading
            settings.receive(.renamed(session))
        case .message(.deactivate): state.isActive = false
        case let .message(.shared(text)):
            state.section = .models
            state.isSettingsOpen = false
            importer.receive(.openText(text))
        case let .message(.openFile(file)):
            state.section = .models
            state.modelsPage = .library
            state.isSettingsOpen = false
            importer.send(.close)
            upload.receive(.open(file, folder: nil))
        case let .message(.openPrinter(id, asksStop)):
            state.section = .printers
            state.isSettingsOpen = false
            uncover()
            printers.receive(.open(id, asksStop: asksStop))
        case let .message(.openPlace(place)): open(&state, place)
        case let .message(.waitingFiles(count)): state.waitingFiles = count
        case let .message(.hub(hub)):
            state.attention = hub.printers.count(where: \.status.needsUser)
            state.isStale = hub.isStale
            state.lastUpdate = hub.lastUpdate
            if hub.hasLoaded, !hub.isStale, asksForRating(hub.printers) {
                state.asksForRating = true
            }
            printers.receive(.hub(hub))
            menuBar.receive(.hub(hub))
            slots.receive(.printers(hub.printers))
            tellWatch(state.isActive, hub.printers)
            printStart.receive(.printers(hub.printers))
            archive.receive(.printers(hub.printers.map(\.printer)))
            library.receive(.printers(hub.printers.map(\.printer)))
            importer.receive(.printers(hub.printers.map(\.printer)))
        }
        return .none
    }

    /// The root decides about the servers.
    private func tell(_ action: AppAction) -> Effect<MainMessage> {
        .run { [report] _ in await report(.server(action)) }
    }

    override public func stateDidChange(from old: MainState, to new: MainState) {
        if old.isActive != new.isActive {
            hub.send(new.isActive ? .start : .stop)
            setup.receive(.setActive(new.isActive))
            tellWatch(new.isActive, hub.state.printers)
            for camera in cameras.values {
                camera.receive(.setActive(new.isActive))
            }
        }
        if old.isActive != new.isActive || old.section != new.section || old.modelsPage != new.modelsPage
            || old.historyPage != new.historyPage
        {
            func isVisible(_ section: Section) -> Bool {
                new.isActive && new.section == section
            }
            let showsSite = isVisible(.models) && new.modelsPage == .makerWorld
            virtualPrinters.receive(.setVisible(isVisible(.printers)))
            queue.receive(.setVisible(isVisible(.queue)))
            library.receive(.setVisible(isVisible(.models) && new.modelsPage == .library))
            projects.receive(.setVisible(isVisible(.models) && new.modelsPage == .projects))
            archive.receive(.setVisible(isVisible(.history) && new.historyPage == .prints))
            statistics.receive(.setVisible(isVisible(.history) && new.historyPage == .statistics))
            filament.receive(.setVisible(isVisible(.filament)))
            slots.receive(.setVisible(isVisible(.filament) || isVisible(.printers)))
            if isVisible(.filament) {
                stock.receive(.load)
            }
            browse.receive(.setVisible(showsSite))
            if showsSite {
                importer.receive(.loadRecent)
            }
        }
        if new.isSettingsOpen, !old.isSettingsOpen {
            settings.receive(.appeared)
            settings.icon?.receive(.appeared)
        }
        if !new.isSettingsOpen, old.isSettingsOpen {
            settings.icon?.send(.close)
        }
    }

    /// The detection of the server looks only at a print that runs.
    private func tellWatch(_ isActive: Bool, _ printers: [PrinterSnapshot]) {
        let running = isActive ? printers.filter(\.status.phase.hasPrint) : []
        watch.receive(.prints(Dictionary(uniqueKeysWithValues: running.map {
            ($0.id, $0.status.jobName ?? $0.printer.name)
        })))
    }

    private func asksForRating(_ printers: [PrinterSnapshot]) -> Bool {
        guard var memory = rating else { return false }
        let asks = memory.update(printers, now: clock.now())
        if memory != rating {
            rating = memory
            preferences.saveRating(memory)
        }
        return asks
    }

    private func refresh(_ state: MainState) {
        switch state.section {
        case .printers:
            printers.send(.refresh)
            slots.receive(.changed)
        case .queue: queue.send(.refresh)
        case .history where state.historyPage == .statistics: statistics.send(.refresh)
        case .history: archive.send(.refresh)
        case .filament:
            filament.send(.refresh)
            stock.receive(.load)
            slots.receive(.changed)
        case .models where state.modelsPage == .library: library.send(.refresh)
        case .models where state.modelsPage == .projects: projects.send(.refresh)
        case .models:
            browse.send(.reload)
            importer.receive(.loadRecent)
        }
    }

    private func forward(_ event: ServerEvent) {
        switch event {
        case .queueChanged:
            queue.receive(.changed)
            projects.receive(.changed)
            virtualPrinters.receive(.changed)
        case .libraryChanged:
            library.receive(.changed)
            virtualPrinters.receive(.changed)
        case .archiveChanged:
            queue.receive(.changed)
            archive.receive(.changed)
            projects.receive(.changed)
            statistics.receive(.changed)
        case .inventoryChanged:
            filament.receive(.changed)
            slots.receive(.changed)
            if state.isActive, state.section == .filament {
                stock.receive(.load)
            }
        case .status, .other: break
        }
    }

    override public func close() {
        super.close()
        hub.close()
        printers.close()
        watch.close()
        virtualPrinters.close()
        queue.close()
        printStart.close()
        layers.close()
        library.close()
        upload.close()
        projects.close()
        projectForm.close()
        projectTransfer.close()
        printProject.close()
        archive.close()
        statistics.close()
        filament.close()
        stock.close()
        slots.close()
        scan.close()
        browse.close()
        importer.close()
        settings.close()
        setup.close()
        for camera in cameras.values {
            camera.close()
        }
    }
}
