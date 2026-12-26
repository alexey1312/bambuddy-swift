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
    case openTour
    /// The camera read the code of an Apple TV.
    case openPairing(PairingOffer)
    case closePairing
}

public enum AppMessage: Sendable {
    case signedIn(SavedSession)
    case signedOut
    case sessionEnded
    case language(Language)
    /// The user gave the server a different name.
    case renamed(String?)
    case tourEnded(startsDemo: Bool)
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
    public var language = Language.system
    /// The tour is above the route.
    public var isTourOpen = false
    /// The Apple TV that waits for the sign-in of this phone.
    public var pairing: PairingOffer?
    /// Counts the sign-ins of the user.
    public var successes = 0
}

/// The root: it decides between the connection screen and the main screen.
public final class AppModel: ScreenModel<AppState, AppAction, AppMessage> {
    public private(set) var connection: ConnectionModel?
    public private(set) var main: MainModel?
    public private(set) var tour: TourModel?
    public private(set) var pairing: PairingModel?
    /// The host sends a new session to the watch here.
    public var onSession: (@MainActor (SavedSession?) -> Void)?
    /// The host shows the printers outside the app. nil after a sign-out.
    public var onPrinters: (@MainActor ([PrinterSnapshot]?) -> Void)?

    private let services: AppServices

    public init(services: AppServices) {
        self.services = services
        super.init(initialState: AppState(language: services.preferences.loadLanguage()))
    }

    override public func update(_ state: inout AppState, _ event: Event) -> Effect<AppMessage> {
        switch event {
        case .action(.start):
            guard state.route == .starting else { return .none }
            let saved = services.store.load()
            if let saved, saved.credential != nil {
                state.route = .main(saved)
            } else {
                state.route = .connection(address: saved?.address.text ?? "", name: saved?.name, sessionEnded: false)
                // A saved address means that the person knows the app.
                state.isTourOpen = saved == nil && !services.preferences.loadTour()
            }
            return deliver(&state)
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
        case let .action(.adopt(session)):
            guard state.route != .main(session) else { return .none }
            keep(session)
            state.route = .main(session)
            state.isTourOpen = false
            return deliver(&state)
        case let .message(.signedIn(session)):
            state.successes += 1
            keep(session)
            state.route = .main(session)
            return deliver(&state)
        case let .message(.language(language)):
            services.preferences.saveLanguage(language)
            state.language = language
        case let .message(.renamed(name)):
            guard case var .main(session) = state.route, !session.isDemo, session.name != name else { return .none }
            session.name = name
            services.store.save(session)
            state.route = .main(session)
        case .message(.signedOut):
            leave(&state, sessionEnded: false)
        case .message(.sessionEnded):
            leave(&state, sessionEnded: true)
        }
        return .none
    }

    private func keep(_ session: SavedSession) {
        services.store.save(session)
        forgetAccount(unless: session.address)
    }

    /// An account belongs to one server.
    private func forgetAccount(unless address: ServerAddress?) {
        guard let account = services.store.loadAccount(), account.address != address else { return }
        services.store.saveAccount(nil)
        if let token = account.token {
            AccountModel.end(BambuddyClient(
                address: account.address, credential: .token(token), transport: services.transport,
            ))
        }
    }

    private func leave(_ state: inout AppState, sessionEnded: Bool) {
        guard case let .main(session) = state.route else { return }
        if !sessionEnded {
            forgetAccount(unless: nil)
        }
        if session.isDemo {
            services.store.save(nil)
            state.route = .connection(address: "", name: nil, sessionEnded: false)
        } else {
            services.store.save(SavedSession(address: session.address, credential: nil, name: session.name))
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
        let asksStop = state.linkAsksStop
        state.shared = nil
        state.file = nil
        state.linkedPrinter = nil
        state.linkAsksStop = false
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
            connection?.close()
            connection = nil
            main?.close()
            main = nil
            switch new.route {
            case .starting:
                break
            case let .connection(address, name, sessionEnded):
                onSession?(nil)
                onPrinters?(nil)
                connection = ConnectionModel(
                    services: services, address: address, name: name, sessionEnded: sessionEnded,
                ) { [weak self] in self?.receive(.signedIn($0)) }
            case let .main(session):
                onSession?(session)
                let main = MainModel(session: session, services: services) { [weak self] message in
                    self?.receive(message)
                }
                self.main = main
                main.settings.onTour = { [weak self, weak main] in
                    main?.send(.closeSettings)
                    self?.send(.openTour)
                }
                main.onPrinters = { [weak self] in self?.onPrinters?($0) }
                if new.isActive {
                    main.receive(.activate)
                }
            }
        } else if old.isActive != new.isActive {
            main?.receive(new.isActive ? .activate : .deactivate)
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
