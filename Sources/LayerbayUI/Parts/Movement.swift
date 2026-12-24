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

/// A vase that prints layer by layer. The first screen shows it: this is what the app is about.
struct PrintingVase: View {
    static let count = 42
    static let colors = ["22B69E", "FF853D", "4A7DE8"]
    let height: Double
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var layer = 0
    @State var color = 0
    @State var isRight = false
    @State var isRemoved = false

    var width: Double {
        height * 0.72
    }

    var base: RGB {
        RGB(hex: Self.colors[color]) ?? RGB(red: 0.2, green: 0.7, blue: 0.6)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            FilamentGlow(color: Color(base), isActive: layer < Self.count).frame(width: width, height: height)
            Ellipse().fill(Color.app(.well)).frame(width: width * 1.25, height: width * 0.36)
            ZStack(alignment: .bottom) {
                ForEach(0 ..< Self.count, id: \.self) { index in
                    if index < layer {
                        Ellipse().fill(shade(index))
                            .frame(width: diameter(index), height: diameter(index) * 0.27)
                            .offset(y: rise(index))
                    }
                }
                if layer > 0 {
                    // The inside of the vase, seen from above.
                    Ellipse().fill(Color(base.scaled(0.38)))
                        .frame(width: diameter(layer - 1) * 0.86, height: diameter(layer - 1) * 0.22)
                        .offset(y: rise(layer - 1) - diameter(layer - 1) * 0.025)
                }
            }
            .opacity(isRemoved ? 0 : 1)
            .offset(y: isRemoved ? -height * 0.12 : 0)
            nozzle
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityHidden(true)
        .task { await run() }
    }

    var nozzle: some View {
        let current = min(max(layer, 1), Self.count) - 1
        let isWorking = layer < Self.count && !isRemoved
        return VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 4).fill(Color.app(.muted)).frame(width: 26, height: 20)
            RoundedRectangle(cornerRadius: 2).fill(Color(filament: "D9A441")).frame(width: 10, height: 9)
        }
        .offset(
            x: isWorking ? (isRight ? 0.36 : -0.36) * diameter(current) : 0,
            y: isWorking ? rise(current) - diameter(current) * 0.17 : -height,
        )
        .opacity(isWorking ? 1 : 0)
    }

    /// Prints three vases. The last one stays.
    func run() async {
        if reduceMotion {
            layer = Self.count
            return
        }
        for next in Self.colors.indices {
            color = next
            layer = 0
            isRemoved = false
            for index in 1 ... Self.count {
                withAnimation(.linear(duration: 0.1)) {
                    layer = index
                    isRight.toggle()
                }
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return }
            }
            guard next < Self.colors.count - 1 else { return }
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            withAnimation(.easeIn(duration: 0.35)) { isRemoved = true }
            try? await Task.sleep(for: .milliseconds(450))
        }
    }

    func rise(_ index: Int) -> Double {
        -width * 0.06 - Double(index) / Double(Self.count) * height * 0.78
    }

    /// The profile of the vase: a round body, a thin neck and a wide edge.
    func diameter(_ index: Int) -> Double {
        let points = [(0.0, 0.52), (0.34, 0.92), (0.78, 0.42), (1.0, 0.64)]
        let place = Double(index) / Double(Self.count - 1)
        let end = points.firstIndex { $0.0 >= place && $0.0 > 0 } ?? points.count - 1
        let (from, to) = (points[end - 1], points[end])
        let part = (1 - cos((place - from.0) / (to.0 - from.0) * Double.pi)) / 2
        return width * (from.1 + (to.1 - from.1) * part)
    }

    /// The light on a surface with ribs. The ribs turn with the height, so they make a spiral.
    func shade(_ index: Int) -> LinearGradient {
        let stops = (0 ... 16).map { step in
            let place = Double(step) / 16
            let angle = asin(place * 2 - 1)
            let rib = sin(angle * 6 + Double(index) * 0.24)
            let light = 0.52 + 0.48 * cos(angle + 0.6) + 0.17 * rib
            return Gradient.Stop(color: Color(base.scaled(light)), location: place)
        }
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }
}

extension RGB {
    /// The color in more or less light. More than 1 goes to white.
    func scaled(_ light: Double) -> RGB {
        func channel(_ value: Double) -> Double {
            light <= 1 ? value * max(light, 0) : value + (1 - value) * min(light - 1, 1)
        }
        return RGB(red: channel(red), green: channel(green), blue: channel(blue))
    }
}
