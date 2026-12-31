#if os(macOS)
    import BambuddyAPI
    @testable import BambuddyCore
    @testable import BambuddyDemo
    import Foundation
    import ImageIO
    import LayerbayDesign
    @testable import LayerbayUI
    import Metal
    import Testing

    /// The pictures of the graphics processor. A Mac without one, for example a virtual machine, skips them.
    @MainActor
    @Suite("Pictures of the layers", .enabled(if: MTLCreateSystemDefaultDevice() != nil))
    struct LayerPictureTests {
        private static let size = SIMD2(360.0, 480.0)

        private func plan() throws -> LayerPlan {
            let text = DemoGCode.text(DemoContent.tray, plate: 1)
            return try GCodeReader.read(Data(text.utf8))
        }

        /// The number of pixels with about this color.
        private func count(_ image: CGImage, near hex: String, _ distance: Double = 0.16) throws -> Int {
            let color = try #require(RGB(hex: hex))
            let data = try #require(image.dataProvider?.data as Data?)
            return stride(from: 0, to: data.count, by: 4).count { place in
                let (blue, green, red) = (Double(data[place]), Double(data[place + 1]), Double(data[place + 2]))
                return abs(red / 255 - color.red) < distance && abs(green / 255 - color.green) < distance
                    && abs(blue / 255 - color.blue) < distance
            }
        }

        private func draw(_ name: String, _ scene: LayerScene) throws -> CGImage {
            let renderer = try #require(LayerRenderer())
            let camera = scene.look == .model ? LayerCamera.model : .above
            let frame = LayerFrame(
                camera: camera, size: Self.size, box: .init(scene.plan, top: scene.plan.layers.last?.top ?? 0),
            )
            let image = try #require(renderer.picture(scene, frame, pixels: 2))
            if let folder = ProcessInfo.processInfo.environment["RENDER_SCREENS"] {
                let file = URL(filePath: folder).appending(path: "layers-\(name).png")
                let target = try #require(CGImageDestinationCreateWithURL(
                    file as CFURL,
                    "public.png" as CFString,
                    1,
                    nil,
                ))
                CGImageDestinationAddImage(target, image, nil)
                #expect(CGImageDestinationFinalize(target))
            }
            return image
        }

        @Test("The size of a line is the same in Swift and in the shader")
        func layout() {
            #expect(MemoryLayout<PlasticLine>.stride == 14)
            #expect(LineColor.allCases.map(\.rawValue) == LineKind.allCases.map { Int($0.rawValue) })
        }

        @Test("The model has its walls and its supports, in both themes", arguments: [false, true])
        func model(isDark: Bool) throws {
            let plan = try plan()
            let image = try draw(isDark ? "model-dark" : "model", LayerScene(
                plan: plan, layer: plan.layers.count - 1, isDark: isDark,
            ))
            #expect(try count(image, near: isDark ? LineColor.outerWall.dark : LineColor.outerWall.light) > 8000)
            #expect(try count(image, near: isDark ? LineColor.support.dark : LineColor.support.light) > 3000)
        }

        @Test("A hidden type is not in the picture")
        func hidden() throws {
            let plan = try plan()
            var scene = LayerScene(plan: plan, layer: plan.layers.count - 1)
            scene.hiddenKinds = [.support, .supportInterface]
            let image = try draw("hidden", scene)
            #expect(try count(image, near: LineColor.support.light, 0.08) < 100)
        }

        @Test("The first layer shows only itself from above")
        func first() throws {
            let image = try draw("first", LayerScene(plan: plan(), layer: 0, look: .layer))
            #expect(try count(image, near: LineColor.bottomSurface.light) > 20000)
            #expect(try count(image, near: LineColor.infill.light, 0.08) == 0)
        }

        @Test("A lower layer shows the infill, and the filaments have their own colors")
        func filament() throws {
            let plan = try plan()
            let middle = try draw("middle", LayerScene(plan: plan, layer: 40))
            #expect(try count(middle, near: LineColor.infill.light) > 500)
            let colored = try draw("filament", LayerScene(
                plan: plan, layer: plan.layers.count - 1, coloring: .filament,
            ))
            #expect(try count(colored, near: "FF853D") > 5000)
        }

        /// Reads a G-code of the person who runs the test: `LAYERS_GCODE=<file> swift test --filter LayerPicture`.
        @Test("A file from the disk", .enabled(if: ProcessInfo.processInfo.environment["LAYERS_GCODE"] != nil))
        func file() throws {
            let path = try #require(ProcessInfo.processInfo.environment["LAYERS_GCODE"])
            let plan = try GCodeReader.read(URL(filePath: path))
            let renderer = try #require(LayerRenderer())
            for (name, look, layer) in [
                ("own-model", LayersState.Look.model, plan.layers.count - 1), (
                    "own-half",
                    .model,
                    plan.layers.count / 2
                ),
                ("own-first", .layer, 0),
            ] {
                for coloring in LayersState.Coloring.allCases {
                    let scene = LayerScene(plan: plan, layer: layer, look: look, coloring: coloring)
                    _ = try draw("\(name)-\(coloring.rawValue)", scene)
                    let frame = LayerFrame(
                        camera: look == .model ? .model : .above, size: SIMD2(402, 580),
                        box: .init(plan, top: plan.layers.last?.top ?? 0),
                    )
                    _ = renderer.picture(scene, frame, pixels: 3)
                    let start = ContinuousClock.now
                    for _ in 0 ..< 10 { _ = renderer.picture(scene, frame, pixels: 3) }
                    print("\(name) \(coloring): \((ContinuousClock.now - start) / 10) for one picture")
                }
            }
        }
    }
#endif
