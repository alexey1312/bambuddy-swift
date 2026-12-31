#if os(iOS) || os(macOS)
    import BambuddyCore
    import LayerbayDesign
    import MetalKit
    import SwiftUI

    /// Moves the camera and draws a new picture only after a change. So the screen uses no energy when it is quiet.
    @MainActor
    final class LayerStage: NSObject, MTKViewDelegate {
        let renderer: LayerRenderer
        private(set) var camera = LayerCamera.model
        private weak var view: MTKView?
        private var scene: LayerScene?
        private var insets = LayerFrame.Insets()
        private var resets = 0
        /// The camera of the model waits here while the screen shows one layer.
        private var modelCamera = LayerCamera.model
        private var flight: (from: LayerCamera, to: LayerCamera, start: CFTimeInterval)?
        private var growth: CFTimeInterval?

        init(renderer: LayerRenderer) {
            self.renderer = renderer
        }

        func makeView(_ view: MTKView) {
            self.view = view
            view.device = renderer.device
            view.delegate = self
            view.colorPixelFormat = LayerRenderer.colorFormat
            view.depthStencilPixelFormat = LayerRenderer.depthFormat
            view.sampleCount = LayerRenderer.samples
            view.clearDepth = 1
            #if os(iOS) && !targetEnvironment(simulator)
                // The large textures of the edges never leave the graphics processor.
                view.depthStencilStorageMode = .memoryless
                view.multisampleColorAttachmentStorageMode = .memoryless
            #endif
            (view.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            rest()
        }

        func show(_ next: LayerScene, insets: LayerFrame.Insets, resets: Int, moves: Bool) {
            let old = scene
            scene = next
            if old?.plan != next.plan {
                camera = next.look == .model ? .model : .above
                modelCamera = .model
                flight = nil
                growth = moves && next.look == .model ? CACurrentMediaTime() : nil
            } else if old?.layer != next.layer || old?.look != next.look {
                growth = nil
            }
            if let old, old.plan == next.plan, old.look != next.look {
                if next.look == .layer {
                    modelCamera = flight?.to ?? camera
                }
                move(to: next.look == .layer ? .above : modelCamera, moves)
            } else if self.resets != resets {
                move(to: next.look == .layer ? .above : .model, moves)
            }
            self.resets = resets
            self.insets = insets
            if view?.clearColor.red != LayerRenderer.background(next.isDark).red {
                view?.clearColor = LayerRenderer.background(next.isDark)
            }
            refresh()
        }

        // MARK: Gestures

        /// The model turns. One layer moves, because a turn hides it.
        func drag(_ move: SIMD2<Double>) {
            flight = nil
            if scene?.look == .layer {
                camera.shift += SIMD2(move.x, -move.y)
            } else {
                camera.rotate(move)
            }
            refresh()
        }

        func pan(_ move: SIMD2<Double>) {
            flight = nil
            camera.shift += SIMD2(move.x, -move.y)
            refresh()
        }

        /// `point` is in the view, and its zero is the upper left corner.
        func zoom(by factor: Double, at point: CGPoint) {
            guard let view, factor > 0, factor.isFinite else { return }
            flight = nil
            let size = view.bounds.size
            let middle = SIMD2(
                (size.width + insets.left - insets.right) / 2, (size.height + insets.top - insets.bottom) / 2,
            )
            camera.zoom(by: factor, at: SIMD2(point.x - middle.x, middle.y - point.y))
            refresh()
        }

        func reset(moves: Bool) {
            move(to: scene?.look == .layer ? .above : .model, moves)
            refresh()
        }

        // MARK: Time

        private func move(to next: LayerCamera, _ moves: Bool) {
            if moves {
                flight = (camera, next, CACurrentMediaTime())
            } else {
                flight = nil
                camera = next
            }
        }

        private func refresh() {
            if flight != nil || growth != nil {
                view?.enableSetNeedsDisplay = false
                view?.isPaused = false
            } else {
                #if os(iOS)
                    view?.setNeedsDisplay()
                #else
                    view?.needsDisplay = true
                #endif
            }
        }

        private func rest() {
            view?.isPaused = true
            view?.enableSetNeedsDisplay = true
        }

        /// Starts fast and ends slowly.
        private static func ease(_ part: Double) -> Double {
            1 - pow(1 - min(max(part, 0), 1), 3)
        }

        func draw(in view: MTKView) {
            guard var scene, view.bounds.width > 1, view.bounds.height > 1 else { return }
            let time = CACurrentMediaTime()
            if let flight {
                let part = (time - flight.start) / Motion.layer
                camera = .between(flight.from, flight.to, Self.ease(part))
                if part >= 1 { self.flight = nil }
            }
            if let growth {
                let part = (time - growth) / Motion.grow
                scene.layer = Int(Double(scene.layer) * Self.ease(part))
                if part >= 1 { self.growth = nil }
            }
            if flight == nil, growth == nil, !view.isPaused {
                rest()
            }
            guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
                  let commands = renderer.makeCommands()
            else { return }
            let frame = LayerFrame(
                camera: camera, size: SIMD2(view.bounds.width, view.bounds.height), insets: insets,
                box: .init(scene.plan, top: scene.look == .layer ? 0 : scene.plan.layers.last?.top ?? 0),
            )
            renderer.encode(scene, frame, pixels: view.drawableSize.width / view.bounds.width, pass, commands)
            commands.present(drawable)
            commands.commit()
        }

        func mtkView(_: MTKView, drawableSizeWillChange _: CGSize) {
            refresh()
        }
    }

    /// The drawing of the layers as a view of SwiftUI.
    struct LayerCanvas {
        let renderer: LayerRenderer
        let scene: LayerScene
        var insets = LayerFrame.Insets()
        /// A new number shows the complete model again.
        var resets = 0
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        @MainActor func makeCoordinator() -> LayerStage {
            LayerStage(renderer: renderer)
        }

        @MainActor func update(_ stage: LayerStage) {
            stage.show(scene, insets: insets, resets: resets, moves: !reduceMotion)
        }
    }

    #if os(iOS)
        extension LayerCanvas: UIViewRepresentable {
            func makeUIView(context: Context) -> LayerTouchView {
                let view = LayerTouchView(stage: context.coordinator)
                context.coordinator.makeView(view)
                return view
            }

            func updateUIView(_: LayerTouchView, context: Context) {
                update(context.coordinator)
            }
        }

        /// One finger turns the model, two fingers move and enlarge it, and a double tap shows it all.
        final class LayerTouchView: MTKView, UIGestureRecognizerDelegate {
            private let stage: LayerStage

            init(stage: LayerStage) {
                self.stage = stage
                super.init(frame: .zero, device: nil)
                let turn = UIPanGestureRecognizer(target: self, action: #selector(turn(_:)))
                turn.maximumNumberOfTouches = 1
                turn.allowedScrollTypesMask = []
                let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
                pan.minimumNumberOfTouches = 2
                // The trackpad of an iPad.
                pan.allowedScrollTypesMask = .continuous
                let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:)))
                let tap = UITapGestureRecognizer(target: self, action: #selector(tap(_:)))
                tap.numberOfTapsRequired = 2
                for recognizer in [turn, pan, pinch, tap] {
                    recognizer.delegate = self
                    addGestureRecognizer(recognizer)
                }
            }

            @available(*, unavailable)
            required init(coder _: NSCoder) {
                fatalError("The view has no file.")
            }

            private func take(_ recognizer: UIPanGestureRecognizer) -> SIMD2<Double> {
                let move = recognizer.translation(in: self)
                recognizer.setTranslation(.zero, in: self)
                return SIMD2(move.x, move.y)
            }

            @objc private func turn(_ recognizer: UIPanGestureRecognizer) {
                stage.drag(take(recognizer))
            }

            @objc private func pan(_ recognizer: UIPanGestureRecognizer) {
                stage.pan(take(recognizer))
            }

            @objc private func pinch(_ recognizer: UIPinchGestureRecognizer) {
                stage.zoom(by: recognizer.scale, at: recognizer.location(in: self))
                recognizer.scale = 1
            }

            @objc private func tap(_: UITapGestureRecognizer) {
                stage.reset(moves: !UIAccessibility.isReduceMotionEnabled)
            }

            func gestureRecognizer(
                _ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith two: UIGestureRecognizer,
            ) -> Bool {
                one.view === self && two.view === self
            }
        }
    #else
        extension LayerCanvas: NSViewRepresentable {
            func makeNSView(context: Context) -> LayerMouseView {
                let view = LayerMouseView(stage: context.coordinator)
                context.coordinator.makeView(view)
                return view
            }

            func updateNSView(_: LayerMouseView, context: Context) {
                update(context.coordinator)
            }
        }

        /// The mouse turns the model, two fingers move it, and a wheel or a pinch enlarges it.
        final class LayerMouseView: MTKView {
            private let stage: LayerStage

            init(stage: LayerStage) {
                self.stage = stage
                super.init(frame: .zero, device: nil)
            }

            @available(*, unavailable)
            required init(coder _: NSCoder) {
                fatalError("The view has no file.")
            }

            private func place(_ event: NSEvent) -> CGPoint {
                let point = convert(event.locationInWindow, from: nil)
                return CGPoint(x: point.x, y: isFlipped ? point.y : bounds.height - point.y)
            }

            override func mouseDown(with event: NSEvent) {
                if event.clickCount == 2 {
                    stage.reset(moves: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
                }
            }

            override func mouseDragged(with event: NSEvent) {
                stage.drag(SIMD2(event.deltaX, event.deltaY))
            }

            override func rightMouseDragged(with event: NSEvent) {
                stage.pan(SIMD2(event.deltaX, event.deltaY))
            }

            override func scrollWheel(with event: NSEvent) {
                if event.hasPreciseScrollingDeltas {
                    stage.pan(SIMD2(event.scrollingDeltaX, event.scrollingDeltaY))
                } else {
                    stage.zoom(by: pow(1.1, event.scrollingDeltaY), at: place(event))
                }
            }

            override func magnify(with event: NSEvent) {
                stage.zoom(by: 1 + event.magnification, at: place(event))
            }
        }
    #endif
#endif
