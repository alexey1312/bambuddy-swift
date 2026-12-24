#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The scene of the tour. One vase stays on the stage and goes from place to place.
    struct TourStage: View {
        static let size = CGSize(width: 320, height: 300)
        static let vase = 220.0
        /// The model has no color before it has a filament.
        static let gray = "A9B2B9"
        static let teal = "22B69E"

        let page: TourPage
        let isPaused: Bool
        let onPause: () -> Void
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @State var layer: Int
        @State var isRight = false

        init(page: TourPage, isPaused: Bool, onPause: @escaping () -> Void) {
            self.page = page
            self.isPaused = isPaused
            self.onPause = onPause
            _layer = State(initialValue: page == .printers ? 0 : VaseLayers.count)
        }

        /// A still picture of a print is two thirds ready.
        func start(_ page: TourPage) {
            layer = page != .printers ? VaseLayers.count : reduceMotion ? VaseLayers.count * 2 / 3 : 0
        }

        /// The place of the foot of the vase: from the center, and from the bottom of the stage.
        struct Place {
            var x = 0.0
            var y = 0.0
            var scale = 1.0
        }

        var place: Place {
            switch page {
            case .welcome: Place(y: 40)
            case .models: Place(y: 84, scale: 0.6)
            case .queue: Place(x: -112, y: 222, scale: 0.24)
            case .printers: Place(y: 76, scale: 0.78)
            case .filament: Place(x: 98, y: 58, scale: 0.5)
            case .history: Place(x: 92, y: 56, scale: 0.56)
            case .outside: Place(x: -62, y: 92, scale: 0.17)
            case .start: Place(y: 176, scale: 0.48)
            }
        }

        var shape: VaseLayers {
            VaseLayers(
                layer: layer, color: page == .models || page == .queue ? Self.gray : Self.teal, height: Self.vase,
            )
        }

        var isPrinting: Bool {
            page == .printers && !isPaused
        }

        var body: some View {
            ZStack(alignment: .bottom) {
                glow
                back
                shape
                    .frame(width: Self.vase, height: Self.vase, alignment: .bottom)
                    .scaleEffect(place.scale, anchor: .bottom)
                    .offset(x: place.x, y: -place.y)
                    .accessibilityHidden(true)
                front
            }
            .frame(width: Self.size.width, height: Self.size.height, alignment: .bottom)
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .spring(duration: Motion.grow, bounce: 0.2), value: page)
            .onAppear { start(page) }
            .onChange(of: page) { _, page in start(page) }
            .task(id: isPrinting) { await run() }
        }

        var glow: some View {
            FilamentGlow(color: Color(shape.base), isActive: isPrinting)
                .frame(width: Self.size.width, height: Self.size.height)
                .opacity(page == .welcome || page == .printers ? 1 : 0.35)
        }

        func run() async {
            guard isPrinting, !reduceMotion else { return }
            while !Task.isCancelled {
                if layer >= VaseLayers.count {
                    try? await Task.sleep(for: .seconds(2))
                    if Task.isCancelled { return }
                    layer = 0
                }
                try? await Task.sleep(for: .milliseconds(110))
                if Task.isCancelled { return }
                withAnimation(.linear(duration: 0.1)) {
                    layer += 1
                    isRight.toggle()
                }
            }
        }

        // MARK: Behind the vase

        var back: some View {
            ZStack(alignment: .bottom) {
                switch page {
                case .welcome: plate(width: 200).offset(y: -20)
                case .models: binBack
                case .queue: queue
                case .printers: plate(width: 170).offset(y: -54)
                case .filament: spools
                case .history: shelf
                case .outside: phone
                case .start: way
                }
            }
            .frame(width: Self.size.width, height: Self.size.height, alignment: .bottom)
            .id(page)
            .transition(.opacity)
            .accessibilityHidden(true)
        }

        func plate(width: Double) -> some View {
            Ellipse().fill(Color.app(.well)).frame(width: width, height: width * 0.28)
        }

        var binBack: some View {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: Radius.card).fill(Color.app(.well)).frame(width: 268, height: 130)
                    .offset(y: -56)
                HStack(alignment: .bottom, spacing: 0) {
                    LayerBlock(bulk: 0.3, size: 92)
                    Color.clear.frame(width: 92, height: 1)
                    LayerBlock(bulk: 0.8, size: 92)
                }
                .opacity(0.45)
                .offset(y: -76)
            }
        }

        var queue: some View {
            VStack(spacing: Space.medium) {
                ForEach(0 ..< 3, id: \.self) { index in
                    HStack(spacing: Space.medium) {
                        RoundedRectangle(cornerRadius: Radius.small).fill(Color.app(.well))
                            .frame(width: 52, height: 52).opacity(index == 0 ? 0 : 1)
                        VStack(alignment: .leading, spacing: Space.small) {
                            Capsule().fill(Color.app(index == 0 ? .text : .divider))
                                .frame(width: [110.0, 132, 92][index], height: 9)
                            Capsule().fill(Color.app(.divider)).frame(width: [148.0, 96, 124][index], height: 7)
                        }
                        Spacer(minLength: 0)
                        if index == 0 {
                            IconView(.play).role(.label, .accent)
                        }
                    }
                    .padding(Space.medium)
                    .frame(width: 300, height: 76)
                    .background(Color.app(.base))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                    .overlay { RoundedRectangle(cornerRadius: Radius.large).selectionStroke(index == 0) }
                    .opacity([1, 0.75, 0.45][index])
                }
            }
            .offset(y: -28)
        }

        /// The spool hangs on its stand, and its filament goes in an arc to the head from above.
        var spools: some View {
            ZStack(alignment: .bottom) {
                SpoolStand().fill(Color.app(.divider)).frame(width: 124, height: 96).offset(x: -64, y: -62)
                Capsule().fill(Color.app(.divider)).frame(width: 300, height: 6).offset(y: -58)
                SpoolRing(color: Self.teal, part: 0.72, size: 148, isTurning: true)
                    .overlay {
                        Text(verbatim: "72%").role(.small, .text).lineLimit(1).minimumScaleFactor(0.5)
                            .frame(width: 34)
                    }
                    .offset(x: -64, y: -76)
                FilamentArc().stroke(Color(filament: Self.teal), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: Self.size.width, height: Self.size.height)
                NozzleHead(color: nil).scaleEffect(0.6, anchor: .bottom).offset(x: 98, y: -158)
            }
        }

        var shelf: some View {
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: Space.small) {
                    ForEach(0 ..< 7, id: \.self) { index in
                        TourBar(height: [38.0, 74, 52, 110, 66, 92, 128][index], place: index)
                    }
                }
                .offset(x: -58, y: -61)
                Capsule().fill(Color.app(.divider)).frame(width: 300, height: 6).offset(y: -56)
            }
        }

        var phone: some View {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: Radius.section).fill(Color.app(.well)).frame(width: 196, height: 290)
                RoundedRectangle(cornerRadius: Radius.section).stroke(Color.app(.muted), lineWidth: 3)
                    .frame(width: 196, height: 290)
                Text(verbatim: "9:41").role(.screen, .muted).offset(y: -206)
                RoundedRectangle(cornerRadius: Radius.large).fill(Color.app(.base)).frame(width: 172, height: 78)
                    .offset(y: -74)
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(verbatim: "64%").role(.label, .accent)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.app(.divider)).frame(width: 92, height: 6)
                        Capsule().fill(Color.app(.accent)).frame(width: 59, height: 6)
                    }
                }
                .offset(x: 22, y: -94)
            }
        }

        var way: some View {
            ZStack(alignment: .bottom) {
                plate(width: 118).offset(y: -160)
                HStack(alignment: .top, spacing: 0) {
                    stop(.printers, L("Printer"))
                    stop(.server, "Bambuddy")
                    stop(.layers, Product.name)
                }
                .background(alignment: .top) {
                    // The line goes through the centers of the circles.
                    ZStack {
                        Capsule().fill(Color.app(.divider)).frame(width: 224, height: 4)
                        TourSignal()
                    }
                    .frame(height: 64)
                }
                .frame(width: 336)
                .offset(y: -44)
            }
        }

        func stop(_ icon: Icon, _ name: String) -> some View {
            VStack(spacing: Space.small) {
                IconView(icon).role(.heading, .accent)
                    .frame(width: 64, height: 64)
                    .background(Color.app(.tint))
                    .clipShape(Circle())
                Text(name).role(.small, .muted).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }

        // MARK: In front of the vase

        var front: some View {
            ZStack(alignment: .bottom) {
                switch page {
                case .models:
                    RoundedRectangle(cornerRadius: Radius.large).fill(Color.app(.divider))
                        .frame(width: 292, height: 70)
                        .overlay { Capsule().fill(Color.app(.well)).frame(width: 84, height: 14) }
                        .offset(y: -30)
                        .accessibilityHidden(true)
                case .printers:
                    nozzle
                    control
                case .history:
                    ZStack {
                        Circle().fill(Color.app(.base)).frame(width: 38, height: 38)
                        IconView(.check).role(.value, .accent)
                    }
                    .offset(x: 134, y: -160)
                    .accessibilityHidden(true)
                default: EmptyView()
                }
            }
            .frame(width: Self.size.width, height: Self.size.height, alignment: .bottom)
            .id(page)
            .transition(.opacity)
        }

        var nozzle: some View {
            let current = min(max(layer, 1), VaseLayers.count) - 1
            let isWorking = layer < VaseLayers.count
            return NozzleHead(color: nil).scaleEffect(0.6, anchor: .bottom)
                .offset(
                    x: isWorking ? (isRight ? 0.36 : -0.36) * shape.diameter(current) * place.scale : 0,
                    y: isWorking ? (shape.rise(current) - shape.diameter(current) * 0.1) * place.scale - place.y : -262,
                )
                .accessibilityHidden(true)
        }

        var control: some View {
            HStack(spacing: Space.medium) {
                Text("\(layer * 100 / VaseLayers.count)%").role(.value, isPaused ? .warning : .accent).steadyDigits()
                    .frame(width: 84, alignment: .trailing)
                    .accessibilityHidden(true)
                Button(action: onPause) {
                    HStack(spacing: Space.small) {
                        IconView(isPaused ? .play : .pause)
                        Text(isPaused ? L("Resume") : L("Pause")).lineLimit(1)
                    }
                    .role(.label, .onPrimary)
                    .padding(.horizontal, Space.regular)
                    .frame(minHeight: Target.height)
                    .background(Color.app(.primary))
                    .clipShape(Capsule())
                }
                .pressable()
            }
        }
    }

    /// The two legs that hold the axle of the spool.
    struct SpoolStand: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.midX - 8, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX + 8, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }

    /// The filament from the top of the wound part to the top of the head, on a stage of 320 by 300.
    struct FilamentArc: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.midX - 64, y: rect.maxY - 210))
            path.addCurve(
                to: CGPoint(x: rect.midX + 98, y: rect.maxY - 194),
                control1: CGPoint(x: rect.midX + 10, y: rect.maxY - 210),
                control2: CGPoint(x: rect.midX + 98, y: rect.maxY - 294),
            )
            return path
        }
    }

    /// A bar of the chart that grows one time.
    struct TourBar: View {
        let height: Double
        let place: Int
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @State var isUp = false

        var body: some View {
            RoundedRectangle(cornerRadius: 4).fill(Color.app(.accent).opacity(place == 6 ? 1 : 0.45))
                .frame(width: 16, height: isUp ? height : 6)
                .onAppear {
                    withAnimation(
                        reduceMotion ? nil : .spring(duration: Motion.grow, bounce: 0.3).delay(Double(place) * 0.06),
                    ) { isUp = true }
                }
        }
    }

    /// The data that goes from the printer to the app.
    struct TourSignal: View {
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @State var isFar = false

        var body: some View {
            Circle().fill(Color.app(.accent)).frame(width: 12, height: 12)
                .offset(x: isFar ? 112 : -112)
                .opacity(reduceMotion ? 0 : 1)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: Motion.sweep * 2).repeatForever(autoreverses: false)) {
                        isFar = true
                    }
                }
        }
    }
#endif
