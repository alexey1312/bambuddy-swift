import BambuddyAPI
import BambuddyCore
import LayerbayDesign
import SwiftUI

public extension PrinterStatus.Tone {
    var color: ColorToken {
        switch self {
        case .active: .accent
        case .calm: .muted
        case .warning: .warning
        case .danger: .danger
        }
    }

    var tint: ColorToken {
        switch self {
        case .active: .tint
        case .calm: .well
        case .warning: .warningTint
        case .danger: .dangerTint
        }
    }
}

/// A row. With an accessibility text size, its parts are one below the other.
public struct AdaptiveRow<Content: View>: View {
    #if !os(Android)
        @Environment(\.dynamicTypeSize) var textSize
    #endif
    let alignment: VerticalAlignment
    let spacing: Double
    let content: Content

    public init(alignment: VerticalAlignment = .center, spacing: Double, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if isLargeText {
            VStack(alignment: .leading, spacing: spacing) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: alignment, spacing: spacing) { content }
        }
    }

    var isLargeText: Bool {
        #if os(Android)
            AndroidText.isLarge
        #else
            textSize.isAccessibilitySize
        #endif
    }
}

/// A status: a word with a mark, so the color is never the only sign.
public struct StatusLabel: View {
    let word: String
    let tone: PrinterStatus.Tone
    let role: TextRole

    public init(_ status: PrinterStatus, role: TextRole = .detail) {
        self.init(word: status.word, tone: status.tone, role: role)
    }

    public init(word: String, tone: PrinterStatus.Tone, role: TextRole = .detail) {
        self.word = word
        self.tone = tone
        self.role = role
    }

    public var body: some View {
        HStack(spacing: Space.tiny) {
            switch tone {
            case .active: Circle().fill(Color.app(.accent)).frame(width: 8, height: 8)
            case .calm: Circle().stroke(Color.app(.muted), lineWidth: 1.5).frame(width: 8, height: 8)
            case .warning, .danger: IconView(.warning)
            }
            Text(word)
        }
        .role(role, tone.color)
        .spokenAsOne()
    }
}

public extension View {
    /// No decoration of the system, and an outline for the focus on the TV.
    func quietButton() -> some View {
        #if os(tvOS)
            buttonStyle(FocusButtonStyle())
        #else
            buttonStyle(.plain)
        #endif
    }
}

#if os(tvOS)
    /// The focused button is larger and has a white outline.
    public struct FocusButtonStyle: ButtonStyle {
        let radius: Double

        public init(radius: Double = 40) {
            self.radius = radius
        }

        public func makeBody(configuration: Configuration) -> some View {
            FocusFrame(radius: radius, isPressed: configuration.isPressed) { configuration.label }
        }
    }

    struct FocusFrame<Content: View>: View {
        let radius: Double
        let isPressed: Bool
        @ViewBuilder let content: Content
        @Environment(\.isFocused) var isFocused
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var body: some View {
            content
                .overlay {
                    RoundedRectangle(cornerRadius: radius).stroke(Color.white, lineWidth: isFocused ? 5 : 0)
                }
                .scaleEffect(isFocused && !reduceMotion ? (isPressed ? 1 : 1.03) : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: Motion.change), value: isFocused)
        }
    }
#endif

/// A large button in the form of a capsule.
public struct PillButton: View {
    public enum Kind: Sendable {
        case primary, normal, danger
    }

    let title: String
    let icon: Icon?
    let kind: Kind
    let isBusy: Bool
    let lines: Int
    let action: () -> Void

    public init(
        title: String, icon: Icon? = nil, kind: Kind = .primary, isBusy: Bool = false, lines: Int = 2,
        action: @escaping () -> Void,
    ) {
        self.title = title
        self.icon = icon
        self.kind = kind
        self.isBusy = isBusy
        self.lines = lines
        self.action = action
    }

    public var body: some View {
        Button(action: action) { face }
            .pressable()
    }

    /// The look alone, for a control of the system with its own action.
    var face: some View {
        HStack(spacing: Space.small) {
            if isBusy {
                ProgressView().tint(Color.app(ink))
            } else if let icon {
                IconView(icon)
            }
            Text(title).lineLimit(lines).multilineTextAlignment(.center)
        }
        .role(.label, ink)
        .padding(.horizontal, Space.regular)
        .padding(.vertical, Space.small)
        .frame(maxWidth: .infinity, minHeight: Target.height)
        .background(Color.app(fill))
        .clipShape(Capsule())
    }

    var ink: ColorToken {
        switch kind {
        case .primary: .onPrimary
        case .normal: .text
        case .danger: .danger
        }
    }

    var fill: ColorToken {
        switch kind {
        case .primary: .primary
        case .normal: .well
        case .danger: .dangerTint
        }
    }
}

/// A message with a colored background: a problem, an error or a confirmation.
public struct Banner: View {
    let text: String
    let tone: PrinterStatus.Tone
    let onClose: (() -> Void)?

    public init(text: String, tone: PrinterStatus.Tone = .warning, onClose: (() -> Void)? = nil) {
        self.text = text
        self.tone = tone
        self.onClose = onClose
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Space.small) {
            IconView(tone == .active ? .check : .warning).role(.detail, tone.color)
            Text(text).role(.detail).frame(maxWidth: .infinity, alignment: .leading)
            if let onClose {
                Button(action: onClose) {
                    IconView(.close).role(.detail, .muted).frame(minWidth: 28, minHeight: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L("Close")))
            }
        }
        .padding(Space.medium)
        .background(Color.app(tone.tint))
        .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
    }
}

/// The content of a screen without data.
public struct EmptyNote: View {
    let icon: Icon
    let title: String
    let text: String
    let button: String?
    let action: () -> Void

    public init(icon: Icon, title: String, text: String, button: String? = nil, action: @escaping () -> Void = {}) {
        self.icon = icon
        self.title = title
        self.text = text
        self.button = button
        self.action = action
    }

    public var body: some View {
        VStack(spacing: Space.medium) {
            IconView(icon).role(.screen, .muted)
            Text(title).role(.heading).multilineTextAlignment(.center)
            Text(text).role(.detail, .muted).multilineTextAlignment(.center)
            if let button {
                PillButton(title: button, kind: .normal, action: action).frame(maxWidth: 260)
            }
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity)
    }
}

/// The binding of a dialog that asks for a confirmation.
///
/// Skip closes the dialog first and then calls the button. The cancel must wait on Android,
/// or it removes the question before the confirmation comes.
@MainActor
func question(_ isAsked: Bool, onCancel: @escaping @MainActor () -> Void) -> Binding<Bool> {
    Binding(get: { isAsked }, set: { isPresented in
        guard !isPresented else { return }
        #if os(Android)
            Task { @MainActor in onCancel() }
        #else
            onCancel()
        #endif
    })
}

/// One of several choices. The selected one has a mark and a different color.
struct ChoiceRow: View {
    let title: String
    let detail: String?
    let isSelected: Bool
    let action: () -> Void

    init(title: String, detail: String? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.medium) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).role(.label)
                    if let detail {
                        Text(detail).role(.small, .muted).multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                if isSelected {
                    IconView(.check).role(.heading, .accent)
                }
            }
            .padding(Space.medium)
            .frame(minHeight: Target.height)
            .background(Color.app(isSelected ? .tint : .group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
        }
        .pressable()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Two texts on one line: the name of a value and the value.
struct FactRow: View {
    let name: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.medium) {
            Text(name).role(.detail, .muted)
            Spacer(minLength: Space.small)
            Text(value).role(.detail).multilineTextAlignment(.trailing).steadyDigits()
        }
        .padding(.vertical, Space.small)
        .spokenAsOne()
    }
}

#if os(iOS) || os(macOS) || os(tvOS) || os(Android)
    /// A text field with its name above it.
    struct InputField: View {
        enum Kind {
            case url, name, email, secret, code, text, number
            /// A secret that the system must not offer to save.
            case hidden
            case serial
        }

        let name: String
        let text: String
        let prompt: String
        let kind: Kind
        /// A short text at the end of the line with the name.
        let note: String
        /// The value has an error: the outline is red, and the person can write at once.
        let isWrong: Bool
        let onSubmit: () -> Void
        let onFocus: () -> Void
        let onChange: (String) -> Void
        @FocusState var isFocused: Bool

        init(
            _ name: String, text: String, prompt: String = "", kind: Kind, note: String = "", isWrong: Bool = false,
            onSubmit: @escaping () -> Void = {},
            onFocus: @escaping () -> Void = {}, onChange: @escaping (String) -> Void,
        ) {
            self.name = name
            self.text = text
            self.prompt = prompt
            self.kind = kind
            self.note = note
            self.isWrong = isWrong
            self.onSubmit = onSubmit
            self.onFocus = onFocus
            self.onChange = onChange
        }

        var body: some View {
            let binding = Binding(get: { text }, set: { onChange($0) })
            VStack(alignment: .leading, spacing: Space.tiny) {
                HStack {
                    Text(name).role(.small, .muted)
                    Spacer(minLength: Space.small)
                    if !note.isEmpty {
                        Text(note).role(.small, .muted).steadyDigits()
                    }
                }
                .accessibilityHidden(true)
                Group {
                    if kind == .secret || kind == .hidden {
                        SecureField(prompt, text: binding)
                    } else {
                        TextField(prompt, text: binding)
                    }
                }
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                #if os(iOS) || os(tvOS) || os(Android)
                    .textInputAutocapitalization(kind == .text ? .sentences : kind == .serial ? .characters : .never)
                    .keyboardType(
                        kind == .url ? .URL : kind == .email ? .emailAddress : kind == .number ? .decimalPad :
                            .default,
                    )
                    .textContentType(
                        kind == .text || kind == .number || kind == .serial ? nil : kind == .name || kind == .email ?
                            .username : kind ==
                            .secret ?
                            .password :
                            kind == .code || kind == .hidden ?
                            .oneTimeCode : .URL,
                    )
                #endif
                    .role(.body)
                    .focused($isFocused)
                    .onChange(of: isFocused) { _, isFocused in
                        if isFocused {
                            onFocus()
                        }
                    }
                    .onSubmit(onSubmit)
                    .accessibilityLabel(Text(name))
                    .onAppear {
                        if isWrong {
                            isFocused = true
                        }
                    }
                #if os(iOS) || os(macOS) || os(Android)
                    // The TV draws its own field.
                    .padding(.horizontal, Space.regular)
                    .frame(minHeight: Target.height)
                    .background(Color.app(.group))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.medium)
                            .stroke(Color.app(isWrong ? .danger : .muted), lineWidth: isWrong ? 2 : 1)
                    }
                #endif
            }
        }
    }
#endif
