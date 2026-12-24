import LayerbayDesign
import SwiftUI

/// A vase that prints layer by layer. The first screen shows it: this is what the app is about.
struct PrintingVase: View {
    static let count = VaseLayers.count
    static let colors = ["22B69E", "FF853D", "4A7DE8"]
    let height: Double
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var layer = 0
    @State var color = 0
    @State var isRight = false
    @State var isRemoved = false

    var shape: VaseLayers {
        VaseLayers(layer: layer, color: Self.colors[color], height: height)
    }

    var width: Double {
        shape.width
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            FilamentGlow(color: Color(shape.base), isActive: layer < Self.count).frame(width: width, height: height)
            Ellipse().fill(Color.app(.well)).frame(width: width * 1.25, height: width * 0.36)
            shape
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
            x: isWorking ? (isRight ? 0.36 : -0.36) * shape.diameter(current) : 0,
            y: isWorking ? shape.rise(current) - shape.diameter(current) * 0.17 : -height,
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
}

/// The printed layers of the vase, without the plate and the nozzle.
struct VaseLayers: View {
    static let count = 42
    let layer: Int
    let color: String
    let height: Double

    var width: Double {
        height * 0.72
    }

    var base: RGB {
        RGB(hex: color) ?? RGB(red: 0.2, green: 0.7, blue: 0.6)
    }

    var body: some View {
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
