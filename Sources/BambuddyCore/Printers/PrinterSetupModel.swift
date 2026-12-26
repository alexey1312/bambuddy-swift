import BambuddyAPI
import Foundation
import ReflexKit

/// Adds a printer to the server: search, form, check, creation.
public final class PrinterSetupModel: ScreenModel<PrinterSetupState, PrinterSetupAction, PrinterSetupMessage> {
    static let listeningSeconds = 10
    static let codeLifetime = 300.0
    private static let searching = "search"
    private static let work = "work"

    /// The sign-in next to the API key.
    public let account: AccountModel
    private let client: BambuddyClient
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
        case .open where !state.isOpen, .retry where state.step == .preparing: return prepare(&state)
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
            state.name = printer.name
            state.address = printer.address
            state.serial = printer.serial ?? ""
            state.model = printer.model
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
        case .submit: return submit(&state)
        case .back:
            guard state.step == .form, state.canSearch, !state.isBusy else { return .none }
            clearForm(&state)
            state.step = .search
        case .openServerPage:
            guard let page = URL(string: client.address.text) else { return .none }
            return .run { [openPage] _ in openPage(page) }
        case .finish:
            guard state.step == .added else { return .none }
            let printer = state.added
            return .merge(close(&state), .run { [weak self] _ in
                if let printer { self?.onFinish?(printer) }
            })
        }
        return .none
    }

    private func edit(_ state: inout PrinterSetupState, _ change: (inout PrinterSetupState) -> Void) {
        guard state.step == .form, !state.isBusy else { return }
        change(&state)
        state.problem = nil
        state.error = nil
    }

    private func clearForm(_ state: inout PrinterSetupState) {
        state.name = ""
        state.address = ""
        state.serial = ""
        state.code = Secret()
        state.model = nil
        state.problem = nil
        state.error = nil
    }

    private func close(_ state: inout PrinterSetupState) -> Effect<PrinterSetupMessage> {
        let stop = stopSearch(&state)
        state = PrinterSetupState(isExposed: state.isExposed)
        worker = client
        usesAccount = false
        return .merge(stop, .cancel(Self.work), .cancel("code"), .run { [account] _ in account.receive(.release) })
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
        case let .result(result): return finish(&state, result)
        case let .setActive(isActive): return setActive(&state, isActive)
        case .forgetCode: state.code = Secret()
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
                    send(.found(printers.sorted { ($0.isAdded ? 1 : 0, $0.name) < ($1.isAdded ? 1 : 0, $1.name) }))
                }
                if let subnet, isContainer {
                    try await worker.startScan(subnet)
                    try await Self.watchScan(worker, clock, send, read)
                } else {
                    try await worker.startListening(seconds: Self.listeningSeconds)
                    for _ in 0 ... Self.listeningSeconds {
                        try await clock.sleep(1)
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
            return .none
        }
        state.isBusy = true
        let printer = NewPrinter(
            name: state.name.trimmed, address: address, serial: state.serial.trimmed.uppercased(),
            code: Secret(state.code.value.trimmed), model: state.model,
        )
        let isUncertain = state.uncertainSerial == printer.serial
        state.uncertainSerial = printer.serial
        return .run(id: Self.work) { [worker] send in
            await send(.result(Self.add(printer, worker, isUncertain: isUncertain)))
        }
    }

    private static func isHost(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let isName = parts.allSatisfy { part in
            !part.isEmpty && part.first != "-" && part.last != "-"
                && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
        // A text with digits only must be a complete address.
        let isNumber = text.allSatisfy { $0.isNumber || $0 == "." }
        return isName && (!isNumber || parts.count == 4 && parts.allSatisfy { UInt8($0) != nil })
    }

    private static func add(
        _ printer: NewPrinter, _ worker: BambuddyClient, isUncertain: Bool,
    ) async -> PrinterSetupResult {
        do {
            if let known = try await find(printer, worker) {
                return isUncertain ? .added(id: known.id, warnings: []) : .problem(.sameSerial)
            }
            let check = try await worker.check(printer)
            switch check.problem {
            case .noAnswer: return .problem(.noAnswer)
            case .wrongCode: return .problem(.wrongCode)
            case .unclear: return .problem(.unclear)
            case nil: return await create(printer, worker, check.warnings)
            }
        } catch APIError.rejected(400 ..< 500, _) {
            return .problem(.refused)
        } catch {
            return .failed(APIError(error))
        }
    }

    private static func create(
        _ printer: NewPrinter, _ worker: BambuddyClient, _ warnings: [PrinterCheck.Warning],
    ) async -> PrinterSetupResult {
        do {
            return try await .added(id: worker.create(printer), warnings: warnings)
        } catch APIError.rejected(400, _) {
            // A second person can add the same printer at the same time.
            return await (try? find(printer, worker)) == nil ? .problem(.unclear) : .problem(.sameSerial)
        } catch APIError.rejected(401 ..< 500, _) {
            return .problem(.refused)
        } catch APIError.unauthorized {
            return .failed(.unauthorized)
        } catch APIError.forbidden {
            return .failed(.forbidden)
        } catch {
            // The answer is lost, so only the list of the server tells if the printer is there.
            do {
                return try await find(printer, worker).map { .added(id: $0.id, warnings: warnings) }
                    ?? .problem(.uncertain)
            } catch {
                return .problem(.uncertain)
            }
        }
    }

    private static func find(_ printer: NewPrinter, _ worker: BambuddyClient) async throws -> KnownPrinter? {
        try await worker.knownPrinters().first { $0.serial == printer.serial }
    }

    private func finish(_ state: inout PrinterSetupState, _ result: PrinterSetupResult) -> Effect<PrinterSetupMessage> {
        state.isBusy = false
        if case .problem(.uncertain) = result {} else {
            state.uncertainSerial = nil
        }
        switch result {
        case let .added(id, warnings):
            state.code = Secret()
            state.added = id
            state.warnings = warnings
            state.step = .added
            return .run { [weak self] _ in self?.onAdded?() }
        case let .problem(problem): state.problem = problem
        case let .failed(error): return fail(&state, error)
        }
        return .none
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
            state.code = Secret()
        }
        state.leftAt = nil
        return .cancel("code")
    }

    override public func close() {
        super.close()
        account.close()
    }
}
