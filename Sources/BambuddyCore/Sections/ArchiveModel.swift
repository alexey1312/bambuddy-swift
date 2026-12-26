import BambuddyAPI
import Foundation
import ReflexKit

public enum ArchiveAction: Sendable {
    case refresh
    case loadMore
    case search(String)
    /// Removes one part of the search that the app understood.
    case removeCondition(SearchCondition)
    case setFavorite(id: Int, Bool)
    case openPrint(Int)
    /// A wide screen shows a print next to the list before the person selects one.
    case showPrint(Int)
    case closePrint
    case requestPrintAgain
    case selectPrinter(Int)
    case confirmPrintAgain
    case cancelPrintAgain
    case openTimelapse, closeTimelapse
    case dismissError
}

public enum ArchiveMessage: Sendable {
    case setVisible(Bool)
    case changed
    case printers([Printer])
    case page(Result<[ArchivedPrint], APIError>, offset: Int)
    /// The prints that fit the filter, and the number of prints that the app looked at.
    case found(Result<[ArchivedPrint], APIError>, scanned: Int)
    /// The language model understood this text.
    case understood(String, SearchFilter)
    case favorite(id: Int, previous: Bool, Result<ArchivedPrint, APIError>)
    case sent(printer: String, APIError?)
    case timelapse(print: Int, Result<URL, APIError>)
    case currency(String)
    /// A different section opens this print.
    case show(ArchivedPrint)
    case project(print: Int, Project?)
}

/// The dialog for a new print of an old one.
public struct PrintAgain: Codable, Equatable, Sendable {
    public var printID: Int
    public var printerID: Int?
    public var isSending = false
}

public struct ArchiveState: Codable, Equatable, Sendable {
    public static let pageSize = 30
    public static let searchSize = 50
    public static let shortestQuery = 2
    /// The server cannot filter by color or time, so the app looks at the newest prints itself.
    public static let scanPage = 100
    public static let scanLimit = 1000

    public var prints: [ArchivedPrint] = []
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    public var printers: [Printer] = []
    public var query = ""
    /// What the app understood in the text; nil when the server searches for the text.
    public var filter: SearchFilter?
    /// There are more prints than the app looked at.
    public var isPartial = false
    public var hasLoaded = false
    public var isLoading = false
    public var hasMore = false
    public var isVisible = false
    public var opened: Int?
    /// The app selected the opened print, not the person. A narrow screen then shows the list.
    public var isPreselected = false
    public var printAgain: PrintAgain?
    /// The name of the printer that got the last print. The screen shows it as a confirmation.
    public var sentTo: String?
    /// The address of the video with a token for one hour, or a copy of the video on this device.
    public var timelapse: URL?
    public var isOpeningTimelapse = false
    /// The currency of the costs; nil when the server does not tell it.
    public var currency: String?
    public var error: UserError?

    /// The print that the person opened.
    public var chosen: Int? {
        isPreselected ? nil : opened
    }

    public var openedPrint: ArchivedPrint? {
        prints.first { $0.id == opened }
    }

    /// The text for the server; nil when the text is too short for a search.
    public var activeQuery: String? {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.count >= Self.shortestQuery ? text : nil
    }

    public func printerName(_ id: Int?) -> String? {
        printers.first { $0.id == id }?.name
    }
}

public final class ArchiveModel: ScreenModel<ArchiveState, ArchiveAction, ArchiveMessage> {
    static let searchDelay = 0.3
    static let readDelay = 0.9

    private let client: BambuddyClient
    private let clock: any AppClock
    private let reader: (any SearchReader)?

    init(client: BambuddyClient, clock: any AppClock, reader: (any SearchReader)? = nil) {
        self.reader = reader
        self.client = client
        self.clock = clock
        super.init(initialState: ArchiveState())
    }

    override public func update(_ state: inout ArchiveState, _ event: Event) -> Effect<ArchiveMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    private func act(_ state: inout ArchiveState, _ action: ArchiveAction) -> Effect<ArchiveMessage> {
        switch action {
        case .refresh:
            return load(&state, offset: 0)
        case .loadMore:
            guard state.hasMore, !state.isLoading else { return .none }
            return load(&state, offset: state.prints.count)
        case let .search(text):
            let previous = state.activeQuery
            state.query = text
            guard state.activeQuery != previous else { return .none }
            let filter = SearchText.filter(state.activeQuery ?? "")
            state.filter = filter.isUseful ? filter : nil
            return .merge(load(&state, offset: 0, delay: Self.searchDelay), understand(filter, state.activeQuery))
        case let .removeCondition(condition):
            state.filter?.conditions.removeAll { $0 == condition }
            if state.filter?.isUseful != true {
                // Without a condition, only the words are a search.
                state.query = state.filter?.words.joined(separator: " ") ?? ""
                state.filter = nil
            }
            return .merge(load(&state, offset: 0), .cancel("understand"))
        case let .setFavorite(id, isFavorite):
            guard let index = state.prints.firstIndex(where: { $0.id == id }),
                  state.prints[index].isFavorite != isFavorite
            else { return .none }
            state.prints[index].isFavorite = isFavorite
            return .run(id: "favorite-\(id)") { [client] send in
                let result = await attempt { try await client.setFavorite(isFavorite, print: id) }
                send(.favorite(id: id, previous: !isFavorite, result))
            }
        case .openPrint, .showPrint, .closePrint: return select(&state, action)
        case .requestPrintAgain:
            guard let print = state.openedPrint else { return .none }
            state.sentTo = nil
            let isKnown = state.printers.contains { $0.id == print.printerID }
            let printer = isKnown ? print.printerID : state.printers.count == 1 ? state.printers[0].id : nil
            state.printAgain = PrintAgain(printID: print.id, printerID: printer)
        case let .selectPrinter(id):
            guard state.printers.contains(where: { $0.id == id }) else { return .none }
            state.printAgain?.printerID = id
        case .cancelPrintAgain:
            state.printAgain = nil
        case .confirmPrintAgain:
            guard let request = state.printAgain, !request.isSending, let printer = request.printerID else {
                return .none
            }
            state.printAgain?.isSending = true
            let name = state.printerName(printer) ?? "#\(printer)"
            return .run(id: "print") { [client] send in
                switch await attempt({ try await client.printAgain(request.printID, printer: printer) }) {
                case .success: send(.sent(printer: name, nil))
                case let .failure(error): send(.sent(printer: name, error))
                }
            }
        case .openTimelapse: return openTimelapse(&state)
        case .closeTimelapse:
            state.timelapse = nil
        case .dismissError:
            state.error = nil
        }
        return .none
    }

    /// Changes the print next to the list or on its own page.
    private func select(_ state: inout ArchiveState, _ action: ArchiveAction) -> Effect<ArchiveMessage> {
        switch action {
        case let .openPrint(id):
            state.opened = state.prints.contains { $0.id == id } ? id : nil
            state.isPreselected = false
            state.sentTo = nil
            return loadCurrency(state)
        case let .showPrint(id):
            guard state.opened == nil, state.prints.contains(where: { $0.id == id }) else { return .none }
            state.opened = id
            state.isPreselected = true
            return loadCurrency(state)
        case .closePrint:
            state.opened = nil
            state.isPreselected = false
            state.printAgain = nil
            state.timelapse = nil
            state.isOpeningTimelapse = false
            return .cancel("timelapse")
        default: return .none
        }
    }

    private func openTimelapse(_ state: inout ArchiveState) -> Effect<ArchiveMessage> {
        guard let print = state.openedPrint, print.hasTimelapse, !state.isOpeningTimelapse else { return .none }
        state.isOpeningTimelapse = true
        state.error = nil
        return .run(id: "timelapse") { [client] send in
            let result = await attempt { try await client.timelapseURL(print: print.id) }
            // Nobody waits for this copy after the person left the print.
            guard !Task.isCancelled else { return TimelapseFile.remove(try? result.get()) }
            send(.timelapse(print: print.id, result))
        }
    }

    private func showTimelapse(_ state: inout ArchiveState, _ print: Int, _ result: Result<URL, APIError>) {
        state.isOpeningTimelapse = false
        guard state.opened == print else { return TimelapseFile.remove(try? result.get()) }
        switch result {
        case let .success(url): state.timelapse = url
        case let .failure(error): state.error = UserError(error)
        }
    }

    override public func stateDidChange(from old: ArchiveState, to new: ArchiveState) {
        if old.timelapse != new.timelapse {
            TimelapseFile.remove(old.timelapse)
        }
    }

    override public func close() {
        super.close()
        TimelapseFile.remove(state.timelapse)
    }

    private func handle(_ state: inout ArchiveState, _ message: ArchiveMessage) -> Effect<ArchiveMessage> {
        switch message {
        case let .setVisible(isVisible):
            state.isVisible = isVisible
            return isVisible && !state.hasLoaded ? load(&state, offset: 0) : .none
        case .changed:
            // A new first page would move the list under the finger of the user in a search or in a long list.
            guard state.hasLoaded, state.activeQuery == nil, state.prints.count <= ArchiveState.pageSize else {
                return .none
            }
            return load(&state, offset: 0)
        case let .printers(printers):
            state.printers = printers
        case let .page(.success(page), offset): show(&state, page, offset: offset)
        case let .found(.success(prints), scanned):
            show(&state, prints, offset: 0)
            state.isPartial = scanned >= ArchiveState.scanLimit
        case let .understood(text, filter):
            guard state.activeQuery == text else { return .none }
            let old = state.filter ?? SearchFilter(SearchText.filter(text).conditions)
            let new = old.adding(filter)
            guard new != old, new.isUseful else { return .none }
            state.filter = new
            return load(&state, offset: 0)
        case let .page(.failure(error), _), let .found(.failure(error), _):
            state.isLoading = false
            state.error = UserError(error)
        case let .favorite(id, previous, result):
            guard let index = state.prints.firstIndex(where: { $0.id == id }) else { return .none }
            switch result {
            case let .success(print):
                state.prints[index].isFavorite = print.isFavorite
            case let .failure(error):
                state.prints[index].isFavorite = previous
                state.error = UserError(error)
            }
        case let .timelapse(print, result):
            showTimelapse(&state, print, result)
        case let .sent(printer, error):
            state.printAgain = nil
            state.error = error.map(UserError.init)
            state.sentTo = error == nil ? printer : nil
            state.successes += error == nil ? 1 : 0
        case let .currency(currency): state.currency = currency
        case let .show(print):
            if !state.prints.contains(where: { $0.id == print.id }) {
                state.prints.append(print)
            }
            return select(&state, .openPrint(print.id))
        case let .project(id, project):
            guard let index = state.prints.firstIndex(where: { $0.id == id }) else { return .none }
            state.prints[index].projectID = project?.id
            state.prints[index].projectName = project?.name
        }
        return .none
    }

    private func show(_ state: inout ArchiveState, _ page: [ArchivedPrint], offset: Int) {
        state.isLoading = false
        state.hasLoaded = true
        state.error = nil
        state.hasMore = state.activeQuery == nil && page.count == ArchiveState.pageSize
        if offset == 0 {
            // The opened print stays available when it is not in the new page.
            let opened = state.openedPrint.map { [$0] } ?? []
            state.prints = page + opened.filter { print in !page.contains { $0.id == print.id } }
        } else {
            let known = Set(state.prints.map(\.id))
            state.prints += page.filter { !known.contains($0.id) }
        }
    }

    /// Reads the currency one time, for the first print with a cost.
    private func loadCurrency(_ state: ArchiveState) -> Effect<ArchiveMessage> {
        guard state.currency == nil, state.openedPrint?.cost != nil else { return .none }
        return .run(id: "currency") { [client] send in
            if let currency = try? await client.currency() {
                send(.currency(currency))
            }
        }
    }

    private func load(_ state: inout ArchiveState, offset: Int, delay: Double = 0) -> Effect<ArchiveMessage> {
        state.isLoading = true
        state.isPartial = false
        let query = state.activeQuery
        let filter = state.filter
        return .run(id: "load") { [client, clock] send in
            if delay > 0 {
                guard await (try? clock.sleep(delay)) != nil else { return }
            }
            if let filter {
                let (result, scanned) = await Self.scan(client, filter, now: clock.now())
                send(.found(result, scanned: scanned))
                return
            }
            let result = await attempt {
                if let query {
                    try await client.searchArchive(query, limit: ArchiveState.searchSize, offset: 0)
                } else {
                    try await client.archive(limit: ArchiveState.pageSize, offset: offset)
                }
            }
            send(.page(result, offset: offset))
        }
    }

    /// Looks at the newest prints, page by page.
    private static func scan(
        _ client: BambuddyClient, _ filter: SearchFilter, now: Date,
    ) async -> (Result<[ArchivedPrint], APIError>, scanned: Int) {
        var found: [ArchivedPrint] = []
        var offset = 0
        while offset < ArchiveState.scanLimit, !Task.isCancelled {
            let start = offset
            switch await attempt({ try await client.archive(limit: ArchiveState.scanPage, offset: start) }) {
            case let .success(page):
                let known = Set(found.map(\.id))
                found += page.filter { filter.matches($0, now: now) && !known.contains($0.id) }
                offset += page.count
                guard page.count == ArchiveState.scanPage else { return (.success(found), offset) }
            case let .failure(error): return (.failure(error), offset)
            }
        }
        return (.success(found), offset)
    }

    /// Asks the language model about a described color. It invents conditions for other sentences.
    private func understand(_ filter: SearchFilter, _ text: String?) -> Effect<ArchiveMessage> {
        guard let reader, let text, !filter.words.isEmpty, SearchText.describesColor(text) else {
            return .cancel("understand")
        }
        return .run(id: "understand") { [clock] send in
            // A person still writes the sentence.
            guard await (try? clock.sleep(Self.readDelay)) != nil, let filter = await reader.read(text),
                  !Task.isCancelled else { return }
            send(.understood(text, filter))
        }
    }
}
