import Foundation

/// The dryer of an AMS.
public struct Dryer: Codable, Equatable, Sendable {
    /// Why the AMS cannot dry now.
    public enum Obstacle: String, Codable, Sendable {
        case power, filamentAtOutlet, busy

        init?(codes: [Int]) {
            if codes.contains(1) || codes.contains(8) {
                self = .power
            } else if codes.contains(3) {
                self = .filamentAtOutlet
            } else if codes.contains(where: { (0 ... 8).contains($0) }) {
                self = .busy
            } else {
                return nil
            }
        }
    }

    /// The highest temperature in °C.
    public var limit: Int
    /// The time that is left; 0 when the dryer is off.
    public var minutes = 0
    public var target: Int?
    public var obstacle: Obstacle?

    public init(limit: Int) {
        self.limit = limit
    }

    public var isOn: Bool {
        minutes > 0
    }
}

/// What the server recommends for the spools of an AMS.
public struct DryingPlan: Codable, Equatable, Sendable {
    public var temperature: Int?
    public var hours: Int?

    public init(temperature: Int?, hours: Int? = nil) {
        self.temperature = temperature
        self.hours = hours
    }
}

public extension DryingPlan {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        // The lower value is safe while the ends of the filament stay in the AMS.
        temperature = source.int("inlet_safe_temp") ?? source.int("temp")
        hours = source.int("hours")
    }
}

public enum Fan: String, Codable, Sendable, CaseIterable, Identifiable, CodingKeyRepresentable {
    case part, aux, secondAux = "aux2", chamber

    public var id: String {
        rawValue
    }
}

/// One object on the plate of the current print.
public struct PrintObject: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    /// The center on the plate in mm. The start is at the front left.
    public var x: Double?
    public var y: Double?
    public var isSkipped: Bool

    public init(id: Int, name: String, x: Double? = nil, y: Double? = nil, isSkipped: Bool = false) {
        self.id = id
        self.name = name
        self.x = x
        self.y = y
        self.isSkipped = isSkipped
    }
}

public extension PrintObject {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id()
        name = source.string("name") ?? "#\(id)"
        x = source.double("x")
        y = source.double("y")
        isSkipped = source.bool("skipped") ?? false
    }
}

struct PrintObjectsPayload: Decodable {
    let objects: [PrintObject]

    init(from decoder: any Decoder) throws {
        objects = try LenientContainer(decoder).list("objects", PrintObject.self)
    }
}
