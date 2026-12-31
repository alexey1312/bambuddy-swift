import Foundation

/// Reads the lines of plastic from the G-code of a slicer.
///
/// It works on bytes and in parts: the G-code of one plate can have more than 150 MB.
/// It knows the comments of Bambu Studio and OrcaSlicer.
struct GCodeReader {
    enum Failure: Error, Equatable {
        /// The file has no layers. A program did not write it for a 3D printer, or the comments are different.
        case noLayers
    }

    /// Shorter lines of a curve become one line. The eye does not see the difference.
    private static let shortest = 0.12
    private static let arcStep = 0.5
    private static let part = 1 << 20

    private struct Point: Equatable {
        var x = 0.0, y = 0.0
    }

    private let store: LineStore
    private var layers: [LayerFacts] = []
    private var colors: [String] = []
    private var materials: [String] = []
    private var plate: LayerPlan.Area?

    private var place = Point()
    private var height = 0.0
    private var extruded = 0.0
    private var movesAreRelative = false
    private var plasticIsRelative = false

    private var kind: LineKind?
    private var filament = 0
    private var lineWidth = 0.42
    private var lineHeight = 0.2
    /// The start of a line that is still too short.
    private var pending: Point?

    private var bounds = Bounds()

    private struct Bounds {
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity

        mutating func add(_ point: Point) {
            minX = min(minX, point.x)
            minY = min(minY, point.y)
            maxX = max(maxX, point.x)
            maxY = max(maxY, point.y)
        }

        var area: LayerPlan.Area? {
            minX <= maxX ? .init(minX: minX, minY: minY, maxX: maxX, maxY: maxY) : nil
        }
    }

    private init(bytes: Int) {
        // A line of plastic has 20 bytes and more in the text. The system gives only the memory that has data.
        store = LineStore(room: max(bytes / 20, 4096))
    }

    /// Reads a file from the disk. It stops when its task is cancelled.
    static func read(_ file: URL) throws -> LayerPlan {
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        let size = try input.seekToEnd()
        try input.seek(toOffset: 0)
        var reader = GCodeReader(bytes: Int(size))
        var rest: [UInt8] = []
        func step() throws -> Bool {
            guard let data = try input.read(upToCount: part), !data.isEmpty else { return false }
            reader.take(data, &rest)
            return true
        }
        while true {
            try Task.checkCancellation()
            #if canImport(ObjectiveC)
                // Without a pool, all parts stay in the memory until the end.
                guard try autoreleasepool(invoking: step) else { break }
            #else
                guard try step() else { break }
            #endif
        }
        return try reader.finish(&rest)
    }

    static func read(_ data: Data) throws -> LayerPlan {
        var reader = GCodeReader(bytes: data.count)
        var rest: [UInt8] = []
        reader.take(data, &rest)
        return try reader.finish(&rest)
    }

    // MARK: Lines of text

    /// `rest` is the start of a line whose end is in the next part.
    private mutating func take(_ data: Data, _ rest: inout [UInt8]) {
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            let bytes = bytes.bindMemory(to: UInt8.self)
            guard let base = bytes.baseAddress else { return }
            var start = 0
            while let found = memchr(base + start, 10, bytes.count - start) {
                let end = base.distance(to: found.assumingMemoryBound(to: UInt8.self))
                if rest.isEmpty {
                    readLine(UnsafeBufferPointer(rebasing: bytes[start ..< end]))
                } else {
                    rest.append(contentsOf: bytes[start ..< end])
                    rest.withUnsafeBufferPointer { readLine($0) }
                    rest.removeAll(keepingCapacity: true)
                }
                start = end + 1
                if start == bytes.count { break }
            }
            if start < bytes.count {
                rest.append(contentsOf: bytes[start...])
            }
        }
    }

    private mutating func finish(_ rest: inout [UInt8]) throws -> LayerPlan {
        rest.withUnsafeBufferPointer { readLine($0) }
        endLine()
        // The end of the print can start a layer without plastic.
        while let last = layers.last, last.start == store.count {
            layers.removeLast()
        }
        guard !layers.isEmpty, let area = bounds.area else { throw Failure.noLayers }
        let used = layers.reduce(UInt32(0)) { $0 | $1.filaments }
        let filaments = (0 ..< 32).filter { used & 1 << $0 != 0 }.map { index in
            LayerPlan.Filament(
                id: index, color: colors.indices.contains(index) ? colors[index] : nil,
                material: materials.indices.contains(index) ? materials[index] : nil,
            )
        }
        return LayerPlan(lines: store, layers: layers, filaments: filaments, area: area, plate: plate)
    }

    private mutating func readLine(_ line: UnsafeBufferPointer<UInt8>) {
        var words = Words(line)
        guard let first = words.first() else { return }
        switch first {
        case UInt8(ascii: ";"): readComment(line)
        case UInt8(ascii: "G"): readMove(&words)
        case UInt8(ascii: "M"):
            switch words.code() {
            case 82: plasticIsRelative = false
            case 83: plasticIsRelative = true
            default: break
            }
        case UInt8(ascii: "T"):
            // Higher numbers are commands of the printer and not filaments.
            if let number = words.code(), number < 32 {
                endLine()
                filament = number
            }
        default: break
        }
    }

    // MARK: Comments

    private mutating func readComment(_ line: UnsafeBufferPointer<UInt8>) {
        // The G-code of the printer has many long comments. The known ones are short, or they are in the settings.
        guard line.count < 4096 else { return }
        let text = String(decoding: line, as: UTF8.self).drop { $0 == ";" || $0 == " " }
        if text.hasPrefix("CHANGE_LAYER") || text.hasPrefix("LAYER_CHANGE") {
            endLine()
            layers.append(LayerFacts(start: store.count, top: height, height: lineHeight))
        } else if let value = Self.value(text, "Z_HEIGHT:", "Z:").flatMap(Double.init) {
            if !layers.isEmpty {
                layers[layers.count - 1].top = value
            }
        } else if let value = Self.value(text, "LAYER_HEIGHT:", "HEIGHT:").flatMap(Double.init) {
            endLine()
            lineHeight = value
            if let last = layers.last, last.start == store.count {
                layers[layers.count - 1].height = value
            }
        } else if let value = Self.value(text, "LINE_WIDTH:", "WIDTH:").flatMap(Double.init) {
            endLine()
            lineWidth = value
        } else if let value = Self.value(text, "FEATURE:", "TYPE:") {
            endLine()
            kind = LineKind.named(value)
        } else {
            readSetting(text)
        }
    }

    /// The settings of the slicer are at the start or at the end of the file.
    private mutating func readSetting(_ text: Substring) {
        if let value = Self.value(text, "filament_colour =") {
            colors = value.split(separator: ";", omittingEmptySubsequences: false).map {
                String($0.drop { $0 == "#" || $0 == " " }.prefix(6)).uppercased()
            }
        } else if let value = Self.value(text, "filament_type =") {
            materials = value.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        } else if let value = Self.value(text, "printable_area =") {
            readPlate(value)
        }
    }

    private static func value(_ text: Substring, _ names: String...) -> String? {
        for name in names where text.hasPrefix(name) {
            return text.dropFirst(name.count).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    /// The corners of the plate, for example "0x0,256x0,256x256,0x256".
    private mutating func readPlate(_ text: String) {
        var bounds = Bounds()
        for corner in text.split(separator: ",") {
            let parts = corner.split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 {
                bounds.add(Point(x: parts[0], y: parts[1]))
            }
        }
        plate = bounds.area
    }

    // MARK: Moves

    private mutating func readMove(_ words: inout Words) {
        guard let code = words.code() else { return }
        switch code {
        case 0, 1, 2, 3: break
        case 90: movesAreRelative = false
        case 91: movesAreRelative = true
        case 92: break
        default: return
        }
        guard code < 4 || code == 92 else { return }
        var next = place
        var center = Point()
        var nextHeight = height
        var plastic: Double?
        while let (letter, value) = words.next() {
            switch letter {
            case UInt8(ascii: "X"): next.x = movesAreRelative && code != 92 ? place.x + value : value
            case UInt8(ascii: "Y"): next.y = movesAreRelative && code != 92 ? place.y + value : value
            case UInt8(ascii: "Z"): nextHeight = movesAreRelative && code != 92 ? height + value : value
            case UInt8(ascii: "E"): plastic = value
            case UInt8(ascii: "I"): center.x = value
            case UInt8(ascii: "J"): center.y = value
            default: break
            }
        }
        if code == 92 {
            extruded = plastic ?? extruded
            place = next
            height = nextHeight
            return
        }
        var amount = plastic ?? 0
        if let plastic, !plasticIsRelative {
            amount = plastic - extruded
            extruded = plastic
        }
        if nextHeight != height {
            endLine()
            height = nextHeight
        }
        guard next != place || code > 1 else { return }
        guard amount > 0, kind != nil, !layers.isEmpty else {
            endLine()
            place = next
            return
        }
        if code > 1 {
            readArc(to: next, center: Point(x: place.x + center.x, y: place.y + center.y), isClockwise: code == 2)
        } else {
            addPlastic(to: next)
        }
        // The end of an arc is exact only in the command.
        place = next
    }

    private mutating func readArc(to end: Point, center: Point, isClockwise: Bool) {
        let radius = hypot(place.x - center.x, place.y - center.y)
        let first = atan2(place.y - center.y, place.x - center.x)
        var angle = atan2(end.y - center.y, end.x - center.x) - first
        if isClockwise, angle >= 0 {
            angle -= 2 * .pi
        } else if !isClockwise, angle <= 0 {
            angle += 2 * .pi
        }
        let steps = min(max(Int((abs(angle) * radius / Self.arcStep).rounded(.up)), 1), 2000)
        for step in 1 ..< max(steps, 1) {
            let part = first + angle * Double(step) / Double(steps)
            addPlastic(to: Point(x: center.x + radius * cos(part), y: center.y + radius * sin(part)))
        }
        addPlastic(to: end)
    }

    private mutating func addPlastic(to end: Point) {
        let start = pending ?? place
        pending = start
        place = end
        if abs(end.x - start.x) + abs(end.y - start.y) >= Self.shortest {
            endLine()
        }
    }

    /// Writes the line from the pending start to the present place.
    private mutating func endLine() {
        guard let start = pending else { return }
        pending = nil
        guard start != place, let kind, !layers.isEmpty else { return }
        store.append(PlasticLine(
            startX: Self.short(start.x), startY: Self.short(start.y), endX: Self.short(place.x),
            endY: Self.short(place.y), top: Self.short(height), width: Self.tiny(lineWidth),
            height: Self.tiny(lineHeight), kind: kind.rawValue, filament: UInt8(filament),
        ))
        layers[layers.count - 1].kinds |= 1 << kind.rawValue
        layers[layers.count - 1].filaments |= 1 << UInt32(filament)
        bounds.add(start)
        bounds.add(place)
    }

    private static func short(_ value: Double) -> UInt16 {
        UInt16(min(max(value * 100, 0), 65535).rounded())
    }

    private static func tiny(_ value: Double) -> UInt8 {
        UInt8(min(max(value * 100, 1), 255).rounded())
    }
}

/// The words of one command: a letter and a number. `Double.init` with a text is too slow for a million lines.
private struct Words {
    private let line: UnsafeBufferPointer<UInt8>
    private var index = 0

    init(_ line: UnsafeBufferPointer<UInt8>) {
        self.line = line
    }

    private mutating func skipSpaces() {
        while index < line.count, line[index] == 32 || line[index] == 9 || line[index] == 13 {
            index += 1
        }
    }

    /// The first letter. The reader stays on it for a comment and goes after it for a command.
    mutating func first() -> UInt8? {
        skipSpaces()
        guard index < line.count else { return nil }
        defer { index += 1 }
        return line[index]
    }

    /// The whole number of the command. nil for "G29.1": such commands are different.
    mutating func code() -> Int? {
        var value: Int?
        while index < line.count, line[index] >= 48, line[index] <= 57 {
            value = min((value ?? 0) * 10 + Int(line[index] - 48), 1_000_000)
            index += 1
        }
        if index < line.count, line[index] == UInt8(ascii: ".") {
            return nil
        }
        return value
    }

    mutating func next() -> (letter: UInt8, value: Double)? {
        while true {
            skipSpaces()
            guard index < line.count, line[index] != UInt8(ascii: ";") else { return nil }
            let letter = line[index] & 0xDF
            index += 1
            if let value = number() {
                return (letter, value)
            }
        }
    }

    private mutating func number() -> Double? {
        let start = index
        var isNegative = false
        if index < line.count, line[index] == UInt8(ascii: "-") || line[index] == UInt8(ascii: "+") {
            isNegative = line[index] == UInt8(ascii: "-")
            index += 1
        }
        var digits: Int64 = 0
        var scale = 1.0
        var count = 0
        var hasPoint = false
        while index < line.count {
            let byte = line[index]
            if byte == UInt8(ascii: "."), !hasPoint {
                hasPoint = true
            } else if byte >= 48, byte <= 57 {
                // More digits have no effect on a distance.
                if count < 15 {
                    digits = digits * 10 + Int64(byte - 48)
                    scale *= hasPoint ? 10 : 1
                    count += 1
                }
            } else {
                break
            }
            index += 1
        }
        guard count > 0 else {
            index = start
            return nil
        }
        let value = Double(digits) / scale
        return isNegative ? -value : value
    }
}
