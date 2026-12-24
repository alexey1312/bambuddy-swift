import BambuddyAPI
import Foundation
import ReflexKit

public enum WatchAction: Sendable {
    /// The person looked at the print, and it is good.
    case dismiss(Int)
    case loadEvents
}

public enum WatchMessage: Sendable {
    /// The printers with a print and the names of the prints. It is empty when the app is not visible.
    case prints([Int: String])
    case read(Result<FailureWatch, APIError>)
    case events([WatchEvent]?)
}

public struct WatchState: Codable, Equatable, Sendable {
    public var isEnabled = false
    public var prints: [Int: String] = [:]
    public var verdicts: [Int: WatchVerdict] = [:]
    /// The alarms that the person answered, with the name of the print.
    public var dismissed: [Int: String] = [:]
    /// nil when the account cannot read them.
    public var events: [WatchEvent]?

    /// nil when nobody looks at this printer.
    public func verdict(_ printer: Int) -> WatchVerdict? {
        guard isEnabled, prints[printer] != nil else { return nil }
        return verdicts[printer]
    }

    public func hasAlarm(_ printer: Int) -> Bool {
        verdict(printer)?.isAlarm == true && dismissed[printer] != prints[printer]
    }

    public func events(of printer: Int) -> [WatchEvent] {
        (events ?? []).filter { $0.printerID == printer }
    }
}

/// Reads the failure detection of the server while a print runs. The app itself does not look at pictures,
/// and it never stops a print without the person.
public final class WatchModel: ScreenModel<WatchState, WatchAction, WatchMessage> {
    static let interval = 20.0

    private let client: BambuddyClient
    private let clock: any AppClock

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: WatchState())
    }

    override public func update(_ state: inout WatchState, _ event: Event) -> Effect<WatchMessage> {
        switch event {
        case let .action(.dismiss(printer)):
            state.dismissed[printer] = state.prints[printer]
        case .action(.loadEvents):
            return .run(id: "events") { [client] send in
                await send(.events(try? client.watchEvents()))
            }
        case let .message(.prints(prints)):
            let wasIdle = state.prints.isEmpty
            guard prints != state.prints else { return .none }
            state.prints = prints
            if prints.isEmpty {
                state.verdicts = [:]
                return .cancel("read")
            }
            return wasIdle ? read() : .none
        case let .message(.read(.success(watch))):
            state.isEnabled = watch.isEnabled
            state.verdicts = watch.verdicts
            // A new alarm after a good picture is news again.
            state.dismissed = state.dismissed.filter { watch.verdicts[$0.key]?.isAlarm == true }
        case .message(.read(.failure)):
            // Old words about a print are worse than none.
            state.verdicts = [:]
        case let .message(.events(events)):
            state.events = events
        }
        return .none
    }

    private func read() -> Effect<WatchMessage> {
        .run(id: "read") { [client, clock] send in
            while !Task.isCancelled {
                let result = await attempt { try await client.failureWatch() }
                guard !Task.isCancelled else { return }
                send(.read(result))
                switch result {
                // The next start of the app or of a print asks again.
                case let .success(watch) where !watch.isEnabled: return
                case .failure(.forbidden), .failure(.rejected(status: 404, _)): return
                default: break
                }
                guard await (try? clock.sleep(Self.interval)) != nil else { return }
            }
        }
    }
}
