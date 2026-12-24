import LayerbayDesign
import SwiftUI

/// A button that yields under the finger.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.isEnabled) var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.85 : 1)
            .animation(.spring(duration: Motion.press * 2, bounce: 0.4), value: configuration.isPressed)
    }
}

#if os(Android)
    /// The plain button of Skip looks the same when it is not available.
    struct DimmedWhenDisabled: ViewModifier {
        @Environment(\.isEnabled) var isEnabled

        func body(content: Content) -> some View {
            content.opacity(isEnabled ? 1 : 0.45)
        }
    }

    /// Skip has no namespaces and no zoom transition.
    public struct ZoomSpace {}
#else
    public typealias ZoomSpace = Namespace.ID
#endif

public extension View {
    /// The digits roll to a new value.
    func rollingDigits(_ value: some Equatable) -> some View {
        #if os(Android)
            steadyDigits()
        #else
            steadyDigits().contentTransition(.numericText()).animation(.snappy(duration: Motion.roll), value: value)
        #endif
    }

    func pressable() -> some View {
        #if os(Android)
            quietButton().modifier(DimmedWhenDisabled())
        #elseif os(tvOS)
            quietButton()
        #else
            buttonStyle(PressStyle())
        #endif
    }

    /// The start of a zoom from a card to its screen. Only iPhone and iPad have this transition.
    func zoomSource(_ id: Int, in space: ZoomSpace) -> some View {
        #if os(iOS)
            matchedTransitionSource(id: id, in: space)
        #else
            self
        #endif
    }

    func zoomTarget(_ id: Int, in space: ZoomSpace) -> some View {
        #if os(iOS)
            navigationTransition(.zoom(sourceID: id, in: space))
        #else
            self
        #endif
    }

    /// The material of a floating control: glass on new systems, a surface on older ones.
    @ViewBuilder func floatingSurface() -> some View {
        #if os(iOS) || os(macOS)
            if #available(iOS 26.0, macOS 26.0, *) {
                glassEffect(.regular, in: .capsule)
            } else {
                background(.regularMaterial, in: Capsule())
            }
        #else
            background(Color.app(.base)).clipShape(Capsule())
        #endif
    }
}

/// Light in the color of the filament. It breathes while the printer works and is still in a pause.
public struct FilamentGlow: View {
    let color: Color
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var isLarge = false

    #if os(Android)
        /// Compose gives the parent the width of its largest part, so the light must be less wide than the screen.
        static let size = 290.0
    #else
        static let size = 600.0
    #endif

    public init(color: Color, isActive: Bool) {
        self.color = color
        self.isActive = isActive
    }

    public var body: some View {
        RadialGradient(
            colors: [color.opacity(0.42), color.opacity(0.14), color.opacity(0)],
            center: .center, startRadius: 0, endRadius: Self.size / 2,
        )
        .frame(width: Self.size, height: Self.size)
        .scaleEffect(isLarge ? 1.12 : 0.92)
        .animation(
            isActive && !reduceMotion
                ? .easeInOut(duration: Motion.breath)
                .repeatForever(autoreverses: true) : .easeOut(duration: Motion.roll),
            value: isLarge,
        )
        .onAppear { isLarge = isActive && !reduceMotion }
        .onChange(of: isActive) { _, active in isLarge = active && !reduceMotion }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
