#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// A picture, a title and a text in the center of a step.
    struct SetupMessage<Picture: View>: View {
        let title: String
        let text: String
        @ViewBuilder let picture: Picture

        var body: some View {
            VStack(spacing: Space.small) {
                picture.padding(.bottom, Space.small)
                Text(title).role(.value).accessibilityAddTraits(.isHeader)
                Text(text).role(.body, .muted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        }
    }

    struct SignCircle: View {
        let icon: Icon
        let tone: PrinterStatus.Tone

        var body: some View {
            IconView(icon).role(.screen, tone.color)
                .frame(width: 88, height: 88)
                .background(Color.app(tone.tint))
                .clipShape(Circle())
                .padding(.top, Space.large)
                .accessibilityHidden(true)
        }
    }

    /// What the person can check, one line for each thing.
    struct HintList: View {
        let hints: [(icon: Icon, text: String)]

        init(_ hints: [(icon: Icon, text: String)]) {
            self.hints = hints
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                ForEach(hints, id: \.text) { hint in
                    HStack(alignment: .top, spacing: Space.medium) {
                        IconView(hint.icon).role(.detail, .muted).frame(width: 28)
                        Text(hint.text).role(.detail)
                    }
                    .spokenAsOne()
                }
            }
            .padding(Space.regular)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }
    }

    /// The second action below a large button. It has no background.
    struct QuietButton: View {
        let title: String
        let action: () -> Void

        init(_ title: String, action: @escaping () -> Void) {
            self.title = title
            self.action = action
        }

        var body: some View {
            Button(action: action) {
                Text(title).role(.label, .accent).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: Target.height)
                    .wholeArea()
            }
            .pressable()
        }
    }

    /// An icon in the bar of a sheet.
    struct RoundButton: View {
        let icon: Icon
        let name: String
        let action: () -> Void

        init(_ icon: Icon, _ name: String, action: @escaping () -> Void) {
            self.icon = icon
            self.name = name
            self.action = action
        }

        var body: some View {
            Button(action: action) {
                IconView(icon).role(.detail)
                    .frame(width: 36, height: 36)
                    .background(Color.app(.well))
                    .clipShape(Circle())
                    .frame(width: Target.height, height: Target.height)
                    .wholeArea()
            }
            .pressable()
            .accessibilityLabel(Text(name))
        }
    }
#endif
