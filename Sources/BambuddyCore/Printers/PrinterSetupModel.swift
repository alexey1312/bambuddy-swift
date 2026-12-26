import BambuddyAPI
import Foundation
import ReflexKit

/// Adds a printer to the server: search, form, check, creation.
public final class PrinterSetupModel: ScreenModel<PrinterSetupState, PrinterSetupAction, PrinterSetupMessage> {
    public static let listeningSeconds = 10
    /// The longest check of the server.
    public static let checkSeconds = 20
    static let codeLifetime = 300.0
    private static let searching = "search"
    private static let work = "work"
    private static let seconds = "seconds"

    /// The sign-in next to the API key.
    public let account: AccountModel
    private let client: BambuddyClient
    public var serverName: String {
        client.address.displayName
    }

    private let clock: any AppClock
    private let openPage: OpenURL
    /// The client with the right: the one of the app, or the one of the account.
    private var worker: BambuddyClient
    private var usesAccount = false
    var onAdded: (@MainActor () -> Void)?
    var onFinish: (@MainActor (Int) -> Void)?

    init(client: BambuddyClient, account: AccountModel, clock: any AppClock, open: @escaping OpenURL) {
        self.client = client
        self.account = account
        self.clock = clock
        openPage = open
        worker = client
        super.init(initialState: PrinterSetupState(isExposed: client.address.isExposed))
        account.onAnswer = { [weak self] answer in
            let event: AccountEvent = switch answer {
            case let .ready(client, rights): .ready(client, rights)
            case .signIn: .signIn
            case .noRight: .noRight
            case .refused, .cancelled: .stopped
            case let .failed(error): .failed(error)
            }
            self?.receive(.account(event))
        }
    }

    override public func update(_ state: inout PrinterSetupState, _ event: Event) -> Effect<PrinterSetupMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    // MARK: Actions

    private func act(_ state: inout PrinterSetupState, _ action: PrinterSetupAction) -> Effect<PrinterSetupMessage> {
        switch action {
        case .open where !state.isOpen, .retry where [.preparing, .noRight].contains(state.step): return prepare(&state)
        case .open, .retry: break
        case .close where state.isOpen: return close(&state)
        case .close: break
        case let .setSubnet(text):
            state.subnet = text
            state.isSubnetWrong = false
        case .search: return search(&state)
        case .stopSearch: return stopSearch(&state)
        case let .select(id):
            guard state.step == .search, let printer = state.found.first(where: { $0.id == id }), !printer.isAdded
            else { return .none }
            clearForm(&state)
            state.name = printer.hasName ? printer.name : ""
            state.address = printer.address
            state.serial = printer.serial ?? ""
            state.model = printer.model
            state.showsDetails = state.name.isEmpty || state.serial.isEmpty
            state.step = .form
            return stopSearch(&state)
        case .enterByHand:
            guard state.step == .search else { return .none }
            clearForm(&state)
            state.step = .form
            return stopSearch(&state)
        case let .setName(text): edit(&state) { $0.name = text }
        case let .setAddress(text): edit(&state) { $0.address = text }
        case let .setSerial(text): edit(&state) { $0.serial = text }
        case let .setCode(text): edit(&state) { $0.code = Secret(text) }
        case .editDetails: edit(&state) { $0.showsDetails = true }
        case .submit: return submit(&state)
        case .stopCheck:
            guard state.isBusy, !state.isCreating else { return .none }
            state.isBusy = false
            // This check did not ask for a printer. An earlier lost answer stays.
            state.uncertainSerial = state.lostSerial
            return .merge(.cancel(Self.work), .cancel(Self.seconds))
        case .back:
            guard state.canGoBack else { return .none }
            guard state.page == .form else {
                state.problem = nil
                return .none
            }
            clearForm(&state)
            state.step = .search
        case .openServerPage:
            guard let page = URL(string: client.address.text) else { return .none }
            return .run { [openPage] _ in openPage(page) }
        case .finish:
            guard state.step == .added || state.problem == .sameSerial else { return .none }
            let printer = state.added
            return .merge(close(&state), .run { [weak self] _ in
                if let printer { self?.onFinish?(printer) }
            })
        }
        return .none
    }

    private func edit(_ state: inout PrinterSetupState, _ change: (inout PrinterSetupState) -> Void) {
        guard state.step == .form, !state.isBusy else { return }
        let old = state
        change(&state)
        // A field that gets the focus can send its value again. This is no change.
        guard state != old || state.page == .problem else { return }
        state.problem = nil
        state.error = nil
    }

    private func clearForm(_ state: inout PrinterSetupState) {
        state.name = ""
        state.address = ""
        state.serial = ""
        state.code = Secret()
        state.model = nil
        state.showsDetails = true
        state.problem = nil
        state.error = nil
    }

    private func close(_ state: inout PrinterSetupState) -> Effect<PrinterSetupMessage> {
        let stop = stopSearch(&state)
        state = PrinterSetupState(isExposed: state.isExposed)
        worker = client
        usesAccount = false
        return .merge(
            stop,
            .cancel(Self.work),
            .cancel(Self.seconds),
            .cancel("code"),
            .run { [account] _ in account.receive(.release) },
        )
    }

    // MARK: Rights

    private func prepare(_ state: inout PrinterSetupState) -> Effect<PrinterSetupMessage> {
        state.step = .preparing
        state.error = nil
        return .run(id: Self.work) { [client] send in
            await send(.rights(attempt { try await client.rights() }))
        }
    }

    private func handle(
        _ state: inout PrinterSetupState, _ message: PrinterSetupMessage,
    ) -> Effect<PrinterSetupMessage> {
        guard state.isOpen else { return .none }
        switch message {
        case let .rights(.success(rights)):
            if rights.allows(.createPrinter) {
                return start(&state, client, rights)
            }
            return needAccount(&state)
        case let .rights(.failure(error)), let .account(.failed(error)):
            state.error = UserError(error)
        case let .account(.ready(client, rights)):
            usesAccount = true
            return start(&state, client, rights)
        case .account(.signIn): state.step = .signIn
        case .account(.noRight): state.step = .noRight
        case .account(.stopped): return close(&state)
        case let .place(result): return open(&state, result)
        case let .progress(progress): state.progress = progress
        case let .found(printers): state.found = printers
        case let .searchEnded(error):
            guard state.isSearching else { return .none }
            state.isSearching = false
            state.hasSearched = error == nil
            if let error { return fail(&state, error) }
            return .cancel(Self.searching)
        case let .second(second): state.seconds = second
        case .creating: state.isCreating = true
        case let .result(result): return finish(&state, result)
        case let .setActive(isActive): return setActive(&state, isActive)
        case .forgetCode: forgetCode(&state)
        }
        return .none
    }

    /// An account without the right cannot get it here. An API key can have an account next to it.
    private func needAccount(_ state: inout PrinterSetupState) -> Effect<PrinterSetupMessage> {
        guard case .apiKey = client.credential else {
            state.step = .noRight
            return .none
        }
        return .run { [account] _ in account.receive(.request(.createPrinter)) }
    }

    private func start(
        _ state: inout PrinterSetupState, _ client: BambuddyClient, _ rights: AccountRights,
    ) -> Effect<PrinterSetupMessage> {
        worker = client
        state.error = nil
        if state.returnsToForm {
            state.returnsToForm = false
            state.step = .form
            return .none
        }
        guard rights.allows(.findPrinters) else {
            state.step = .form
            return .none
        }
        state.step = .preparing
        return .run(id: Self.work) { send in
            await send(.place(attempt { try await client.searchPlace() }))
        }
    }

    /// The server ended the session or took the right back during the work.
    private func fail(_ state: inout PrinterSetupState, _ error: APIError) -> Effect<PrinterSetupMessage> {
        switch error {
        case .unauthorized where usesAccount:
            state.returnsToForm = state.step == .form
            return .run { [account] _ in account.receive(.expired) }
        case .forbidden:
            state.returnsToForm = false
            state.code = Secret()
            return usesAccount ? .run { [weak self] _ in self?.receive(.account(.noRight)) } : needAccount(&state)
        default:
            // The text of the server can repeat the values of the form, and one of them is the code.
            state.error = UserError(UserError(error).kind)
            return .none
        }
    }

    // MARK: Search

    private func open(
        _ state: inout PrinterSetupState, _ result: Result<SearchPlace, APIError>,
    ) -> Effect<PrinterSetupMessage> {
        switch result {
        case let .success(place):
            state.canSearch = true
            state.isContainer = place.isContainer
            state.step = .search
            guard place.isContainer else { return search(&state) }
            state.subnet = Subnet.suggestion(for: client.address, networks: place.networks)?.text ?? ""
            return .none
        // The form also works without a search.
        case .failure(.forbidden), .failure(.rejected), .failure(.badAnswer):
            state.step = .form
            return .none
        case let .failure(error): return fail(&state, error)
        }
    }

    private func search(_ state: inout PrinterSetupState) -> Effect<PrinterSetupMessage> {
        guard state.step == .search, !state.isSearching else { return .none }
        let subnet = Subnet(state.subnet)
        guard !state.isContainer || subnet != nil else {
            state.isSubnetWrong = true
            return .none
        }
        state.isSubnetWrong = false
        state.isSearching = true
        state.hasSearched = false
        state.progress = nil
        state.seconds = 0
        state.found = []
        state.error = nil
        let isContainer = state.isContainer
        return .run(id: Self.searching) { [worker, clock] send in
            do {
                let printers = try await worker.knownPrinters()
                let known = Set(printers.compactMap(\.address))
                @MainActor func read() async throws {
                    let printers = try await worker.foundPrinters().map { printer in
                        var printer = printer
                        printer.isAdded = known.contains(printer.address)
                        return printer
                    }
                    // The order of the server stays, so a new row does not move the row below the finger.
                    send(.found(printers.filter { !$0.isAdded } + printers.filter(\.isAdded)))
                }
                if let subnet, isContainer {
                    try await worker.startScan(subnet)
                    try await Self.watchScan(worker, clock, send, read)
                } else {
                    try await worker.startListening(seconds: Self.listeningSeconds)
                    for second in 0 ... Self.listeningSeconds {
                        try await clock.sleep(1)
                        send(.second(min(second + 1, Self.listeningSeconds)))
                        try await read()
                    }
                }
                send(.searchEnded(nil))
            } catch {
                send(.searchEnded(APIError(error)))
            }
        }
    }

    /// The server answers before the scan starts, so a scan that does not run is not always at its end.
    private static func watchScan(
        _ worker: BambuddyClient, _ clock: any AppClock, _ send: @escaping Effect<PrinterSetupMessage>.Send,
        _ read: @MainActor () async throws -> Void,
    ) async throws {
        var hasStarted = false
        for turn in 0 ..< 200 {
            try await clock.sleep(1)
            let progress = try await worker.scanProgress()
            hasStarted = hasStarted || progress.isRunning
            if hasStarted {
                send(.progress(progress))
                try await read()
            }
            if !progress.isRunning, hasStarted || turn >= 3 {
                return try await read()
            }
        }
    }

    private func stopSearch(_ state: inout PrinterSetupState) -> Effect<PrinterSetupMessage> {
        guard state.isSearching else { return .none }
        state.isSearching = false
        let isScan = state.isContainer
        return .merge(.cancel(Self.searching), .run { [worker] _ in
            // The screen can close now, and the server must still get this request.
            Task.detached { try? await worker.stopSearch(isScan: isScan) }
        })
    }

    // MARK: Creation

    private func submit(_ state: inout PrinterSetupState) -> Effect<PrinterSetupMessage> {
        guard state.canSubmit else { return .none }
        state.problem = nil
        state.error = nil
        let address = state.address.trimmed
        guard Self.isHost(address) else {
            state.problem = .address
            state.showsDetails = true
            return .none
        }
        state.isBusy = true
        state.isCreating = false
        state.seconds = 0
        let printer = NewPrinter(
            name: state.name.trimmed, address: address, serial: state.serial.trimmed.uppercased(),
            code: Secret(state.code.value.trimmed), model: state.model,
        )
        let isUncertain = state.uncertainSerial == printer.serial
        state.lostSerial = state.uncertainSerial
        state.uncertainSerial = printer.serial
        return .merge(.run(id: Self.work) { [worker] send in
            await send(.result(Self.add(printer, worker, isUncertain: isUncertain) { send(.creating) }))
        }, .run(id: Self.seconds) { [clock] send in
            for second in 1 ... Self.checkSeconds {
                guard await (try? clock.sleep(1)) != nil else { return }
                send(.second(second))
            }
        })
    }

    private func finish(_ state: inout PrinterSetupState, _ result: PrinterSetupResult) -> Effect<PrinterSetupMessage> {
        state.isBusy = false
        state.isCreating = false
        if case .problem(.uncertain) = result {} else {
            state.uncertainSerial = nil
        }
        switch result {
        case let .added(id, warnings):
            state.code = Secret()
            state.added = id
            state.warnings = warnings
            state.step = .added
            return .merge(.cancel(Self.seconds), .run { [weak self] _ in self?.onAdded?() })
        case let .known(id):
            state.added = id
            state.problem = .sameSerial
        case let .problem(problem):
            state.problem = problem
            if problem == .wrongCode {
                state.code = Secret()
            }
            state.showsDetails = state.showsDetails || problem == .refused
        case let .failed(error): return .merge(.cancel(Self.seconds), fail(&state, error))
        }
        return .cancel(Self.seconds)
    }

    // MARK: Code

    /// The app forgets the code when it is in the background for five minutes. A system can stop the timer there.
    private func setActive(_ state: inout PrinterSetupState, _ isActive: Bool) -> Effect<PrinterSetupMessage> {
        guard isActive else {
            state.leftAt = clock.now()
            return .run(id: "code") { [clock] send in
                guard await (try? clock.sleep(Self.codeLifetime)) != nil else { return }
                send(.forgetCode)
            }
        }
        if let leftAt = state.leftAt, clock.now().timeIntervalSince(leftAt) >= Self.codeLifetime {
            forgetCode(&state)
        }
        state.leftAt = nil
        return .cancel("code")
    }

    /// A page of a problem can only check again with a code, so the form comes back.
    private func forgetCode(_ state: inout PrinterSetupState) {
        state.code = Secret()
        if state.page == .problem {
            state.problem = nil
        }
    }

    override public func close() {
        super.close()
        account.close()
    }
}
