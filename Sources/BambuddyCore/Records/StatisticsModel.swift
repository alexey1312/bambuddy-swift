import BambuddyAPI
import Foundation
import ReflexKit

public enum StatisticsPeriod: String, Codable, Sendable, CaseIterable, Identifiable {
    case week, month, year

    public var id: String {
        rawValue
    }

    /// The unit of one bar.
    var unit: Calendar.Component {
        self == .year ? .month : .day
    }

    var count: Int {
        switch self {
        case .week: 7
        case .month: 30
        case .year: 12
        }
    }

    /// The first moment of each bar. The last one is today or this month.
    func starts(now: Date, calendar: Calendar) -> [Date] {
        let last = calendar.dateInterval(of: unit, for: now)?.start ?? now
        return (0 ..< count).reversed().compactMap { calendar.date(byAdding: unit, value: -$0, to: last) }
    }
}

/// The numbers of one period.
public struct Statistics: Codable, Equatable, Sendable {
    public struct Bar: Codable, Equatable, Sendable, Identifiable {
        public var start: Date
        public var seconds = 0
        public var grams = 0.0
        public var prints = 0

        public var id: Date {
            start
        }
    }

    public struct Share: Codable, Equatable, Sendable, Identifiable {
        public var name: String
        public var grams: Double

        public var id: String {
            name
        }
    }

    public var bars: [Bar] = []
    public var seconds = 0
    public var grams = 0.0
    public var completed = 0
    public var failed = 0
    public var stopped = 0
    /// The filament of each material, the largest first.
    public var materials: [Share] = []
    public var filamentCost = 0.0
    public var energyCost = 0.0

    public var cost: Double {
        filamentCost + energyCost
    }

    public var prints: Int {
        completed + failed + stopped
    }

    /// From 0 to 1. A print that a person stopped is not a failure.
    public var successPart: Double? {
        completed + failed > 0 ? Double(completed) / Double(completed + failed) : nil
    }

    /// The length of a thread of 1.75 mm with the usual density of 1.24 g/cm³.
    public var meters: Double {
        grams / 1.24 / (0.0875 * 0.0875 * Double.pi) / 100
    }

    public init(_ runs: [PrintRun], period: StatisticsPeriod, now: Date, calendar: Calendar) {
        let starts = period.starts(now: now, calendar: calendar)
        bars = starts.map { Bar(start: $0) }
        var shares: [String: Double] = [:]
        for run in runs {
            guard let index = starts.lastIndex(where: { $0 <= run.date }) else { continue }
            bars[index].seconds += run.seconds
            bars[index].grams += run.grams
            bars[index].prints += 1
            seconds += run.seconds
            grams += run.grams
            filamentCost += run.filamentCost
            energyCost += run.energyCost
            switch run.result {
            case .completed: completed += 1
            case .failed: failed += 1
            case .stopped: stopped += 1
            }
            if run.grams > 0 {
                shares[run.material ?? "?", default: 0] += run.grams
            }
        }
        materials = shares.map { Share(name: $0.key, grams: $0.value) }
            .sorted { ($0.grams, $1.name) > ($1.grams, $0.name) }
    }
}

public enum StatisticsAction: Sendable {
    case refresh
    case selectPeriod(StatisticsPeriod)
    /// The number of a bar; the same number again closes it.
    case selectBar(Int)
}

public enum StatisticsMessage: Sendable {
    case setVisible(Bool)
    case changed
    case loaded(Result<[PrintRun], APIError>)
    case currency(String)
}

public struct StatisticsState: Codable, Equatable, Sendable {
    public var period = StatisticsPeriod.month
    public var statistics: Statistics?
    public var selected: Int?
    /// nil when the server does not tell it.
    public var currency: String?
    public var isVisible = false
    public var error: UserError?

    public var selectedBar: Statistics.Bar? {
        guard let selected, let bars = statistics?.bars, bars.indices.contains(selected) else { return nil }
        return bars[selected]
    }
}

public final class StatisticsModel: ScreenModel<StatisticsState, StatisticsAction, StatisticsMessage> {
    private let client: BambuddyClient
    private let clock: any AppClock
    private let calendar = Calendar.current

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: StatisticsState())
    }

    override public func update(_ state: inout StatisticsState, _ event: Event) -> Effect<StatisticsMessage> {
        switch event {
        case .action(.refresh): return load(state.period)
        case let .action(.selectPeriod(period)):
            guard period != state.period else { return .none }
            state.period = period
            state.selected = nil
            // The old numbers belong to a different period.
            state.statistics = nil
            return load(period)
        case let .action(.selectBar(index)):
            state.selected = state.selected == index ? nil : index
        case let .message(.setVisible(isVisible)):
            state.isVisible = isVisible
            return isVisible ? load(state.period) : .none
        case .message(.changed):
            return state.isVisible ? load(state.period) : .none
        case let .message(.loaded(.success(runs))):
            state.error = nil
            state.statistics = Statistics(runs, period: state.period, now: clock.now(), calendar: calendar)
        case let .message(.loaded(.failure(error))):
            state.error = UserError(error)
        case let .message(.currency(currency)): state.currency = currency
        }
        return .none
    }

    private func load(_ period: StatisticsPeriod) -> Effect<StatisticsMessage> {
        let start = period.starts(now: clock.now(), calendar: calendar).first ?? clock.now()
        return .run(id: "load") { [client, calendar] send in
            await send(.loaded(attempt { try await client.runs(since: start, calendar: calendar) }))
            // An account without this permission sees the numbers only.
            if let currency = try? await client.currency() {
                send(.currency(currency))
            }
        }
    }
}
