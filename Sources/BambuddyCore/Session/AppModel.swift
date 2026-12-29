import BambuddyAPI
import ReflexKit

public enum AppAction: Sendable {
    case start
    case enterForeground
    case enterBackground
    /// A session from a different device of the user, for example from the iPhone to the watch.
    case adopt(SavedSession)
    /// A person shares a text or a link with the app.
    case openShared(String)
    /// A person opens a file of the device with the app.
    case openFile(PickedFile)
    /// A tap on a widget, an activity or a message.
    case openPrinter(Int)
    /// The button "Stop" of a message: the printer opens with its question.
    case askStop(Int)
    /// The menu of the icon, the search of the phone or Siri.
    case openPlace(AppPlace)
    case openTour
    /// The camera read the code of an Apple TV.
    case openPairing(PairingOffer)
    case closePairing
    /// A server of the list, by its address.
    case openServer(String)
    /// The connection screen for one more server. The open one stays in use until the sign-in.
    case addServer
    case removeServer(String)
}

public enum AppMessage: Sendable {
    case signedIn(SavedSession)
    case signedOut
    case sessionEnded
    case language(Language)
    case menuBar(Bool)
    /// The user gave the server a different name.
    case renamed(String?)
    case tourEnded(startsDemo: Bool)
    case server(AppAction)
}

public struct AppState: Equatable, Sendable {
    public enum Route: Equatable, Sendable {
        case starting
        case connection(address: String, name: String?, sessionEnded: Bool)
        case main(SavedSession)
    }

    public var route: Route = .starting
    public var isActive = true
    /// The shared text waits for a connection to a server.
    public var shared: String?
    /// The file waits for a connection too.
    public var file: PickedFile?
    /// The printer of a link waits for a connection too.
    public var linkedPrinter: Int?
    /// The link also asks about a stop.
    public var linkAsksStop = false
    /// The place waits for a connection too.
    public var place: AppPlace?
    /// The place that the main screen got last.
    var openedPlace: AppPlace?
    public var language = Language.system
    /// The Mac shows the app in the menu bar.
    public var hasMenuBar = false
    /// The tour is above the route.
    public var isTourOpen = false
    /// The Apple TV that waits for the sign-in of this phone.
    public var pairing: PairingOffer?
    /// Counts the sign-ins of the user.
    public var successes = 0
    public var servers: [ServerEntry] = []
    /// The connection screen is for one more server, so the widgets and the watch keep the open one.
    public var isAdding = false
}

/// The root: it decides between the connection screen and the main screen.
public final class AppModel: ScreenModel<AppState, AppAction, AppMessage> {
    public private(set) var connection: ConnectionModel?
    public private(set) var main: MainModel?
    public private(set) var tour: TourModel?
    public private(set) var pairing: PairingModel?
    /// The host sends a new session to the watch here.
    public var onSession: (@MainActor (SavedSession?) -> Void)?
    /// The server of the printers that the host shows. It stays while a person adds one more server.
    private var shownServer: ServerAddress?
    /// The host shows the printers outside the app. nil after a sign-out.
    public var onPrinters: (@MainActor ([PrinterSnapshot]?) -> Void)?

    private let services: AppServices
    private let book: ServerBook

    public init(services: AppServices) {
        self.services = services
        book = ServerBook(services: services)
        super.init(initialState: AppState(language: services.preferences.loadLanguage()))
    }

    override public func update(_ state: inout AppState, _ event: Event) -> Effect<AppMessage> {
        switch event {
        case .action(.start): return start(&state)
        case .action(.enterForeground):
            state.isActive = true
        case .action(.enterBackground):
            state.isActive = false
        case .action(.openTour):
            state.isTourOpen = true
        case let .action(.openPairing(offer)):
            guard services.pairingSender != nil else { return .none }
            state.pairing = offer
            // Two panels at the same time are not possible.
            return .run { [weak self] _ in self?.main?.send(.closeSettings) }
        case .action(.closePairing):
            state.pairing = nil
        case let .message(.tourEnded(startsDemo)):
            guard state.isTourOpen else { return .none }
            state.isTourOpen = false
            services.preferences.saveTour()
            guard startsDemo else { return .none }
            return .run { [weak self] _ in self?.connection?.send(.startDemo) }
        case let .action(.openShared(text)): return deliver(&state) { $0.shared = text }
        case let .action(.openFile(file)): return deliver(&state) { $0.file = file }
        case let .action(.openPrinter(id)): return link(&state, id, asksStop: false)
        case let .action(.askStop(id)): return link(&state, id, asksStop: true)
        case let .action(.openPlace(place)): return deliver(&state) { $0.place = place }
        case let .action(.adopt(session)):
            guard state.route != .main(session) else { return .none }
            // The list belongs to the device that sent the session.
            book.use(session)
            state.route = .main(session)
            state.isAdding = false
            state.isTourOpen = false
            return deliver(&state)
        case let .message(.signedIn(session)):
            state.successes += 1
            book.note(session)
            enter(&state, session)
            return deliver(&state)
        case .action(.openServer), .action(.addServer), .action(.removeServer): return changeServer(&state, event)
        case let .message(.server(action)): return .run { [weak self] _ in self?.send(action) }
        case let .message(.language(language)):
            services.preferences.saveLanguage(language)
            state.language = language
        case let .message(.menuBar(isOn)):
            services.preferences.saveMenuBar(isOn)
            state.hasMenuBar = isOn
        case let .message(.renamed(name)):
            guard case var .main(session) = state.route, !session.isDemo, session.name != name else { return .none }
            session.name = name
            services.store.save(session)
            book.note(session)
            state.servers = book.entries
            state.route = .main(session)
        case .message(.signedOut):
            leave(&state, sessionEnded: false)
        case .message(.sessionEnded):
            leave(&state, sessionEnded: true)
        }
        return .none
    }

    private func start(_ state: inout AppState) -> Effect<AppMessage> {
        guard state.route == .starting else { return .none }
        let saved = services.store.load()
        if saved?.credential != nil {
            book.adoptFirst(saved)
        }
        state.servers = book.entries
        state.hasMenuBar = services.hasMenuBar && services.preferences.loadMenuBar()
        if let saved, saved.credential != nil {
            state.route = .main(saved)
        } else {
            state.route = .connection(address: saved?.address.text ?? "", name: saved?.name, sessionEnded: false)
            // A saved address means that the person knows the app.
            state.isTourOpen = saved == nil && !services.preferences.loadTour()
        }
        return deliver(&state)
    }

    private func changeServer(_ state: inout AppState, _ event: Event) -> Effect<AppMessage> {
        switch event {
        case let .action(.openServer(address)): return open(&state, address)
        case .action(.addServer):
            guard case .main = state.route else { return .none }
            state.isAdding = true
            state.route = .connection(address: "", name: nil, sessionEnded: false)
        case let .action(.removeServer(address)):
            if case let .main(open) = state.route, open.address.text == address { return .none }
            book.remove(address)
            state.servers = book.entries
        default: break
        }
        return .none
    }

    private func enter(_ state: inout AppState, _ session: SavedSession) {
        let old = services.preferences.loadPush().flatMap { book.session($0.server) }
        book.use(session)
        state.servers = book.entries
        state.isAdding = false
        state.route = .main(session)
        moveMessages(from: old, to: session)
    }

    private func open(_ state: inout AppState, _ address: String) -> Effect<AppMessage> {
        guard let session = book.session(address) else { return .none }
        if case let .main(open) = state.route, open.address == session.address { return .none }
        guard session.credential != nil else {
            state.isAdding = true
            state.route = .connection(address: address, name: session.name, sessionEnded: true)
            return .none
        }
        enter(&state, session)
        return deliver(&state)
    }

    /// Bambuddy sends the messages, so the new server needs the address of the push service.
    private func moveMessages(from old: SavedSession?, to session: SavedSession) {
        guard !session.isDemo, let instant = InstantMessages(services),
              let registration = instant.release(unless: session.address)
        else { return }
        let services = services
        Task { [weak self] in
            await instant.end(registration, old.map { services.client(for: $0) })
            guard services.preferences.loadMessages() else { return }
            let result = await attempt {
                try await instant.enable(services.client(for: session), sendsTest: false)
                return true
            }
            self?.main?.settings.receive(.instant(result))
        }
    }

    private func leave(_ state: inout AppState, sessionEnded: Bool) {
        guard case let .main(session) = state.route else { return }
        if session.isDemo {
            services.store.save(nil)
            state.route = .connection(address: "", name: nil, sessionEnded: false)
        } else {
            let ended = SavedSession(address: session.address, credential: nil, name: session.name)
            services.store.save(ended)
            if sessionEnded {
                book.note(ended)
                // The person did not see the place yet. The number of a model can be a different model later.
                if main?.hub.state.hasLoaded == false, let place = state.openedPlace, !place.isItem {
                    state.place = place
                }
            } else {
                book.forgetOpen(session.address)
            }
            state.servers = book.entries
            state.route = .connection(
                address: session.address.text, name: session.name, sessionEnded: sessionEnded,
            )
        }
    }

    /// Gives the shared text or the linked printer to the main screen when there is one.
    private func deliver(
        _ state: inout AppState, _ change: (inout AppState) -> Void = { _ in },
    ) -> Effect<AppMessage> {
        change(&state)
        guard case .main = state.route else { return .none }
        let (text, printer, file) = (state.shared, state.linkedPrinter, state.file)
        let (asksStop, place) = (state.linkAsksStop, state.place)
        state.shared = nil
        state.file = nil
        state.linkedPrinter = nil
        state.linkAsksStop = false
        state.place = nil
        state.openedPlace = place
        return .run { [weak self] _ in
            if let text {
                self?.main?.receive(.shared(text))
            }
            if let file {
                self?.main?.receive(.openFile(file))
            }
            if let printer {
                self?.main?.receive(.openPrinter(printer, asksStop: asksStop))
            }
            if let place {
                self?.main?.receive(.openPlace(place))
            }
        }
    }

    private func link(_ state: inout AppState, _ printer: Int, asksStop: Bool) -> Effect<AppMessage> {
        deliver(&state) {
            $0.linkedPrinter = printer
            $0.linkAsksStop = asksStop
        }
    }

    private func openPairing(_ state: AppState) {
        pairing?.close()
        pairing = nil
        guard let offer = state.pairing, let sender = services.pairingSender else { return }
        var session: SavedSession?
        if case let .main(current) = state.route, !current.isDemo {
            session = current
        }
        pairing = PairingModel(offer: offer, session: session, sender: sender) { [weak self] in
            self?.send(.closePairing)
        }
    }

    override public func stateDidChange(from old: AppState, to new: AppState) {
        if old.isTourOpen != new.isTourOpen {
            tour?.close()
            tour = nil
            if new.isTourOpen {
                let isFirst = if case .connection = new.route { true } else { false }
                tour = TourModel(
                    isFirst: isFirst,
                    hasOutside: services.notifier != nil && services.hasActivities,
                ) { [weak self] end in
                    self?.receive(.tourEnded(startsDemo: end == .demo))
                }
            }
        }
        if old.servers != new.servers {
            main?.receive(.servers(new.servers))
        }
        if old.pairing != new.pairing {
            openPairing(new)
        }
        if case let .main(before) = old.route, case let .main(now) = new.route, before != now,
           before.isSameConnection(as: now)
        {
            // A new name does not end the connection.
            onSession?(now)
            main?.receive(.renamed(now))
        } else if old.route != new.route {
            follow(from: old, to: new)
        } else if old.isActive != new.isActive {
            main?.receive(new.isActive ? .activate : .deactivate)
        }
    }

    /// The models of the old route end, and the new route gets its own.
    private func follow(from old: AppState, to new: AppState) {
        connection?.close()
        connection = nil
        main?.close()
        main = nil
        switch new.route {
        case .starting:
            break
        case let .connection(address, name, sessionEnded):
            if !new.isAdding {
                onSession?(nil)
                onPrinters?(nil)
                shownServer = nil
            }
            connection = ConnectionModel(
                services: services, address: address, name: name, sessionEnded: sessionEnded,
                servers: new.servers.filter(\.hasSession),
            ) { [weak self] in self?.receive(.signedIn($0)) }
            connection?.onOpen = { [weak self] in self?.send(.openServer($0)) }
        case let .main(session):
            if let shownServer, shownServer != session.address {
                // The same number is a different printer now.
                onPrinters?(nil)
            }
            shownServer = session.address
            onSession?(session)
            let main = MainModel(session: session, services: services) { [weak self] message in
                self?.receive(message)
            }
            self.main = main
            main.receive(.servers(new.servers))
            main.settings.onTour = { [weak self, weak main] in
                main?.send(.closeSettings)
                self?.send(.openTour)
            }
            main.onPrinters = { [weak self] in self?.onPrinters?($0) }
            if new.isActive {
                main.receive(.activate)
            }
        }
    }

    override public func close() {
        super.close()
        connection?.close()
        main?.close()
        tour?.close()
        pairing?.close()
    }
}
