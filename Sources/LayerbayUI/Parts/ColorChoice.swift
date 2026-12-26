#if os(iOS) || os(macOS) || os(Android)
    import LayerbayDesign
    import SwiftUI

    /// The colors for a spool or a project. A color of the server that is not in the list comes first.
    struct ColorChoice: View {
        static let colors = [
            "FFFFFF", "9AA1A8", "24282D", "DD5057", "FF853D", "F3CA45", "6CBF4B", "22B69E", "4281DC", "7A5AC8",
            "E88BB5", "8A5A3C",
        ]

        let selected: String
        let onSelect: (String) -> Void

        init(selected: String, onSelect: @escaping (String) -> Void) {
            self.selected = selected
            self.onSelect = onSelect
        }

        struct Name: Identifiable {
            let id: String
        }

        var body: some View {
            let names = Self.colors.contains(selected) ? Self.colors : [selected] + Self.colors
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Color")).role(.label)
                cellGrid(
                    names.map(Name.init), minimum: Target.height, spacing: Space.small, androidColumns: 6,
                ) { name in
                    let isSelected = name.id == selected
                    Button { onSelect(name.id) } label: {
                        Circle().fill(Color(filament: name.id)).frame(width: 36, height: 36)
                            .overlay { Circle().stroke(Color.app(.muted), lineWidth: 1).frame(width: 36, height: 36) }
                            .frame(width: Target.height, height: Target.height)
                            .overlay { Circle().stroke(Color.app(isSelected ? .accent : .base), lineWidth: 3) }
                    }
                    .pressable()
                    .accessibilityLabel(Text(Self.word(name.id)))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }

        static func word(_ color: String) -> String {
            switch color {
            case "FFFFFF": L("White")
            case "9AA1A8": L("Gray")
            case "24282D": L("Black")
            case "DD5057": L("Red")
            case "FF853D": L("Orange")
            case "F3CA45": L("Yellow")
            case "6CBF4B": L("Green")
            case "22B69E": L("Teal")
            case "4281DC": L("Blue")
            case "7A5AC8": L("Purple")
            case "E88BB5": L("Pink")
            case "8A5A3C": L("Brown")
            default: L("A different color")
            }
        }
    }
#endif
