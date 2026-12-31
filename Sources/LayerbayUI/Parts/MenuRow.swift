#if os(iOS) || os(macOS) || os(Android)
    import LayerbayDesign
    import SwiftUI

    struct MenuOption: Identifiable {
        let id: String
        let name: String
    }

    /// A name, and a menu with its values. The selected value is always complete.
    struct MenuRow: View {
        let name: String
        var detail: String?
        var role = TextRole.detail
        let selected: String
        let options: [MenuOption]
        let onSelect: (String) -> Void

        var body: some View {
            #if os(iOS)
                // The button of a menu picker keeps the height of a short text and cuts a long one.
                // The label of a menu grows with its text.
                Menu {
                    picker.pickerStyle(.inline)
                } label: {
                    MenuRowParts(name: name, detail: detail, role: role) { MenuValue(text: value) }
                        .wholeArea()
                }
                .accessibilityLabel(Text(name))
                .accessibilityValue(Text(value))
            #else
                MenuRowParts(name: name, detail: detail, role: role) { picker.pickerStyle(.menu) }
            #endif
        }

        var value: String {
            options.first { $0.id == selected }?.name ?? ""
        }

        var picker: some View {
            Picker(name, selection: Binding(get: { selected }, set: { onSelect($0) })) {
                ForEach(options) { option in
                    Text(option.name).tag(option.id)
                }
            }
            .labelsHidden()
        }
    }

    /// The value is at the end of the line. A value that is too long goes below the name and uses the full width.
    struct MenuRowParts<Value: View>: View {
        #if !os(Android)
            @Environment(\.dynamicTypeSize) var textSize
            /// The name keeps this width, so its words stay complete.
            @ScaledMetric var nameWidth = Target.height * 2.5
        #endif
        let name: String
        let detail: String?
        let role: TextRole
        let value: Value

        init(name: String, detail: String?, role: TextRole, @ViewBuilder value: () -> Value) {
            self.name = name
            self.detail = detail
            self.role = role
            self.value = value()
        }

        var body: some View {
            Group {
                if isLargeText {
                    column
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Space.small) {
                            nameAtStart
                            value
                        }
                        column
                    }
                }
            }
            .frame(minHeight: Target.height)
        }

        var nameAtStart: some View {
            #if os(Android)
                // Skip puts the text in the middle of a frame that has a smallest width.
                words.frame(maxWidth: .infinity, alignment: .leading)
            #else
                words.frame(minWidth: nameWidth, idealWidth: nameWidth, maxWidth: .infinity, alignment: .leading)
            #endif
        }

        var column: some View {
            VStack(alignment: .leading, spacing: Space.tiny) {
                words
                value
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        var words: some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).role(role)
                if let detail {
                    Text(detail).role(.small, .muted)
                }
            }
            .multilineTextAlignment(.leading)
            .nameOfControl()
        }

        var isLargeText: Bool {
            #if os(Android)
                AndroidText.isLarge
            #else
                textSize.isAccessibilitySize
            #endif
        }
    }

    /// The selected value with the mark of a menu.
    struct MenuValue: View {
        let text: String

        var body: some View {
            HStack(spacing: Space.tiny) {
                Text(text).role(.body, .accent).multilineTextAlignment(.leading)
                IconView(.down).role(.small, .accent)
            }
        }
    }
#endif
