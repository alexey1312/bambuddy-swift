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

        /// The word that is nearest to any color, so a person can know it without the picture.
        static func nearest(_ hex: String?) -> String {
            guard let rgb = hex.flatMap(RGB.init(hex:)) else { return L("Filament") }
            let high = max(rgb.red, rgb.green, rgb.blue)
            let low = min(rgb.red, rgb.green, rgb.blue)
            let spread = high - low
            if high < 0.2 {
                return L("Black")
            }
            if spread < 0.1 {
                return low > 0.88 ? L("White") : L("Gray")
            }
            let part = if high == rgb.red {
                (rgb.green - rgb.blue) / spread
            } else if high == rgb.green {
                2 + (rgb.blue - rgb.red) / spread
            } else {
                4 + (rgb.red - rgb.green) / spread
            }
            let hue = (part * 60 + 360).truncatingRemainder(dividingBy: 360)
            let light = low > 0.5 ? L("Pink") : L("Red")
            let dark = high < 0.65 ? L("Brown") : L("Orange")
            return switch hue {
            case ..<15, 345...: light
            case ..<42: dark
            case ..<68: L("Yellow")
            case ..<160: L("Green")
            case ..<192: L("Teal")
            case ..<250: L("Blue")
            case ..<292: L("Purple")
            default: L("Pink")
            }
        }
    }
#endif
