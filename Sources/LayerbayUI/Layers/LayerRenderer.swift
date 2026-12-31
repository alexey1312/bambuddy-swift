#if os(iOS) || os(macOS)
    import BambuddyCore
    import CoreGraphics
    import LayerbayDesign
    import Metal
    import simd

    /// What the picture shows.
    struct LayerScene: Equatable {
        var plan: LayerPlan
        /// The number of the highest visible layer. The first one is 0.
        var layer: Int
        var look = LayersState.Look.model
        var coloring = LayersState.Coloring.kind
        var hiddenKinds: Set<LineKind> = []
        var hiddenFilaments: Set<Int> = []
        var isDark = false
    }

    /// Draws the lines of a plan. It does not copy them: the graphics processor reads the memory of the plan.
    @MainActor
    final class LayerRenderer {
        static let samples = 4
        static let colorFormat = MTLPixelFormat.bgra8Unorm
        static let depthFormat = MTLPixelFormat.depth32Float
        /// The layers below the selected one with all their lines. Deeper lines are not visible through the infill.
        private static let complete = 15

        /// The layout is the same in the shader.
        private struct Scene {
            var matrix: simd_float4x4
            var eye: SIMD4<Float>
            var scale: Float
            var layers: Float
            var hasList: UInt32
            var byFilament: UInt32
        }

        let device: any MTLDevice
        private let queue: any MTLCommandQueue
        private let beads: any MTLRenderPipelineState
        private let flat: any MTLRenderPipelineState
        private let depth: any MTLDepthStencilState

        private var plan: LayerPlan?
        private var lines: (any MTLBuffer)?
        private var list: (any MTLBuffer)?
        private var plate: (buffer: any MTLBuffer, triangles: Int, lines: Int, isDark: Bool)?

        /// nil when the device has no graphics processor for Metal.
        init?() {
            guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
                  let library = try? device.makeLibrary(source: LayerShader.source, options: nil)
            else { return nil }
            func pipeline(_ name: String) -> (any MTLRenderPipelineState)? {
                let description = MTLRenderPipelineDescriptor()
                description.vertexFunction = library.makeFunction(name: name + "Vertex")
                description.fragmentFunction = library.makeFunction(name: name + "Fragment")
                description.colorAttachments[0].pixelFormat = Self.colorFormat
                description.depthAttachmentPixelFormat = Self.depthFormat
                description.rasterSampleCount = Self.samples
                return try? device.makeRenderPipelineState(descriptor: description)
            }
            let order = MTLDepthStencilDescriptor()
            order.depthCompareFunction = .lessEqual
            order.isDepthWriteEnabled = true
            guard let beads = pipeline("bead"), let flat = pipeline("flat"),
                  let depth = device.makeDepthStencilState(descriptor: order)
            else { return nil }
            self.device = device
            self.queue = queue
            self.beads = beads
            self.flat = flat
            self.depth = depth
        }

        // MARK: Memory

        private func prepare(_ scene: LayerScene) {
            if plan != scene.plan {
                plan = scene.plan
                let store = scene.plan.lines
                #if targetEnvironment(simulator)
                    // The graphics driver of the simulator is a different process. It cannot read this memory.
                    lines = device.makeBuffer(bytes: store.memory, length: store.size, options: .storageModeShared)
                #else
                    lines = device.makeBuffer(
                        bytesNoCopy: store.memory, length: store.size, options: .storageModeShared, deallocator: nil,
                    )
                #endif
                let numbers = scene.plan.outside.lines
                list = numbers.isEmpty ? nil : device.makeBuffer(
                    bytes: numbers, length: numbers.count * MemoryLayout<UInt32>.stride, options: .storageModeShared,
                )
                plate = nil
            }
            if plate?.isDark != scene.isDark {
                plate = makePlate(scene)
            }
        }

        private func makePlate(_ scene: LayerScene) -> (any MTLBuffer, Int, Int, Bool)? {
            let area = scene.plan.area
            let plate = scene.plan.plate ?? LayerPlan.Area(
                minX: area.minX - 20, minY: area.minY - 20, maxX: area.maxX + 20, maxY: area.maxY + 20,
            )
            var points: [Float] = []
            func add(_ x: Double, _ y: Double, _ z: Double, _ color: SIMD4<Float>) {
                points += [Float(x), Float(y), Float(z), color.x, color.y, color.z, color.w]
            }
            let ground = Self.color(ColorToken.well, scene.isDark), grid = Self.color(ColorToken.divider, scene.isDark)
            for (x, y) in [
                (plate.minX, plate.minY), (plate.maxX, plate.minY), (plate.minX, plate.maxY),
                (plate.minX, plate.maxY), (plate.maxX, plate.minY), (plate.maxX, plate.maxY),
            ] {
                add(x, y, -0.1, ground)
            }
            let step = 20.0
            var count = 0
            for x in Array(stride(from: plate.minX, through: plate.maxX, by: step)) + [plate.maxX] {
                add(x, plate.minY, -0.05, grid)
                add(x, plate.maxY, -0.05, grid)
                count += 2
            }
            for y in Array(stride(from: plate.minY, through: plate.maxY, by: step)) + [plate.maxY] {
                add(plate.minX, y, -0.05, grid)
                add(plate.maxX, y, -0.05, grid)
                count += 2
            }
            return device.makeBuffer(bytes: points, length: points.count * 4, options: .storageModeShared)
                .map { ($0, 6, count, scene.isDark) }
        }

        private static func color(_ token: ColorToken, _ isDark: Bool) -> SIMD4<Float> {
            color(isDark ? token.dark : token.light)
        }

        private static func color(_ hex: String?) -> SIMD4<Float> {
            let rgb = hex.flatMap(RGB.init(hex:)) ?? RGB(red: 0.6, green: 0.63, blue: 0.66)
            return SIMD4(Float(rgb.red), Float(rgb.green), Float(rgb.blue), 1)
        }

        /// 12 colors for the types and 32 for the filaments. A hidden one has no opacity.
        private static func colors(_ scene: LayerScene) -> [SIMD4<Float>] {
            var result = LineColor.allCases.map { color(scene.isDark ? $0.dark : $0.light) }
            result += (0 ..< 32).map { number in color(scene.plan.filaments.first { $0.id == number }?.color) }
            for kind in scene.hiddenKinds {
                result[Int(kind.rawValue)].w = 0
            }
            for filament in scene.hiddenFilaments where filament < 32 {
                result[12 + filament].w = 0
            }
            return result
        }

        static func background(_ isDark: Bool) -> MTLClearColor {
            let color = color(ColorToken.group, isDark)
            return MTLClearColor(red: Double(color.x), green: Double(color.y), blue: Double(color.z), alpha: 1)
        }

        // MARK: Picture

        /// `pixels` is the number of pixels in one point.
        func encode(
            _ scene: LayerScene, _ frame: LayerFrame, pixels: Double, _ pass: MTLRenderPassDescriptor,
            _ commands: any MTLCommandBuffer,
        ) {
            prepare(scene)
            guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
            defer { encoder.endEncoding() }
            encoder.setDepthStencilState(depth)
            let eye = frame.camera.eye
            var values = Scene(
                matrix: frame.matrix, eye: SIMD4(Float(eye.x), Float(eye.y), Float(eye.z), 0),
                scale: Float(frame.scale * pixels), layers: 1, hasList: 0,
                byFilament: scene.coloring == .filament ? 1 : 0,
            )
            encoder.setVertexBytes(&values, length: MemoryLayout<Scene>.stride, index: 2)
            encoder.setFragmentBytes(&values, length: MemoryLayout<Scene>.stride, index: 2)
            if let plate {
                encoder.setRenderPipelineState(flat)
                encoder.setVertexBuffer(plate.buffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: plate.triangles)
                encoder.drawPrimitives(type: .line, vertexStart: plate.triangles, vertexCount: plate.lines)
            }
            guard let lines, scene.plan.layers.indices.contains(scene.layer) else { return }
            encoder.setRenderPipelineState(beads)
            encoder.setVertexBuffer(lines, offset: 0, index: 0)
            // The shader wants a list in each case, also when it does not read it.
            encoder.setVertexBuffer(list ?? lines, offset: 0, index: 1)
            let colors = Self.colors(scene)
            encoder.setVertexBytes(colors, length: colors.count * MemoryLayout<SIMD4<Float>>.stride, index: 3)
            func draw(_ range: Range<Int>) {
                guard !range.isEmpty else { return }
                encoder.drawPrimitives(
                    type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: range.count,
                    baseInstance: range.lowerBound,
                )
            }
            func set(layers: Int, hasList: Bool) {
                values.layers = Float(layers)
                values.hasList = hasList ? 1 : 0
                encoder.setVertexBytes(&values, length: MemoryLayout<Scene>.stride, index: 2)
            }
            guard scene.look == .model else { return draw(scene.plan.range(scene.layer ... scene.layer)) }

            // Without the outer walls, a person looks into the model, so each line can be visible.
            let isOpen = scene.hiddenKinds.contains(.outerWall)
            let first = max(0, scene.layer - Self.complete + 1)
            draw(scene.plan.range(first ... scene.layer))
            guard first > 0 else { return }
            let step = Self.step(scene.plan, frame.scale * pixels)
            set(layers: step, hasList: !isOpen)
            let starts = scene.plan.outside.starts
            if step == 1 {
                draw(isOpen ? scene.plan.range(0 ... first - 1) : 0 ..< starts[first])
            } else {
                // One layer replaces `step` layers: together they are not higher than about one pixel.
                for layer in stride(from: first - 1, through: 0, by: -step) {
                    draw(isOpen ? scene.plan.range(layer ... layer) : starts[layer] ..< starts[layer + 1])
                }
            }
        }

        /// The number of layers in about one pixel.
        private static func step(_ plan: LayerPlan, _ scale: Double) -> Int {
            guard let last = plan.layers.last else { return 1 }
            let layer = last.top / Double(plan.layers.count) * scale
            return min(max(Int(1.25 / max(layer, 0.05)), 1), 8)
        }

        /// A picture without a screen, for the tests.
        func picture(_ scene: LayerScene, _ frame: LayerFrame, pixels: Double) -> CGImage? {
            let (width, height) = (Int(frame.size.x * pixels), Int(frame.size.y * pixels))
            func texture(_ format: MTLPixelFormat, samples: Int) -> (any MTLTexture)? {
                let description = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: format, width: width, height: height, mipmapped: false,
                )
                description.textureType = samples > 1 ? .type2DMultisample : .type2D
                description.sampleCount = samples
                description.usage = .renderTarget
                description.storageMode = samples > 1 ? .private : .shared
                return device.makeTexture(descriptor: description)
            }
            guard let color = texture(Self.colorFormat, samples: Self.samples),
                  let depth = texture(Self.depthFormat, samples: Self.samples),
                  let result = texture(Self.colorFormat, samples: 1), let commands = queue.makeCommandBuffer()
            else { return nil }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = color
            pass.colorAttachments[0].resolveTexture = result
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].storeAction = .multisampleResolve
            pass.colorAttachments[0].clearColor = Self.background(scene.isDark)
            pass.depthAttachment.texture = depth
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 1
            encode(scene, frame, pixels: pixels, pass, commands)
            commands.commit()
            commands.waitUntilCompleted()
            guard commands.error == nil else { return nil }
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            result.getBytes(
                &bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
            )
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            return CGDataProvider(data: Data(bytes) as CFData).flatMap { provider in
                CGImage(
                    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil, shouldInterpolate: false,
                    intent: .defaultIntent,
                )
            }
        }

        func makeCommands() -> (any MTLCommandBuffer)? {
            queue.makeCommandBuffer()
        }
    }
#endif
