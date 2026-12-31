import BambuddyAPI
import Foundation

/// Writes the G-code of the demo files in the form of Bambu Studio. The shapes are simple, but each layer is complete.
struct DemoGCode {
    private struct Point {
        var x, y: Double
    }

    private static let layer = 0.2
    private static let center = 128.0
    private static let corners = 72
    /// The numbers and the places of the support columns below a wide top.
    private static let columns = 6

    private let object: DemoObject
    private let filaments: [DemoServer.JSON]
    private let used: [Int]
    private let height: Double
    private var text = ""
    private var kind = ""
    private var filament = -1

    /// The G-code of one plate.
    static func text(_ object: DemoObject, plate: Int) -> String {
        var writer = DemoGCode(object, plate: plate)
        writer.write()
        return writer.text
    }

    private init(_ object: DemoObject, plate: Int) {
        self.object = object
        let all = DemoPlates.filaments(object, plate: plate)
        filaments = all
        used = all.indices.filter { all[$0]["used_in_plate"] as? Bool == true }
        height = switch object.shape {
        case "vase": 48
        case "gear": 8
        case "tray": plate == 1 ? 24 : 5
        case "lamp": 36
        default: 20
        }
    }

    // MARK: Shape

    /// The distance from the middle to the wall.
    private func radius(_ angle: Double, _ z: Double) -> Double {
        let square = 1 / max(abs(cos(angle)), abs(sin(angle)))
        switch object.shape {
        case "vase": return (19 + 7 * sin(z / 11 + 0.6)) * (1 + 0.05 * cos(angle * 9))
        case "gear": return 24 + 2.5 * min(max(cos(angle * 14) * 2, -1), 1)
        case "lamp": return z < 20 ? 13 - z * 0.25 : 30 - (z - 20) * 1.1
        case "tray": return (hasWideTop && z > height - 5 ? 32 : 25) * min(square, 1.3)
        default: return 24 * min(square, 1.25)
        }
    }

    private var hasWideTop: Bool {
        object.shape == "lamp" || object.shape == "tray" && height > 10
    }

    private var supportTop: Double {
        guard hasWideTop else { return 0 }
        return object.shape == "lamp" ? 20 : height - 5
    }

    private func outline(_ z: Double, inset: Double) -> [Point] {
        (0 ..< Self.corners).map { index in
            let angle = Double(index) / Double(Self.corners) * 2 * .pi
            return point(angle, radius(angle, z) - inset)
        }
    }

    private func point(_ angle: Double, _ distance: Double) -> Point {
        Point(x: Self.center + distance * cos(angle), y: Self.center + distance * sin(angle))
    }

    // MARK: Text

    private mutating func write() {
        let count = Int((height / Self.layer).rounded())
        let colors = filaments.map { $0["color"] as? String ?? "#FFFFFF" }.joined(separator: ";")
        let materials = filaments.map { $0["type"] as? String ?? "PLA" }.joined(separator: ";")
        text = """
        ; HEADER_BLOCK_START
        ; total layer number: \(count)
        ; HEADER_BLOCK_END
        ; CONFIG_BLOCK_START
        ; filament_colour = \(colors)
        ; filament_type = \(materials)
        ; printable_area = 0x0,256x0,256x256,0x256
        ; CONFIG_BLOCK_END
        G90
        M83

        """
        for index in 0 ..< count {
            writeLayer(index, of: count)
        }
    }

    private mutating func writeLayer(_ index: Int, of count: Int) {
        let z = Double(index + 1) * Self.layer
        text += "; CHANGE_LAYER\n; Z_HEIGHT: \(number(z))\n; LAYER_HEIGHT: \(number(Self.layer))\n"
        text += "G1 Z\(number(z)) F600\n"
        kind = ""
        // The last filament prints the upper half.
        let next = z > height / 2 ? used.last ?? 0 : used.first ?? 0
        if next != filament {
            filament = next
            text += "T\(next)\n"
        }
        if index == 0 {
            for ring in 1 ... 5 {
                loop(outline(z, inset: -0.45 * Double(ring)), "Brim")
            }
        }
        let isOpen = object.shape == "vase"
        loop(outline(z, inset: 0.6), "Inner wall")
        let isWide = hasWideTop && abs(z - supportTop - Self.layer) < Self.layer / 2
        loop(outline(z, inset: 0.2), isWide ? "Overhang wall" : "Outer wall")
        if index < 3 {
            fill(z, step: 0.45, index, index == 0 ? "Bottom surface" : "Internal solid infill")
        } else if !isOpen, index >= count - 3 {
            fill(z, step: 0.45, index, index == count - 1 ? "Top surface" : "Internal solid infill")
        } else if !isOpen {
            fill(z, step: 5, index, "Sparse infill")
        }
        writeSupports(z)
    }

    private mutating func writeSupports(_ z: Double) {
        guard z <= supportTop + 0.001 else { return }
        let isInterface = z > supportTop - 0.5
        for column in 0 ..< Self.columns {
            let angle = Double(column) / Double(Self.columns) * 2 * .pi + 0.3
            let middle = point(angle, radius(angle, supportTop + 1) - 2.4)
            for ring in isInterface ? [1.9, 1.4, 0.9, 0.4] : [1.9, 1.4] {
                loop((0 ..< 14).map { step in
                    let turn = Double(step) / 14 * 2 * .pi
                    return Point(x: middle.x + ring * cos(turn), y: middle.y + ring * sin(turn))
                }, isInterface ? "Support interface" : "Support")
            }
        }
    }

    private mutating func loop(_ points: [Point], _ name: String) {
        guard let first = points.first else { return }
        start(name)
        move(first)
        for point in points.dropFirst() {
            line(point)
        }
        line(first)
    }

    /// Straight lines inside the walls. Each layer turns them.
    private mutating func fill(_ z: Double, step: Double, _ index: Int, _ name: String) {
        let border = outline(z, inset: 0.9)
        let angle = index.isMultiple(of: 2) ? Double.pi / 4 : -Double.pi / 4
        let (sine, cosine) = (sin(angle), cos(angle))
        let turned = border.map { point in
            let (x, y) = (point.x - Self.center, point.y - Self.center)
            return Point(x: x * cosine + y * sine, y: y * cosine - x * sine)
        }
        func back(_ x: Double, _ y: Double) -> Point {
            Point(x: Self.center + x * cosine - y * sine, y: Self.center + x * sine + y * cosine)
        }
        let limit = turned.map { abs($0.y) }.max() ?? 0
        start(name)
        for level in stride(from: -limit + step / 2, to: limit, by: step) {
            var cuts: [Double] = []
            for (one, two) in zip(turned, turned.dropFirst() + turned.prefix(1))
                where (one.y > level) != (two.y > level)
            {
                cuts.append(one.x + (level - one.y) / (two.y - one.y) * (two.x - one.x))
            }
            cuts.sort()
            for pair in stride(from: 0, to: cuts.count - 1, by: 2) {
                move(back(cuts[pair], level))
                line(back(cuts[pair + 1], level))
            }
        }
    }

    private mutating func start(_ name: String) {
        guard name != kind else { return }
        kind = name
        text += "; FEATURE: \(name)\n; LINE_WIDTH: 0.45\n"
    }

    private mutating func move(_ point: Point) {
        text += "G1 X\(number(point.x)) Y\(number(point.y)) F30000\n"
    }

    private mutating func line(_ point: Point) {
        text += "G1 X\(number(point.x)) Y\(number(point.y)) E.05\n"
    }

    private func number(_ value: Double) -> String {
        let hundredths = Int((value * 100).rounded())
        let rest = hundredths % 100
        return "\(hundredths / 100).\(rest < 10 ? "0" : "")\(rest)"
    }
}

extension DemoMaker {
    /// The values of a process profile. A printer with two nozzles has two speeds.
    static func values(_ preset: String) -> DemoServer.JSON? {
        guard preset.contains("@BBL"), let height = preset.split(separator: "m").first else { return nil }
        let speeds = ["200", "160"]
        return [
            "layer_height": String(height), "wall_loops": "2", "sparse_infill_density": "15%",
            "sparse_infill_pattern": "grid", "enable_support": "0", "support_type": "tree(auto)",
            "support_on_build_plate_only": "0", "outer_wall_speed": speeds, "inner_wall_speed": speeds,
            "sparse_infill_speed": speeds, "internal_solid_infill_speed": speeds, "top_surface_speed": speeds,
            "gap_infill_speed": speeds, "support_speed": speeds, "support_interface_speed": ["80%"],
            "bridge_speed": ["50"],
        ]
    }
}

public extension DemoServer {
    /// The slicer does not accept the profiles, and the server uses the settings of the file.
    func setIgnoresProfiles(_ ignores: Bool) {
        maker.ignoresProfiles = ignores
    }

    /// The author of each project file turned the tree supports on.
    func setFileSupports(_ hasSupports: Bool) {
        maker.hasFileSupports = hasSupports
    }
}

extension DemoServer {
    func slicerRoute(_ entry: Entry) -> HTTPResponse {
        guard entry.path == "slicer/preset-values" else { return Self.json(DemoMaker.presets) }
        guard let values = DemoMaker.values(entry.query["id"] ?? "") else {
            return Self.json(["resolved": false, "values": JSON(), "reason": "unknown"])
        }
        return Self.json(["resolved": true, "values": values, "reason": NSNull()])
    }

    func gcodeRoute(_ entry: Entry, _ file: DemoMaker.File) -> HTTPResponse {
        let plate = Int(entry.query["plate"] ?? "") ?? 1
        guard file.isSliced, plate <= DemoPlates.list(file.object).count else {
            return Self.error(404, "No G-code in this file")
        }
        return HTTPResponse(status: 200, body: Data(DemoGCode.text(file.object, plate: plate).utf8))
    }
}
