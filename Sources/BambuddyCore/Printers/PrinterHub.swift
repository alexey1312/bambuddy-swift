import BambuddyAPI
import Foundation
import ReflexKit

/// A printer with its last known status.
public struct PrinterSnapshot: Codable, Equatable, Sendable, Identifiable {
    public var printer: Printer
    public var status: PrinterStatus

    public var id: Int {
        printer.id
    }

    public init(printer: Printer, status: PrinterStatus) {
        self.printer = printer
        self.status = status
    }

    /// Printers that need the user, then printers with a print, then the others.
    public static func comesBefore(_ left: PrinterSnapshot, _ right: PrinterSnapshot) -> Bool {
        func rank(_ snapshot: PrinterSnapshot) -> Int {
            snapshot.status.needsUser ? 0 : snapshot.status.phase.hasPrint ? 1 : 2
        }
        let ranks = (rank(left), rank(right))
        if ranks.0 != ranks.1 {
            return ranks.0 < ranks.1
        }
        let order = left.printer.name.compare(right.printer.name, options: [.caseInsensitive, .numeric])
        return order == .orderedSame ? left.id < right.id : order == .orderedAscending
    }
}

public enum HubAction: Sendable {
    case start, stop, refresh
}

public enum HubMessage: Sendable {
    case loaded([PrinterSnapshot], at: Date)
    case failed(APIError)
    case tick
    case socket(isOpen: Bool)
    case status(printerID: Int, PrinterStatus)
}

public struct HubState: Equatable, Sendable {
    public var printers: [PrinterSnapshot] = []
    public var hasLoaded = false
    public var isRunning = false
    public var isSocketOpen = false
    public var failures = 0
    public var error: APIError?
    public var lastUpdate: Date?

    public var isStale: Bool {
        failures >= 2
    }
}

/// The live data of all printers. It is not a screen: the main model gives its state to the screens.
///
/// A read on a timer keeps the data correct; the WebSocket makes it fast.
final class PrinterHub: ScreenModel<HubState, HubAction, HubMessage> {
    static let intervalWithSocket = 30.0
    static let intervalWithoutSocket = 5.0
    static let longestDelay = 60.0

    /// The messages that are not about the status of a printer.
    var onEvent: (@MainActor (ServerEvent) -> Void)?

    private let client: BambuddyClient
    private let clock: any AppClock

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: HubState())
    }

    override func update(_ state: inout HubState, _ event: Event) -> Effect<HubMessage> {
        switch event {
        case .action(.start):
            guard !state.isRunning else { return .none }
            state.isRunning = true
            return .merge(load(state), listen())
        case .action(.stop):
            state.isRunning = false
            state.isSocketOpen = false
            return .merge(.cancel("load"), .cancel("timer"), .cancel("socket"))
        case .action(.refresh):
            guard state.isRunning else { return .none }
            // The user wants an answer now: do not wait for the next attempt of the socket.
            return state.isSocketOpen ? load(state) : .merge(load(state), listen())
        case .message(.tick):
            return load(state)
        case let .message(.loaded(printers, date)):
            state.printers = printers
            state.hasLoaded = true
            state.failures = 0
            state.error = nil
            state.lastUpdate = date
            return timer(state)
        case let .message(.failed(error)):
            state.failures += 1
            state.error = error
            return timer(state)
        case let .message(.socket(isOpen)):
            guard state.isSocketOpen != isOpen else { return .none }
            state.isSocketOpen = isOpen
            return state.hasLoaded ? timer(state) : .none
        case let .message(.status(id, status)):
            guard let index = state.printers.firstIndex(where: { $0.id == id }) else {
                // A printer that the app does not know: the server has a new one.
                return state.hasLoaded ? load(state) : .none
            }
            var status = status
            // The WebSocket sends no checks. The next read has them.
            status.checks = status.checks ?? state.printers[index].status.checks
            state.printers[index].status = status
            state.lastUpdate = clock.now()
            state.failures = 0
            return .none
        }
    }

    private func timer(_ state: HubState) -> Effect<HubMessage> {
        guard state.isRunning else { return .none }
        let seconds = state.isSocketOpen ? Self.intervalWithSocket : Self.intervalWithoutSocket
        return .run(id: "timer") { [clock] send in
            guard await (try? clock.sleep(seconds)) != nil else { return }
            send(.tick)
        }
    }

    private func load(_ state: HubState) -> Effect<HubMessage> {
        let known = Dictionary(state.printers.map { ($0.id, $0.status) }) { first, _ in first }
        return .run(id: "load") { [client, clock] send in
            switch await attempt({ try await Self.read(client, known: known) }) {
            case let .success(printers): send(.loaded(printers, at: clock.now()))
            case .failure(.cancelled): break
            case let .failure(error): send(.failed(error))
            }
        }
    }

    nonisolated static func read(
        _ client: BambuddyClient, known: [Int: PrinterStatus],
    ) async throws -> [PrinterSnapshot] {
        let printers = try await client.printers().filter(\.isActive)
        let results = await withTaskGroup(of: (Int, Result<PrinterStatus, APIError>).self) { group in
            for printer in printers {
                group.addTask { await (printer.id, attempt { try await client.status(of: printer.id) }) }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        // One printer without an answer keeps its old status. No answer at all is a failure.
        let failures = results.values.compactMap { if case let .failure(error) = $0 { error } else { nil } }
        if let error = failures.first, failures.count == printers.count {
            throw error
        }
        return printers.map { printer in
            let status = try? results[printer.id]?.get()
            return PrinterSnapshot(printer: printer, status: status ?? known[printer.id] ?? PrinterStatus())
        }
    }

    private func listen() -> Effect<HubMessage> {
        .run(id: "socket") { [client, clock, weak self] send in
            var delay = 1.0
            while !Task.isCancelled {
                do {
                    for try await event in try await client.events() {
                        send(.socket(isOpen: true))
                        delay = 1
                        if case let .status(id, status) = event {
                            send(.status(printerID: id, status))
                        } else {
                            self?.onEvent?(event)
                        }
                    }
                } catch {
                    // The timer reads the data while the socket is closed.
                }
                send(.socket(isOpen: false))
                guard await (try? clock.sleep(delay)) != nil else { return }
                delay = min(delay * 2, Self.longestDelay)
            }
        }
    }
}
