import BambuddyAPI
import Foundation
import ReflexKit

public enum PrinterListAction: Sendable {
    case refresh
    case openPrinter(Int)
    /// A wide screen shows a printer next to the list before the person selects one.
    case showPrinter(Int)
    case closePrinter
}

public enum PrinterListMessage: Sendable {
    case hub(HubState)
    /// Opens the printer now or after the first read.
    case open(Int, asksStop: Bool)
}

public struct PrinterListState: Codable, Equatable, Sendable {
    public var printers: [PrinterSnapshot] = []
    public var hasLoaded = false
    public var opened: Int?
    /// The app selected the opened printer, not the person. A narrow screen then shows the list.
    public var isPreselected = false
    /// The printer of a link that came before the first read.
    public var requested: Int?
    /// The link also asks about a stop.
    public var requestsStop = false
    public var error: UserError?
    public var isStale = false
    public var isLive = false
    public var lastUpdate: Date?

    /// The printer that the person opened.
    public var chosen: Int? {
        isPreselected ? nil : opened
    }
}

public final class PrinterListModel: ScreenModel<PrinterListState, PrinterListAction, PrinterListMessage> {
    public private(set) var detail: PrinterDetailModel?
    var onRefresh: (@MainActor () -> Void)?
    var onStatus: (@MainActor (Int, PrinterStatus) -> Void)?

    private let client: BambuddyClient
    private let clock: any AppClock

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: PrinterListState())
    }

    override public func update(_ state: inout PrinterListState, _ event: Event) -> Effect<PrinterListMessage> {
        switch event {
        case .action(.refresh):
            return .run { [weak self] _ in self?.onRefresh?() }
        case let .action(.openPrinter(id)):
            guard state.printers.contains(where: { $0.id == id }) else { return .none }
            state.opened = id
            state.isPreselected = false
        case let .action(.showPrinter(id)):
            guard state.opened == nil, state.printers.contains(where: { $0.id == id }) else { return .none }
            state.opened = id
            state.isPreselected = true
        case .action(.closePrinter):
            state.opened = nil
            state.isPreselected = false
        case let .message(.open(id, asksStop)):
            state.requested = id
            state.requestsStop = asksStop
            return openRequested(&state)
        case let .message(.hub(hub)):
            state.printers = hub.printers.sorted(by: PrinterSnapshot.comesBefore)
            state.hasLoaded = hub.hasLoaded
            state.isStale = hub.isStale
            state.isLive = hub.isSocketOpen
            state.lastUpdate = hub.lastUpdate
            state.error = hub.hasLoaded && !hub.isStale ? nil : hub.error.map(UserError.init)
            if let opened = state.opened, !state.printers.contains(where: { $0.id == opened }) {
                state.opened = nil
                state.isPreselected = false
            }
            return openRequested(&state)
        }
        return .none
    }

    private func openRequested(_ state: inout PrinterListState) -> Effect<PrinterListMessage> {
        guard state.hasLoaded, let id = state.requested else { return .none }
        let asksStop = state.requestsStop
        state.requested = nil
        state.requestsStop = false
        guard state.printers.contains(where: { $0.id == id }) else { return .none }
        state.opened = id
        state.isPreselected = false
        guard asksStop else { return .none }
        // The printer has its model only after this change. It ignores the question when no print runs.
        return .run { [weak self] _ in self?.detail?.send(.requestStop) }
    }

    override public func stateDidChange(from old: PrinterListState, to new: PrinterListState) {
        if old.opened != new.opened {
            detail?.close()
            detail = nil
            if let snapshot = new.printers.first(where: { $0.id == new.opened }) {
                detail = PrinterDetailModel(snapshot: snapshot, client: client, clock: clock) { [weak self] status in
                    self?.onStatus?(snapshot.id, status)
                }
                detail?.care.send(.refresh)
                detail?.firmware.send(.refresh)
            }
        } else if let detail, let snapshot = new.printers.first(where: { $0.id == new.opened }) {
            detail.receive(.snapshot(snapshot))
        }
    }

    override public func close() {
        super.close()
        detail?.close()
    }
}
