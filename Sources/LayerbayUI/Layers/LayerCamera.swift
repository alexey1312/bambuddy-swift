#if os(iOS) || os(macOS)
    import BambuddyCore
    import Foundation
    import simd

    /// The place from which a person looks at the plate. The unit is mm, and the picture has no perspective.
    struct LayerCamera: Equatable {
        /// The turn around the vertical axis, in radians.
        var turn = 0.5
        /// The height of the eye, in radians. A quarter turn looks from above.
        var tilt = 0.45
        /// The part of the picture that the model fills. 1 shows it all.
        var zoom = 1.0
        /// The move of the model in points.
        var shift = SIMD2(0.0, 0.0)

        static let model = LayerCamera()
        static let above = LayerCamera(turn: 0, tilt: .pi / 2)
        static let zooms = 0.6 ... 60.0
        static let tilts = 0.02 ... .pi / 2

        /// The direction to the eye.
        var eye: SIMD3<Double> {
            SIMD3(-sin(turn) * cos(tilt), -cos(turn) * cos(tilt), sin(tilt))
        }

        var right: SIMD3<Double> {
            SIMD3(cos(turn), -sin(turn), 0)
        }

        var up: SIMD3<Double> {
            cross(eye, right)
        }

        mutating func rotate(_ move: SIMD2<Double>) {
            turn += move.x * 0.008
            tilt = min(max(tilt + move.y * 0.008, Self.tilts.lowerBound), Self.tilts.upperBound)
        }

        /// Changes the size and keeps the point below the fingers in its place. The center of the picture is zero.
        mutating func zoom(by factor: Double, at point: SIMD2<Double>) {
            let next = min(max(zoom * factor, Self.zooms.lowerBound), Self.zooms.upperBound)
            shift = point - (point - shift) * (next / zoom)
            zoom = next
        }

        static func between(_ start: LayerCamera, _ end: LayerCamera, _ part: Double) -> LayerCamera {
            // The short way around the axis.
            let turn = remainder(end.turn - start.turn, 2 * .pi)
            return LayerCamera(
                turn: start.turn + turn * part, tilt: start.tilt + (end.tilt - start.tilt) * part,
                zoom: start.zoom * pow(end.zoom / start.zoom, part),
                shift: start.shift + (end.shift - start.shift) * part,
            )
        }
    }

    /// The camera for one picture: its size, and the box that must be visible.
    struct LayerFrame {
        var camera: LayerCamera
        /// The size of the picture and the free space at its edges, in points.
        var size: SIMD2<Double>
        var insets = Insets()
        var box: Box

        struct Insets: Equatable {
            var top = 0.0, left = 0.0, bottom = 0.0, right = 0.0
        }

        struct Box: Equatable {
            var low, high: SIMD3<Double>

            init(_ plan: LayerPlan, top: Double) {
                low = SIMD3(plan.area.minX, plan.area.minY, 0)
                high = SIMD3(plan.area.maxX, plan.area.maxY, max(top, 0.2))
            }

            var center: SIMD3<Double> {
                (low + high) / 2
            }
        }

        /// The points on the screen for one mm.
        var scale: Double {
            let half = (box.high - box.low) / 2
            func extent(_ axis: SIMD3<Double>) -> Double {
                abs(axis.x) * half.x + abs(axis.y) * half.y + abs(axis.z) * half.z
            }
            let free = SIMD2(
                max(size.x - insets.left - insets.right, 40), max(size.y - insets.top - insets.bottom, 40),
            )
            let fit = min(free.x / 2 / max(extent(camera.right), 1), free.y / 2 / max(extent(camera.up), 1))
            return fit * 0.9 * camera.zoom
        }

        /// From mm to the space of the graphics processor.
        var matrix: simd_float4x4 {
            let scale = scale
            let toClip = SIMD2(2 * scale / size.x, 2 * scale / size.y)
            // The middle of the free space, not of the picture.
            let offset = SIMD2(
                ((insets.left - insets.right) / 2 + camera.shift.x) * 2 / size.x,
                ((insets.bottom - insets.top) / 2 + camera.shift.y) * 2 / size.y,
            )
            // The largest plate is less than 700 mm wide.
            let depth = -1.0 / 2000
            func row(_ axis: SIMD3<Double>, _ factor: Double, _ move: Double) -> SIMD4<Float> {
                let axis = axis * factor
                return SIMD4(Float(axis.x), Float(axis.y), Float(axis.z), Float(move - dot(axis, box.center)))
            }
            return simd_float4x4(rows: [
                row(camera.right, toClip.x, offset.x), row(camera.up, toClip.y, offset.y),
                row(camera.eye, depth, 0.5), SIMD4(0, 0, 0, 1),
            ])
        }
    }
#endif
