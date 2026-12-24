#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension ColorFamily {
        var word: String {
            switch self {
            case .red: L("Red")
            case .orange: L("Orange")
            case .yellow: L("Yellow")
            case .green: L("Green")
            case .teal: L("Teal")
            case .blue: L("Blue")
            case .purple: L("Purple")
            case .pink: L("Pink")
            case .brown: L("Brown")
            case .black: L("Black")
            case .white: L("White")
            case .gray: L("Gray")
            }
        }
    }

    extension SearchCondition {
        var word: String {
            switch self {
            case let .material(name): name
            case let .color(family): family.word
            case let .shorter(minutes): L("Up to %1", Self.time(minutes))
            case let .longer(minutes): L("From %1", Self.time(minutes))
            case let .result(result): result.word
            case .favorite: L("Favorites")
            case .days(1): L("Today")
            case let .days(count): L("Last days: %1", String(count))
            case let .word(word): "“\(word)”"
            }
        }

        private static func time(_ minutes: Int) -> String {
            minutes % 60 == 0 ? L("%1 h", String(minutes / 60)) : Words.duration(minutes: minutes)
        }
    }

    /// What the app understood in a search. A tap removes one part.
    struct SearchConditions: View {
        let filter: SearchFilter
        let isPartial: Bool
        let onRemove: (SearchCondition) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.small) {
                        ForEach(filter.conditions, id: \.self) { condition in
                            Button { onRemove(condition) } label: {
                                HStack(spacing: Space.tiny) {
                                    Text(condition.word).role(.label)
                                    IconView(.close).role(.small, .muted)
                                }
                                .padding(.horizontal, Space.medium)
                                .frame(minHeight: Target.height)
                                .background(Color.app(.tint))
                                .clipShape(Capsule())
                            }
                            .pressable()
                            .accessibilityLabel(Text(L("Remove from the search: %1", condition.word)))
                        }
                    }
                }
                if isPartial {
                    Text(L("The app looked at the newest %1 prints.", String(ArchiveState.scanLimit)))
                        .role(.small, .muted)
                }
            }
        }
    }
#endif
