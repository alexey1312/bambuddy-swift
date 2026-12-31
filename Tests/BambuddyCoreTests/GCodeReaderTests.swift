@testable import BambuddyCore
import Foundation
import Testing

@Suite("G-code reader")
struct GCodeReaderTests {
    private func read(_ text: String) throws -> LayerPlan {
        try GCodeReader.read(Data(text.utf8))
    }

    private let start = """
    ; filament_colour = #FF0000;#00FF00
    ; filament_type = PLA;PETG
    ; printable_area = 0x0,256x0,256x256,0x256
    G90
    M83
    T0

    """

    private func layer(_ z: String, _ body: String) -> String {
        "; CHANGE_LAYER\n; Z_HEIGHT: \(z)\n; LAYER_HEIGHT: 0.2\nG1 Z\(z)\n\(body)\n"
    }

    private func line(_ kind: String) -> String {
        "; FEATURE: \(kind)\n; LINE_WIDTH: 0.42\nG1 X10 Y10\nG1 X20 Y10 E1"
    }

    @Test("A line has its place, its size, its kind and its filament")
    func line() throws {
        let plan = try read(start + layer("0.2", line("Outer wall") + "\nT1\n" + "G1 X20 Y30.55 E.5"))
        #expect(plan.layers.count == 1)
        #expect(plan.lines.count == 2)
        #expect(plan.lines[0].startX == 1000 && plan.lines[0].endX == 2000 && plan.lines[0].startY == 1000)
        #expect(plan.lines[0].width == 42 && plan.lines[0].height == 20 && plan.lines[0].top == 20)
        #expect(plan.lines[0].kind == LineKind.outerWall.rawValue && plan.lines[0].filament == 0)
        #expect(plan.lines[1].endY == 3055 && plan.lines[1].filament == 1)
        #expect(plan.filaments.map(\.material) == ["PLA", "PETG"])
        #expect(plan.plate?.width == 256)
    }

    @Test("A move without plastic, a retraction and the start of the print are no lines")
    func moves() throws {
        let plan = try read(
            start + layer("0.2", "; FEATURE: Custom\nG1 X5 Y5 E9\n" + line("Inner wall") + "\nG1 X9 Y9\nG1 X8 Y8 E-1"),
        )
        #expect(plan.lines.count == 1)
    }

    @Test("Each name of the slicer has a kind, and an unknown name stays visible", arguments: [
        ("Outer wall", LineKind.outerWall), ("Bridge", .overhang), ("Sparse infill", .infill),
        ("Support interface", .supportInterface), ("Prime tower", .tower), ("Something new", .other),
    ])
    func kinds(name: String, kind: LineKind) throws {
        #expect(try read(start + layer("0.2", line(name))).kinds == [kind])
    }

    @Test("An unknown number of a filament does not change the filament")
    func unload() throws {
        let plan = try read(start + layer("0.2", "T65535\n" + line("Outer wall")))
        #expect(plan.lines[0].filament == 0)
    }

    @Test("The absolute values of the extruder give the same lines")
    func absolute() throws {
        let text = "M82\nG92 E0\n; FEATURE: Outer wall\nG1 X10 Y10 E0\nG1 X20 Y10 E1\nG1 X30 Y10 E1\nG1 X40 Y10 E1.5"
        #expect(try read(start + layer("0.2", text)).lines.count == 2)
    }

    @Test("An arc becomes short lines on the circle")
    func arc() throws {
        let text = "; FEATURE: Outer wall\nG1 X10 Y0\nG3 X-10 Y0 I-10 J0 E1".replacingOccurrences(
            of: "X-10",
            with: "X0",
        )
        let plan = try read(start + layer("0.2", text.replacingOccurrences(of: "I-10", with: "I-5")))
        #expect(plan.lines.count > 4)
        for index in 0 ..< plan.lines.count {
            let (x, y) = (Double(plan.lines[index].endX) / 100 - 5, Double(plan.lines[index].endY) / 100)
            #expect(abs((x * x + y * y).squareRoot() - 5) < 0.05)
        }
    }

    @Test("The comments of OrcaSlicer give the same layers")
    func orca() throws {
        let body = ";TYPE:Outer wall\n;WIDTH:0.42\nG1 X10 Y10\nG1 X20 Y10 E1\n"
        let plan = try read(
            start +
                ";LAYER_CHANGE\n;Z:0.2\n;HEIGHT:0.2\nG1 Z.2\n\(body)" +
                ";LAYER_CHANGE\n;Z:0.4\n;HEIGHT:0.2\nG1 Z.4\n\(body)",
        )
        #expect(plan.layers.map(\.top) == [0.2, 0.4])
        #expect(plan.lines[0].width == 42)
    }

    @Test("The highest layer with supports, and the lines that a person sees from the outside")
    func facts() throws {
        let plan = try read(
            start + layer("0.2", line("Support") + "\n" + line("Sparse infill"))
                + layer("0.4", line("Support interface")) + layer("0.6", line("Outer wall")),
        )
        #expect(plan.lastSupport == 1)
        #expect(plan.supports == [0 ... 1])
        for layer in plan.layers.indices {
            let kinds = LineKind.allCases.reduce(Float(0)) { $0 + plan.amounts.kind($1, layer: layer) }
            let count = plan.filaments.count
            let colors = (0 ..< count).reduce(Float(0)) { $0 + plan.amounts.filament($1, of: count, layer: layer) }
            #expect(kinds > 0)
            #expect(abs(kinds - colors) < 0.001)
        }
        #expect(plan.outside.lines == [0, 2, 3])
        #expect(plan.outside.starts == [0, 1, 2, 3])
        #expect(plan.range(1 ... 2) == 2 ..< 4)
    }

    @Test("A text without layers is an error", arguments: ["", "Not Found", "G1 X1 Y1\nM104 S200\n"])
    func nothing(text: String) {
        #expect(throws: GCodeReader.Failure.noLayers) { try read(text) }
    }

    @Test("The parts of a file cut a line at each place, and the result is the same")
    func parts() throws {
        let one = layer("0.2", line("Outer wall"))
        let text = start + String(repeating: "; a comment that fills the first part\n", count: 27500) + one + one
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data(text.utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(try GCodeReader.read(file).lines.count == read(text).lines.count)
    }
}
