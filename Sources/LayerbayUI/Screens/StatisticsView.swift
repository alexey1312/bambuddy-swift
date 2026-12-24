#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The second page of the history: what the printers made in a period.
    struct StatisticsView: View {
        let store: StatisticsStore
        let mainStore: MainStore

        init(main: MainModel) {
            store = Store.of(main.statistics)
            mainStore = Store.of(main)
        }

        var state: StatisticsState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.regular) {
                    ConnectionNotes(store: mainStore)
                    Picker(L("Period"), selection: Binding(
                        get: { state.period }, set: { store.send(.selectPeriod($0)) },
                    )) {
                        ForEach(StatisticsPeriod.allCases) { period in
                            Text(period.word).tag(period)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger)
                    }
                    if let statistics = state.statistics {
                        if statistics.prints == 0 {
                            EmptyNote(
                                icon: .history, title: L("No prints in this period"),
                                text: L("Your finished prints appear here."),
                            )
                        } else {
                            FilamentUse(statistics: statistics)
                            PrintTimeChart(
                                statistics: statistics, period: state.period, selected: state.selected,
                                bar: state.selectedBar,
                            ) { store.send(.selectBar($0)) }
                                // A new period draws its bars again.
                                .id(state.period)
                            CostCard(statistics: statistics, currency: state.currency)
                            PrintResults(statistics: statistics)
                            MaterialUse(statistics: statistics)
                        }
                    } else if state.error == nil {
                        ProgressView().frame(maxWidth: .infinity).padding(Space.section)
                    }
                }
                .column()
            }
            .refreshable { store.send(.refresh) }
        }
    }

    /// The filament of the period as one spool and the length of its thread.
    struct FilamentUse: View {
        let statistics: Statistics

        var body: some View {
            HStack(spacing: Space.large) {
                SpoolRing(color: "22B69E", part: 1, size: 88, isTurning: true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(Words.weight(statistics.grams)).role(.screen).steadyDigits()
                    Text(L("of filament, a thread of %1", Words.length(statistics.meters))).role(.detail, .muted)
                }
                Spacer(minLength: 0)
            }
            .card()
            .spokenAsOne()
        }
    }

    struct PrintTimeChart: View {
        static let height = 132.0

        let statistics: Statistics
        let period: StatisticsPeriod
        let selected: Int?
        let bar: Statistics.Bar?
        let onSelect: (Int) -> Void
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @State var hasGrown = false

        var highest: Int {
            max(statistics.bars.map(\.seconds).max() ?? 0, 1)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(bar.map { period.name(of: $0.start) } ?? L("Print time")).role(.label)
                    Text(Words.duration(seconds: bar?.seconds ?? statistics.seconds)).role(.value).steadyDigits()
                    Text(
                        bar.map { Words.list(L("Prints: %1", String($0.prints)), Words.weight($0.grams)) }
                            ?? L("Tap a bar for its numbers"),
                    ).role(.small, .muted)
                }
                HStack(alignment: .bottom, spacing: Space.hair) {
                    ForEach(Array(statistics.bars.indices), id: \.self) { index in
                        column(index)
                    }
                }
                .frame(height: Self.height)
                HStack {
                    Text(statistics.bars.first.map { period.shortName(of: $0.start) } ?? "")
                    Spacer()
                    Text(statistics.bars.last.map { period.shortName(of: $0.start) } ?? "")
                }
                .role(.small, .muted)
            }
            .card()
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(duration: Motion.grow, bounce: 0.15)) { hasGrown = true }
            }
        }

        /// The complete column takes the tap: a bar of 30 is narrow, and a day without a print has no bar.
        func column(_ index: Int) -> some View {
            let item = statistics.bars[index]
            let part = Double(item.seconds) / Double(highest)
            let isDim = selected != nil && selected != index
            return Button { onSelect(index) } label: {
                VStack(spacing: 0) {
                    Color.app(.base).frame(maxHeight: .infinity)
                    if item.seconds > 0 {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.app(.accent).opacity(isDim ? 0.35 : 1))
                            .frame(height: hasGrown ? max(part * (Self.height - 2), 4) : 4)
                    }
                    Rectangle().fill(Color.app(.divider)).frame(height: 2)
                }
                .frame(maxWidth: .infinity)
                .frame(height: Self.height)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Words.list(
                period.name(of: item.start), Words.duration(seconds: item.seconds),
                L("Prints: %1", String(item.prints)),
            )))
            .accessibilityAddTraits(selected == index ? .isSelected : [])
        }
    }

    struct PrintResults: View {
        static let height = 12.0

        let statistics: Statistics

        var body: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("Results")).role(.label)
                    if let part = statistics.successPart {
                        Text(L("%1% successful", String(Int((part * 100).rounded())))).role(.value).steadyDigits()
                    }
                    if statistics.stopped > 0, statistics.successPart != nil {
                        // The bar below has the stopped prints, so its parts are different.
                        Text(L("Without the prints that you stopped")).role(.small, .muted)
                    }
                }
                GeometryReader { area in
                    HStack(spacing: Space.hair) {
                        share(statistics.completed, .accent, of: area.size.width)
                        share(statistics.failed, .danger, of: area.size.width)
                        share(statistics.stopped, .muted, of: area.size.width)
                    }
                }
                .frame(height: Self.height)
                .accessibilityHidden(true)
                VStack(spacing: 0) {
                    row(.check, .accent, L("Completed"), statistics.completed)
                    row(.warning, .danger, L("Failed"), statistics.failed)
                    row(.stop, .muted, L("Stopped"), statistics.stopped)
                }
            }
            .card()
        }

        @ViewBuilder func share(_ count: Int, _ color: ColorToken, of width: Double) -> some View {
            if count > 0 {
                let gaps = 2 * Space.hair
                RoundedRectangle(cornerRadius: 4).fill(Color.app(color))
                    .frame(
                        width: max((width - gaps) * Double(count) / Double(statistics.prints), 6),
                        height: Self.height,
                    )
            }
        }

        func row(_ icon: Icon, _ color: ColorToken, _ word: String, _ count: Int) -> some View {
            HStack(spacing: Space.small) {
                IconView(icon).role(.detail, color).frame(width: 24)
                Text(word).role(.detail)
                Spacer(minLength: Space.small)
                Text(String(count)).role(.label).steadyDigits()
            }
            .padding(.vertical, Space.tiny)
            .spokenAsOne()
        }
    }

    struct MaterialUse: View {
        static let width = 120.0

        let statistics: Statistics

        var body: some View {
            if let largest = statistics.materials.first?.grams {
                VStack(alignment: .leading, spacing: Space.medium) {
                    Text(L("Filament by material")).role(.label)
                    ForEach(statistics.materials.prefix(8)) { item in
                        HStack(spacing: Space.medium) {
                            Text(item.name).role(.detail).lines(1)
                            Spacer(minLength: Space.small)
                            HStack(spacing: 0) {
                                RoundedRectangle(cornerRadius: 4).fill(Color.app(.accent))
                                    .frame(width: max(Self.width * item.grams / largest, 4), height: 10)
                                Spacer(minLength: 0)
                            }
                            .frame(width: Self.width)
                            Text(Words.weight(item.grams)).role(.label).steadyDigits()
                                .frame(width: 76, alignment: .trailing)
                        }
                        .spokenAsOne()
                    }
                }
                .card()
            }
        }
    }

    extension StatisticsPeriod {
        var word: String {
            switch self {
            case .week: L("Week")
            case .month: L("Month")
            case .year: L("Year")
            }
        }

        func name(of date: Date) -> String {
            self == .year ? Words.month(date) : Words.day(date)
        }

        func shortName(of date: Date) -> String {
            self == .year ? Words.month(date) : Words.shortDay(date)
        }
    }

    extension HistoryPage {
        var word: String {
            switch self {
            case .prints: L("All prints")
            case .statistics: L("Statistics")
            }
        }
    }
#endif
