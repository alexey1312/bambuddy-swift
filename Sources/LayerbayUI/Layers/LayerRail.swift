#if os(iOS) || os(macOS)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The place of each layer on the slider. The first layer is at the bottom, as on the plate.
    struct RailTrack: Equatable {
        /// The handle has space above the last layer and below the first one.
        static let edge = 18.0

        let count: Int
        let height: Double

        private var span: Double {
            max(height - Self.edge * 2, 1)
        }

        func place(of layer: Double) -> Double {
            height - Self.edge - (layer - 1) / Double(max(count - 1, 1)) * span
        }

        func layer(at place: Double) -> Double {
            limit(1 + (height - Self.edge - place) / span * Double(count - 1))
        }

        func move(_ layer: Double, by distance: Double, isFine: Bool) -> Double {
            limit(layer - distance / span * Double(count - 1) * (isFine ? 0.18 : 1))
        }

        private func limit(_ layer: Double) -> Double {
            min(max(layer, 1), Double(max(count, 1)))
        }
    }

    /// One movement of a finger on the slider. The finger does not need to be on the handle.
    struct RailDrag: Equatable {
        /// So far to the left, the layers go slowly.
        static let fine = 56.0

        let start: CGPoint
        private var last: Double
        private var way = 0.0
        private(set) var layer: Double
        private(set) var isFine = false

        init(start: CGPoint, layer: Int) {
            self.start = start
            last = start.y
            self.layer = Double(layer)
        }

        /// A short touch goes to its place. A movement starts from the selected layer.
        var isTap: Bool {
            way <= 4
        }

        mutating func move(to point: CGPoint, _ track: RailTrack) {
            isFine = start.x - point.x > Self.fine
            layer = track.move(layer, by: point.y - last, isFine: isFine)
            last = point.y
            way = max(way, abs(point.y - start.y), abs(point.x - start.x))
        }
    }

    /// The slider for the layers, and a map of the print.
    /// A bar shows how much plastic its layers have, and of which type or filament. A thin line shows the supports.
    struct LayerRail: View {
        static let width = 92.0
        private static let bar = 34.0
        private static let step = 4.0

        let store: LayersStore
        let plan: LayerPlan
        @State var drag: RailDrag?
        @GestureState var isHeld = false
        @Environment(\.colorScheme) var scheme

        var state: LayersState {
            store.state
        }

        var body: some View {
            GeometryReader { proxy in
                let track = RailTrack(count: state.count, height: proxy.size.height)
                Canvas { context, size in draw(&context, size, track) }
                    .contentShape(Rectangle())
                    .gesture(gesture(track))
            }
            .frame(width: Self.width)
            .accessibilityRepresentation {
                Slider(
                    value: Binding(get: { Double(state.layer) }, set: { send($0) }),
                    in: 1 ... Double(max(state.count, 2)),
                )
                .accessibilityLabel(Text(L("Layer")))
                .accessibilityValue(Text(LayerControls.text(state)))
                .accessibilityAdjustableAction { direction in
                    store.send(.step(direction == .increment ? 1 : -1))
                }
            }
            .overlay(alignment: .topTrailing) {
                if isHeld, drag?.isFine == true {
                    Text(L("Slow")).role(.small)
                        .padding(.horizontal, Space.small).padding(.vertical, Space.tiny)
                        .background(Color.app(.base)).clipShape(Capsule())
                        .accessibilityHidden(true)
                }
            }
        }

        private func gesture(_ track: RailTrack) -> some Gesture {
            DragGesture(minimumDistance: 0)
                .updating($isHeld) { _, isHeld, _ in isHeld = true }
                .onChanged { value in
                    // The system can cancel a gesture without an end.
                    var next = drag?.start == value.startLocation
                        ? drag ?? RailDrag(start: value.startLocation, layer: state.layer)
                        : RailDrag(start: value.startLocation, layer: state.layer)
                    next.move(to: value.location, track)
                    drag = next
                    if !next.isTap {
                        send(next.layer)
                    }
                }
                .onEnded { value in
                    if drag?.isTap != false {
                        send(track.layer(at: value.startLocation.y))
                    }
                    drag = nil
                }
        }

        private func send(_ layer: Double) {
            let layer = Int(layer.rounded())
            if layer != state.layer {
                store.send(.setLayer(layer))
            }
        }

        // MARK: Drawing

        /// The colors in one bar, with the hidden ones in gray.
        private var colors: [Color] {
            let quiet = Color.app(.divider)
            return switch state.coloring {
            case .kind: LineKind.allCases.map {
                    state.hiddenKinds.contains($0) ? quiet : Color($0.color(in: scheme))
                }
            case .filament: plan.filaments.map {
                    state.hiddenFilaments.contains($0.id) ? quiet : Color(filament: $0.color)
                }
            }
        }

        /// The mean plastic of the layers in each bar.
        private func bars(_ count: Int, _ parts: Int) -> [[Float]] {
            let values = state.coloring == .kind ? plan.amounts.kinds : plan.amounts.filaments
            let layers = plan.layers.count
            return (0 ..< count).map { bar in
                let first = bar * layers / count
                let end = max((bar + 1) * layers / count, first + 1)
                var sums = [Float](repeating: 0, count: parts)
                for layer in first ..< end {
                    for part in 0 ..< parts {
                        sums[part] += values[layer * parts + part]
                    }
                }
                return sums.map { $0 / Float(end - first) }
            }
        }

        private func draw(_ context: inout GraphicsContext, _ size: CGSize, _ track: RailTrack) {
            let colors = colors
            let bottom = size.height - RailTrack.edge, right = size.width - Space.small
            let height = size.height - RailTrack.edge * 2
            let count = min(max(Int(height / Self.step), 1), plan.layers.count)
            let bars = bars(count, colors.count)
            // Some very full layers must not make all others short.
            let sums = bars.map { $0.reduce(0, +) }
            let full = max(sums.sorted()[count * 95 / 100], 0.001)
            let pitch = height / Double(count)
            let thick = max(min(pitch * 0.62, 10), 1)
            let handle = track.place(of: Double(state.layer))
            for (index, parts) in bars.enumerated() where sums[index] > 0 {
                let middle = bottom - (Double(index) + 0.5) * pitch
                let length = 8 + (Self.bar - 8) * Double(min(sums[index] / full, 1))
                context.opacity = middle >= handle - pitch / 2 ? 1 : 0.35
                var end = right
                for (part, amount) in parts.enumerated() where amount > 0 {
                    let width = length * Double(amount / sums[index])
                    context.fill(
                        Path(CGRect(x: end - width, y: middle - thick / 2, width: width, height: thick)),
                        with: .color(colors[part]),
                    )
                    end -= width
                }
            }
            context.opacity = 1
            for range in plan.supports {
                let top = track.place(of: Double(range.upperBound + 1)),
                    low = track.place(of: Double(range.lowerBound + 1))
                let line = CGRect(x: right - Self.bar - 6, y: top, width: 3, height: max(low - top, 3))
                context.fill(
                    Path(roundedRect: line, cornerRadius: 1.5),
                    with: .color(Color(LineKind.support.color(in: scheme))),
                )
            }
            drawHandle(&context, right, handle)
        }

        private func drawHandle(_ context: inout GraphicsContext, _ right: Double, _ place: Double) {
            let ink = GraphicsContext.Shading.color(Color.app(.text))
            context.fill(Path(CGRect(x: 40, y: place - 1, width: right - 40, height: 2)), with: ink)
            let size = isHeld ? CGSize(width: 46, height: 32) : CGSize(width: 42, height: 28)
            let box = CGRect(x: 0, y: place - size.height / 2, width: size.width, height: size.height)
            context.fill(Path(roundedRect: box, cornerRadius: size.height / 2), with: ink)
            var arrows = Path()
            for side in [-1.0, 1] {
                arrows.move(to: CGPoint(x: box.midX - 4.5, y: place + side * 3))
                arrows.addLine(to: CGPoint(x: box.midX, y: place + side * 7.5))
                arrows.addLine(to: CGPoint(x: box.midX + 4.5, y: place + side * 3))
            }
            context.stroke(
                arrows, with: .color(Color.app(.base)), style: StrokeStyle(
                    lineWidth: 2,
                    lineCap: .round,
                    lineJoin: .round,
                ),
            )
        }
    }
#endif
