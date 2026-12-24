#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The cost of the period: the filament and the energy as two layers of one block.
    struct CostCard: View {
        static let height = 12.0

        let statistics: Statistics
        let currency: String?

        var body: some View {
            if statistics.cost > 0 {
                VStack(alignment: .leading, spacing: Space.medium) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("Cost")).role(.label)
                        Text(Words.money(statistics.cost, currency)).role(.value).steadyDigits()
                    }
                    GeometryReader { area in
                        HStack(spacing: Space.hair) {
                            share(statistics.filamentCost, .accent, of: area.size.width)
                            share(statistics.energyCost, .warning, of: area.size.width)
                        }
                    }
                    .frame(height: Self.height)
                    .accessibilityHidden(true)
                    VStack(spacing: 0) {
                        row(.filament, .accent, L("Filament"), statistics.filamentCost)
                        if statistics.energyCost > 0 {
                            row(.power, .warning, L("Energy"), statistics.energyCost)
                        }
                    }
                }
                .card()
            }
        }

        @ViewBuilder func share(_ cost: Double, _ color: ColorToken, of width: Double) -> some View {
            if cost > 0 {
                RoundedRectangle(cornerRadius: 4).fill(Color.app(color))
                    .frame(width: max((width - Space.hair) * cost / statistics.cost, 6), height: Self.height)
            }
        }

        func row(_ icon: Icon, _ color: ColorToken, _ word: String, _ cost: Double) -> some View {
            HStack(spacing: Space.small) {
                IconView(icon).role(.detail, color).frame(width: 24)
                Text(word).role(.detail)
                Spacer(minLength: Space.small)
                Text(Words.money(cost, currency)).role(.label).steadyDigits()
            }
            .padding(.vertical, Space.tiny)
            .spokenAsOne()
        }
    }

    /// The filaments that end soon, and the shopping list of the server.
    struct StockSection: View {
        let store: StockStore

        var state: StockState {
            store.state
        }

        var body: some View {
            if let error = state.error {
                Banner(text: error.message, tone: .danger) { store.send(.dismissStockError) }
            }
            if !state.open.isEmpty {
                VStack(alignment: .leading, spacing: Space.medium) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("Ends soon")).role(.label).accessibilityAddTraits(.isHeader)
                        Text(L("From your prints of the last 30 days")).role(.small, .muted)
                    }
                    ForEach(state.open) { shortage($0) }
                }
                .card()
            }
            if !state.items.isEmpty {
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(L("Shopping list")).role(.label).accessibilityAddTraits(.isHeader)
                    ForEach(state.items) { item($0) }
                }
                .card()
            }
        }

        func shortage(_ item: Shortage) -> some View {
            HStack(spacing: Space.medium) {
                // The ring is as thick as the days that are left.
                SpoolRing(color: item.color, part: Double(item.days) / 30, size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.kind.title).role(.detail).lines(1)
                    Text(item.days == 0 ? L("Ends today") : L("Enough for %1 d", String(item.days)))
                        .role(.small, item.days < 7 ? .warning : .muted)
                }
                Spacer(minLength: 0)
                if state.hasList {
                    Button { store.send(.addToList(item.id)) } label: {
                        IconView(.plus).role(.label, .accent)
                            .frame(width: Target.height, height: Target.height)
                            .background(Color.app(.tint))
                            .clipShape(Circle())
                    }
                    .pressable()
                    .disabled(state.isBusy)
                    .accessibilityLabel(Text(L("Add %1 to the shopping list", item.kind.title)))
                }
            }
        }

        func item(_ item: ShoppingItem) -> some View {
            HStack(spacing: Space.medium) {
                Button { store.send(.setBought(item.id, !item.isBought)) } label: {
                    HStack(spacing: Space.medium) {
                        IconView(.check).role(.heading, item.isBought ? .accent : .divider)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.kind.title).role(.detail, item.isBought ? .muted : .text)
                                .strikethrough(item.isBought).lines(1)
                            Text(L("Spools: %1", String(item.count))).role(.small, .muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: Target.height)
                    .contentShape(Rectangle())
                }
                .pressable()
                .accessibilityAddTraits(item.isBought ? .isSelected : [])
                Button { store.send(.removeItem(item.id)) } label: {
                    IconView(.close).role(.detail, .muted).frame(width: Target.height, height: Target.height)
                        .contentShape(Rectangle())
                }
                .pressable()
                .accessibilityLabel(Text(L("Remove %1 from the shopping list", item.kind.title)))
            }
            .disabled(state.isBusy)
        }
    }

    extension FilamentKind {
        /// The color name is what a person looks for.
        var title: String {
            Words.list(colorName, [material, subtype].compactMap(\.self).joined(separator: " "), brand)
        }
    }

    /// The delay of the drying, and the dryings that wait.
    struct DryingDelay: View {
        let state: PrinterDetailState
        let store: PrinterDetailStore

        var start: Date {
            Date().addingTimeInterval(Double(state.drying.delay) * 3600)
        }

        var word: String {
            state.drying.delay == 0 ? L("Now") : L("In %1 h, at %2", String(state.drying.delay), Words.time(start))
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                HStack {
                    Text(L("Start time")).role(.label)
                    Spacer()
                    Text(word).role(.detail, state.drying.delay == 0 ? .muted : .accent).steadyDigits()
                }
                StepSlider(value: Double(state.drying.delay), range: 0 ... 24, step: 1) {
                    store.send(.setDryingDelay(Int($0)))
                }
                .accessibilityLabel(Text(L("Start time")))
                .accessibilityValue(Text(word))
            }
        }
    }

    struct PlannedDryings: View {
        let unit: Int
        let state: PrinterDetailState
        let store: PrinterDetailStore

        var body: some View {
            ForEach(state.planned.filter { $0.unit == unit }) { drying in
                HStack(spacing: Space.medium) {
                    IconView(drying.hasFailed ? .warning : .clock).role(.heading, drying.hasFailed ? .danger : .accent)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title(drying)).role(.label)
                        Text(Words.list("\(drying.temperature)°C", L("%1 h", String(drying.hours))))
                            .role(.small, .muted)
                        if let reason = drying.reason {
                            Text(reason).role(.small, .warning)
                        }
                    }
                    Spacer(minLength: 0)
                    Button { store.send(.cancelPlanned(drying.id)) } label: {
                        IconView(.close).role(.label, .muted).frame(width: Target.height, height: Target.height)
                            .contentShape(Rectangle())
                    }
                    .pressable()
                    .disabled(state.isPlanning)
                    .accessibilityLabel(Text(L("Cancel this drying")))
                }
                .padding(.leading, Space.medium)
                .padding(.vertical, Space.small)
                .background(Color.app(drying.hasFailed ? .dangerTint : .tint))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
            }
        }

        func title(_ drying: PlannedDrying) -> String {
            if drying.hasFailed {
                return L("The drying did not start")
            }
            return drying.start.map { L("Starts %1", Words.moment($0)) } ?? L("Waits for the printer")
        }
    }
#endif
