#if os(tvOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// The sizes for a screen of 1920 × 1080 points that a person sees from the sofa.
    enum TVSize {
        /// The width between the safe areas of the system.
        static let page = 1760.0
        static let form = 900.0
        static let gap = 40.0
        static let column = 80.0
        static let code = 520.0
        static let step = 56.0
        static let control = 76.0
        static let camera = 1180.0
        static let focusLine = 6.0
        static let shelf = 220.0
        static let mark = 14.0
        static let bar = 10.0
        /// The place for the cameras below the header.
        static let wallHeight = 800.0
        static let ratio = 16.0 / 9.0
    }

    /// The text styles of the TV. In tvOS, `subheadline` is larger than `body`, so the styles of the phone do not fit.
    enum TVText {
        case screen, value, heading, label, body, note

        var font: Font {
            switch self {
            case .screen: .system(.title2, weight: .bold)
            case .value: .system(.title3, weight: .semibold)
            case .heading: .system(.headline, weight: .semibold)
            case .label: .system(.body, weight: .semibold)
            case .body: .system(.body)
            case .note: .system(.caption)
            }
        }
    }

    extension View {
        func tv(_ text: TVText, _ color: ColorToken = .text) -> some View {
            font(text.font).foregroundStyle(Color.app(color))
        }

        func tv(_ text: TVText, ink: Color) -> some View {
            font(text.font).foregroundStyle(ink)
        }

        /// A page on the full screen. It is dark in each appearance of the system.
        func tvPage() -> some View {
            frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.app(.group).ignoresSafeArea())
                .environment(\.colorScheme, .dark)
        }
    }

    /// A button that is white while it has the focus, like the buttons of the system.
    struct TVButton: View {
        enum Kind {
            case normal, danger
        }

        let title: String
        var icon: Icon?
        var kind = Kind.normal
        var isBusy = false
        var isWide = true
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: Space.medium) {
                    if isBusy {
                        ProgressView()
                    } else if let icon {
                        IconView(icon)
                    }
                    Text(title).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: isWide ? .infinity : nil)
            }
            .buttonStyle(TVButtonStyle(kind: kind))
        }
    }

    struct TVButtonStyle: ButtonStyle {
        let kind: TVButton.Kind
        /// A row on the full width of a column grows less than a small button.
        var growth = 1.05

        func makeBody(configuration: Configuration) -> some View {
            Face(kind: kind, growth: growth, isPressed: configuration.isPressed) { configuration.label }
        }

        private struct Face<Content: View>: View {
            let kind: TVButton.Kind
            let growth: Double
            let isPressed: Bool
            @ViewBuilder let content: Content
            @Environment(\.isFocused) var isFocused
            @Environment(\.isEnabled) var isEnabled
            @Environment(\.accessibilityReduceMotion) var reduceMotion

            var body: some View {
                content
                    .tv(.label, isFocused ? .onPrimary : kind == .danger ? .danger : .text)
                    .padding(.horizontal, Space.section)
                    .frame(minHeight: TVSize.control)
                    .background(fill, in: Capsule())
                    .opacity(isEnabled ? 1 : 0.45)
                    .scaleEffect(isFocused && !isPressed && !reduceMotion ? growth : 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: Motion.change), value: isFocused)
            }

            var fill: Color {
                switch kind {
                case .normal: .app(isFocused ? .primary : .well)
                case .danger: .app(isFocused ? .danger : .dangerTint)
                }
            }
        }
    }

    /// One of several choices in a list.
    struct TVChoice: View {
        let title: String
        let isSelected: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack {
                    Text(title)
                    Spacer()
                    if isSelected {
                        IconView(.check)
                    }
                }
            }
            .buttonStyle(TVButtonStyle(kind: .normal, growth: 1.02))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    /// The name of a value and the value.
    struct TVFact: View {
        let name: String
        let value: String
        var color: String?

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: Space.regular) {
                Text(name).tv(.body, .muted)
                Spacer(minLength: Space.regular)
                if let color {
                    Circle().fill(Color(filament: color))
                        .stroke(Color.app(.muted), lineWidth: Space.hair)
                        .frame(width: Space.huge, height: Space.huge)
                }
                Text(value).tv(.label).monospacedDigit().lineLimit(2).multilineTextAlignment(.trailing)
                    .layoutPriority(1)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// A message with its icon: the color is never the only sign.
    struct TVNote: View {
        let text: String
        var tone = PrinterStatus.Tone.warning

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: Space.medium) {
                IconView(tone == .active ? .check : .warning).tv(.label, tone.color)
                Text(text).tv(.body).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(Space.huge)
            .background(Color.app(tone.tint), in: RoundedRectangle(cornerRadius: Radius.card))
            .accessibilityElement(children: .combine)
        }
    }

    struct TVStatus: View {
        let status: PrinterStatus
        var text = TVText.body

        var body: some View {
            HStack(spacing: Space.small) {
                switch status.tone {
                case .active: Circle().fill(Color.app(.accent)).frame(width: TVSize.mark, height: TVSize.mark)
                case .calm:
                    Circle().stroke(Color.app(.muted), lineWidth: Space.hair)
                        .frame(width: TVSize.mark, height: TVSize.mark)
                case .warning, .danger: IconView(.warning)
                }
                Text(status.word).lineLimit(1).minimumScaleFactor(0.8)
            }
            .tv(text, status.tone.color)
            .accessibilityElement(children: .combine)
        }
    }

    /// The progress in the color of the filament.
    struct TVProgress: View {
        let status: PrinterStatus

        var body: some View {
            GeometryReader { box in
                Rectangle().fill(Color.app(.well))
                Rectangle().fill(Color.ink(filament: status.activeColor, in: .dark))
                    .frame(width: box.size.width * (status.phase.hasPrint ? status.progressPart ?? 0 : 0))
                    .animation(.easeOut(duration: Motion.grow), value: status.progressPart)
            }
            .accessibilityHidden(true)
        }
    }

    /// A page without content: the reason and, if possible, the next step.
    struct TVEmpty: View {
        let icon: Icon
        let title: String
        let text: String

        var body: some View {
            VStack(spacing: Space.large) {
                IconView(icon).tv(.screen, .muted)
                Text(title).tv(.value)
                Text(text).tv(.body, .muted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: TVSize.form)
        }
    }

    struct TVField: View {
        let name: String
        let text: String
        var prompt = ""
        var isSecret = false
        var isAddress = false
        let onChange: (String) -> Void

        var body: some View {
            let value = Binding(get: { text }, set: { onChange($0) })
            VStack(alignment: .leading, spacing: Space.small) {
                Text(name).tv(.note, .muted).accessibilityHidden(true)
                Group {
                    if isSecret {
                        SecureField(prompt, text: value)
                    } else {
                        TextField(prompt, text: value)
                    }
                }
                .autocorrectionDisabled()
                .textInputAutocapitalization(isSecret || isAddress ? .never : .sentences)
                .keyboardType(isAddress ? .URL : .default)
                .accessibilityLabel(Text(name))
                // The field of the system is almost black, and the page is dark too.
                .background(Color.app(.well), in: Capsule())
            }
        }
    }
#endif
