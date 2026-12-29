#if os(iOS) || os(macOS)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    typealias IconStore = Store<IconState, IconAction, IconMessage>

    extension AppIcon {
        var word: String {
            switch self {
            case .classic: L("Classic")
            case .carbon: L("Carbon")
            case .paper: L("Paper")
            case .tangerine: L("Tangerine")
            case .multicolor: L("Multicolor")
            case .newYearTree: L("Tree")
            case .newYearSnow: L("Snow")
            case .valentine: L("Heart")
            case .nauryz: L("Nauryz")
            case .halloween: L("Halloween")
            case .birthday: L("Birthday")
            case .easter: L("Easter")
            }
        }
    }

    public extension EnvironmentValues {
        /// The pictures are in the app and not in this module, because the widgets do not need them.
        @Entry var iconPicture: @Sendable (AppIcon) -> Image = { Image("Icon-\($0.rawValue)", bundle: .main) }
    }

    /// An icon as the Home Screen shows it.
    struct IconPicture: View {
        let icon: AppIcon
        let side: Double
        @Environment(\.iconPicture) var picture

        var body: some View {
            picture(icon).resizable().scaledToFit().frame(width: side, height: side).accessibilityHidden(true)
        }
    }

    /// The row in the settings. It opens the page with the icons.
    struct IconRow: View {
        let store: IconStore

        var body: some View {
            Button { store.send(.open) } label: {
                HStack(spacing: Space.medium) {
                    IconPicture(icon: store.state.selected, side: Target.height)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("App icon")).role(.label)
                        Text(store.state.selected.word).role(.small, .muted)
                    }
                    Spacer(minLength: 0)
                    IconView(.chevron).role(.label, .muted)
                }
                .padding(Space.medium)
                .background(Color.app(.group))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
            }
            .pressable()
            .accessibilityElement(children: .combine)
            .sheet(isPresented: Binding(
                get: { store.state.isOpen }, set: { if !$0 { store.send(.close) } },
            )) {
                IconPage(store: store)
            }
        }
    }

    /// All icons of the app. A tap changes the icon at once, and the system then shows its own message.
    struct IconPage: View {
        let store: IconStore
        @Environment(\.dynamicTypeSize) var textSize

        var columns: [GridItem] {
            textSize.isAccessibilitySize
                ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 96), spacing: Space.small, alignment: .top)]
        }

        var body: some View {
            VStack(spacing: 0) {
                SheetBar(title: L("App icon"), detail: nil, icon: .back, name: L("Back")) { store.send(.close) }
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.large) {
                        group(L("Everyday"), AppIcon.everyday)
                        group(L("Holidays"), AppIcon.holidays)
                    }
                    .padding(Space.regular)
                    .readable(640)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if store.state.refused != nil {
                    error
                }
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(minWidth: 393, minHeight: 640)
            #endif
        }

        func group(_ title: String, _ icons: [AppIcon]) -> some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                Text(title).role(.label).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, spacing: Space.medium) {
                    ForEach(icons) { icon in
                        IconCell(icon: icon, state: store.state, isRow: textSize.isAccessibilitySize) {
                            store.send(.select(icon))
                        }
                    }
                }
            }
        }

        var error: some View {
            VStack(spacing: Space.small) {
                Banner(
                    text: L("The system did not change the icon. The current icon is %1.", store.state.selected.word),
                    tone: .danger,
                ) { store.send(.closeError) }
                PillButton(title: L("Try again"), kind: .primary) { store.send(.retry) }
            }
            .padding(Space.regular)
            .readable(640)
            .background(Color.app(.base))
        }
    }

    /// One icon with its name. A frame and a check mark show the current icon.
    struct IconCell: View {
        static let side = 64.0

        let icon: AppIcon
        let state: IconState
        /// Large text needs the full width.
        let isRow: Bool
        let action: () -> Void

        var isSelected: Bool {
            state.selected == icon
        }

        var isPending: Bool {
            state.pending == icon
        }

        var body: some View {
            Button(action: action) {
                Group {
                    if isRow {
                        HStack(spacing: Space.medium) {
                            picture
                            name
                            Spacer(minLength: 0)
                        }
                        .padding(Space.small)
                        .background(Color.app(.group))
                        .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                    } else {
                        VStack(spacing: Space.tiny) {
                            picture
                            name.multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .contentShape(Rectangle())
            }
            .pressable()
            .disabled(state.pending != nil)
            .opacity(state.pending == nil || isPending || isSelected ? 1 : 0.5)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }

        var picture: some View {
            IconPicture(icon: icon, side: Self.side)
                .padding(Space.tiny + 1)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .strokeBorder(Color.app(.accent), lineWidth: 2)
                    }
                }
                .overlay(alignment: .bottomTrailing) { mark }
        }

        @ViewBuilder var mark: some View {
            if isPending {
                ProgressView().controlSize(.mini).padding(Space.tiny).background(Circle().fill(Color.app(.base)))
            } else if isSelected {
                IconView(.check).role(.heading, .accent).background(Circle().fill(Color.app(.base)))
            }
        }

        var name: some View {
            Text(icon.word).role(isRow ? .label : .detail).fontWeight(isSelected ? .semibold : .regular)
        }
    }
#endif
