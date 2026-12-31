import Foundation

/// What a line of plastic is for. The raw value is a bit in `LayerFacts.kinds`.
public enum LineKind: UInt8, Codable, Sendable, CaseIterable, Identifiable {
    case outerWall, innerWall, overhang, topSurface, bottomSurface, infill, solidInfill
    case support, supportInterface, brim, tower, other

    public var id: UInt8 {
        rawValue
    }

    /// Lines inside a closed model. The outer lines cover them on each layer below the visible one.
    var isInside: Bool {
        self == .innerWall || self == .infill || self == .solidInfill
    }

    /// Finds the kind in the comment of a slicer. nil is not plastic of the plan: the start and the filament change.
    static func named(_ name: String) -> LineKind? {
        switch name.lowercased() {
        case "outer wall": .outerWall
        case "inner wall": .innerWall
        case "overhang wall", "bridge", "internal bridge": .overhang
        case "top surface", "ironing": .topSurface
        case "bottom surface": .bottomSurface
        case "sparse infill": .infill
        case "internal solid infill", "gap infill", "floating vertical shell": .solidInfill
        case "support", "support transition": .support
        case "support interface", "support ironing": .supportInterface
        case "brim", "skirt": .brim
        case "prime tower", "wipe tower": .tower
        case "custom", "flush": nil
        default: .other
        }
    }
}

/// One straight line of plastic. The graphics processor reads this layout, so its size is 14 bytes.
///
/// A distance has the unit 0.01 mm. The largest distance is 655 mm.
public struct PlasticLine: Equatable, Sendable {
    public var startX: UInt16
    public var startY: UInt16
    public var endX: UInt16
    public var endY: UInt16
    /// The height of the nozzle: the top of the line.
    public var top: UInt16
    public var width: UInt8
    public var height: UInt8
    public var kind: UInt8
    /// The number of the filament in the file. It starts at 0.
    public var filament: UInt8
}

/// The facts about one layer.
public struct LayerFacts: Codable, Equatable, Sendable {
    /// The first line of the layer. The next layer has its end.
    public var start: Int
    /// The top of the layer in mm.
    public var top: Double
    public var height: Double
    /// One bit for each kind of line.
    public var kinds: UInt16 = 0
    /// One bit for each filament.
    public var filaments: UInt32 = 0

    public func has(_ kind: LineKind) -> Bool {
        kinds & 1 << kind.rawValue != 0
    }

    public func has(filament: Int) -> Bool {
        filament < 32 && filaments & 1 << filament != 0
    }
}

/// The memory with the lines. The graphics processor uses the same memory, so a large file is there one time.
///
/// Only the reader writes to it, before anybody else has it.
public final class LineStore: @unchecked Sendable {
    /// The memory of a buffer for the graphics processor starts and ends with a page.
    static let page = 16384
    static let stride = MemoryLayout<PlasticLine>.stride

    public private(set) var memory: UnsafeMutableRawPointer
    /// The size of the memory in bytes. The system gives a page only after the first write to it.
    public private(set) var size: Int
    public private(set) var count = 0
    private var room: Int

    init(room: Int) {
        size = Self.bytes(room)
        self.room = size / Self.stride
        memory = .allocate(byteCount: size, alignment: Self.page)
    }

    deinit {
        memory.deallocate()
    }

    private static func bytes(_ room: Int) -> Int {
        (max(room, 1) * stride + page - 1) / page * page
    }

    func append(_ line: PlasticLine) {
        if count == room {
            let larger = Self.bytes(room * 3 / 2)
            let next = UnsafeMutableRawPointer.allocate(byteCount: larger, alignment: Self.page)
            next.copyMemory(from: memory, byteCount: count * Self.stride)
            memory.deallocate()
            (memory, size, room) = (next, larger, larger / Self.stride)
        }
        (memory + count * Self.stride).storeBytes(of: line, as: PlasticLine.self)
        count += 1
    }

    public subscript(index: Int) -> PlasticLine {
        precondition(index >= 0 && index < count)
        return (memory + index * Self.stride).load(as: PlasticLine.self)
    }
}

/// The lines of one plate in the order of the print.
///
/// The JSON form has only the number of lines, so a tool can read the state.
public struct LayerPlan: Encodable, Equatable, Sendable {
    public struct Filament: Codable, Equatable, Sendable, Identifiable {
        /// The number in the file. It starts at 0.
        public var id: Int
        public var color: String?
        public var material: String?
    }

    public struct Area: Codable, Equatable, Sendable {
        public var minX, minY, maxX, maxY: Double

        public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
            (self.minX, self.minY, self.maxX, self.maxY) = (minX, minY, maxX, maxY)
        }

        public var width: Double {
            maxX - minX
        }

        public var depth: Double {
            maxY - minY
        }
    }

    public let lines: LineStore
    public let layers: [LayerFacts]
    /// The filaments that the plate uses.
    public let filaments: [Filament]
    /// The place of all lines on the plate.
    public let area: Area
    /// The size of the plate. nil when the file does not name it.
    public let plate: Area?
    /// The lines that a person sees from the outside.
    public let outside: Outside
    /// The layers with supports. The number of the first layer is 0.
    public let supports: [ClosedRange<Int>]
    /// The plastic of each layer.
    public let amounts: Amounts

    /// The plastic of each layer in mm³, by type of line and by filament.
    public struct Amounts: Equatable, Sendable {
        /// One number for each `LineKind`, layer after layer.
        public let kinds: [Float]
        /// One number for each filament of the plan, layer after layer.
        public let filaments: [Float]

        public func kind(_ kind: LineKind, layer: Int) -> Float {
            kinds[layer * LineKind.allCases.count + Int(kind.rawValue)]
        }

        /// `index` is the position in the list of the plan, not the number of the filament.
        public func filament(_ index: Int, of count: Int, layer: Int) -> Float {
            filaments[layer * count + index]
        }
    }

    /// The numbers of some lines, and the first of them for each layer. The last start is the end of the list.
    public struct Outside: Equatable, Sendable {
        public let lines: [UInt32]
        public let starts: [Int]
    }

    init(lines: LineStore, layers: [LayerFacts], filaments: [Filament], area: Area, plate: Area?) {
        self.lines = lines
        self.layers = layers
        self.filaments = filaments
        self.area = area
        self.plate = plate
        outside = Self.findOutside(lines, layers)
        var supports: [ClosedRange<Int>] = []
        for (number, layer) in layers.enumerated() where layer.has(.support) || layer.has(.supportInterface) {
            if let last = supports.last, last.upperBound == number - 1 {
                supports[supports.count - 1] = last.lowerBound ... number
            } else {
                supports.append(number ... number)
            }
        }
        self.supports = supports
        amounts = Self.weigh(lines, layers, filaments)
    }

    /// The lines of these layers. The number of the first layer is 0.
    public func range(_ layers: ClosedRange<Int>) -> Range<Int> {
        Self.range(layers, self.layers, lines)
    }

    private static func range(
        _ range: ClosedRange<Int>, _ layers: [LayerFacts], _ lines: LineStore,
    ) -> Range<Int> {
        let next = range.upperBound + 1
        return layers[range.lowerBound].start ..< (next < layers.count ? layers[next].start : lines.count)
    }

    /// The kinds of all layers in the order of the legend.
    public var kinds: [LineKind] {
        let all = layers.reduce(UInt16(0)) { $0 | $1.kinds }
        return LineKind.allCases.filter { all & 1 << $0.rawValue != 0 }
    }

    /// The highest layer with supports.
    public var lastSupport: Int? {
        supports.last?.upperBound
    }

    private static func weigh(_ lines: LineStore, _ layers: [LayerFacts], _ filaments: [Filament]) -> Amounts {
        let types = LineKind.allCases.count
        var kinds = [Float](repeating: 0, count: layers.count * types)
        var colors = [Float](repeating: 0, count: layers.count * filaments.count)
        var places = [Int?](repeating: nil, count: 256)
        for (index, filament) in filaments.enumerated() {
            places[filament.id] = index
        }
        for layer in layers.indices {
            for index in range(layer ... layer, layers, lines) {
                let line = lines[index]
                let width = Float(line.endX) - Float(line.startX), depth = Float(line.endY) - Float(line.startY)
                let length = (width * width + depth * depth).squareRoot()
                // Each number of a line is in 0.01 mm.
                let amount = length * Float(line.width) * Float(line.height) / 1_000_000
                kinds[layer * types + Int(line.kind)] += amount
                if let place = places[Int(line.filament)] {
                    colors[layer * filaments.count + place] += amount
                }
            }
        }
        return Amounts(kinds: kinds, filaments: colors)
    }

    private static func findOutside(_ lines: LineStore, _ layers: [LayerFacts]) -> Outside {
        var result: [UInt32] = []
        result.reserveCapacity(lines.count / 2)
        var starts: [Int] = []
        starts.reserveCapacity(layers.count + 1)
        for layer in layers.indices {
            starts.append(result.count)
            for index in range(layer ... layer, layers, lines)
                where LineKind(rawValue: lines[index].kind).map({ !$0.isInside }) ?? true
            {
                result.append(UInt32(index))
            }
        }
        starts.append(result.count)
        return Outside(lines: result, starts: starts)
    }

    public static func == (left: LayerPlan, right: LayerPlan) -> Bool {
        left.lines === right.lines
    }

    private enum CodingKeys: String, CodingKey {
        case lines, layers, filaments, area, plate
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lines.count, forKey: .lines)
        try container.encode(layers.count, forKey: .layers)
        try container.encode(filaments, forKey: .filaments)
        try container.encode(area, forKey: .area)
        try container.encodeIfPresent(plate, forKey: .plate)
    }
}
