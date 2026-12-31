#if os(iOS) || os(macOS)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// One type of line or one filament. A tap hides it.
    struct LegendItem: Identifiable {
        let id: String
        let name: String
        let color: Color
        let isHidden: Bool
        let action: LayersAction

        static func all(_ state: LayersState, _ plan: LayerPlan, _ scheme: ColorScheme) -> [LegendItem] {
            switch state.coloring {
            case .kind: plan.kinds.map { kind in
                    LegendItem(
                        id: "kind-\(kind.rawValue)", name: kind.word, color: Color(kind.color(in: scheme)),
                        isHidden: state.hiddenKinds.contains(kind), action: .toggleKind(kind),
                    )
                }
            case .filament: plan.filaments.map { filament in
                    LegendItem(
                        id: "filament-\(filament.id)",
                        name: Words.list(
                            "\(filament.id + 1)", filament.color.map { ColorChoice.nearest($0) }, filament.material,
                        ),
                        color: Color(filament: filament.color),
                        isHidden: state.hiddenFilaments.contains(filament.id), action: .toggleFilament(filament.id),
                    )
                }
            }
        }
    }

    struct LineSwatch: View {
        let color: Color
        let isHidden: Bool

        var body: some View {
            Capsule().fill(isHidden ? Color.clear : color)
                .overlay { Capsule().stroke(Color.app(.muted), lineWidth: 1) }
                .frame(width: 20, height: 10)
                .accessibilityHidden(true)
        }
    }

    struct LegendButton: View {
        let item: LegendItem
        let store: LayersStore
        var hasEye = false

        var body: some View {
            Button { store.send(item.action) } label: {
                HStack(spacing: Space.small) {
                    LineSwatch(color: item.color, isHidden: item.isHidden)
                    Text(item.name).strikethrough(item.isHidden).multilineTextAlignment(.leading)
                    if hasEye {
                        Spacer(minLength: 0)
                        Image(systemName: item.isHidden ? "eye.slash" : "eye").accessibilityHidden(true)
                    }
                }
                .role(.detail, item.isHidden ? .muted : .text)
                .frame(minHeight: hasEye ? Target.height : 40)
                .wholeArea()
            }
            .pressable()
            .accessibilityLabel(Text(item.name))
            .accessibilityValue(Text(item.isHidden ? L("Hidden") : L("Visible")))
        }
    }

    /// Two rows that scroll to the side: the drawing keeps the most space.
    struct LegendRows: View {
        let store: LayersStore
        let plan: LayerPlan
        @Environment(\.colorScheme) var scheme

        var body: some View {
            let items = LegendItem.all(store.state, plan, scheme)
            // Up to three items have space in one row.
            let half = items.count > 3 ? (items.count + 1) / 2 : items.count
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: Space.large, verticalSpacing: 0) {
                    GridRow {
                        ForEach(items.prefix(half)) { LegendButton(item: $0, store: store) }
                    }
                    if items.count > half {
                        GridRow {
                            ForEach(items.dropFirst(half)) { LegendButton(item: $0, store: store) }
                        }
                    }
                }
                .padding(.horizontal, Space.regular)
            }
        }
    }

    struct LegendList: View {
        let store: LayersStore
        let plan: LayerPlan
        @Environment(\.colorScheme) var scheme

        var body: some View {
            VStack(spacing: 0) {
                ForEach(LegendItem.all(store.state, plan, scheme)) { item in
                    LegendButton(item: item, store: store, hasEye: true)
                    Divider()
                }
            }
        }
    }

    // MARK: Words

    extension LayersState.Coloring {
        var word: String {
            switch self {
            case .kind: L("Line type")
            case .filament: L("Filament")
            }
        }
    }

    extension LineKind {
        func color(in scheme: ColorScheme) -> RGB {
            let color = LineColor(rawValue: Int(rawValue)) ?? .other
            return RGB(hex: scheme == .dark ? color.dark : color.light) ?? RGB(red: 0.5, green: 0.5, blue: 0.5)
        }

        var word: String {
            switch self {
            case .outerWall: L("Outer wall")
            case .innerWall: L("Inner wall")
            case .overhang: L("Overhang and bridge")
            case .topSurface: L("Top surface")
            case .bottomSurface: L("Bottom surface")
            case .infill: L("Infill")
            case .solidInfill: L("Solid infill")
            case .support: L("Support")
            case .supportInterface: L("Support interface")
            case .brim: L("Skirt and brim")
            case .tower: L("Prime tower")
            case .other: L("Other")
            }
        }
    }
#endif
