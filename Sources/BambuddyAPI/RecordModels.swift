import Foundation

/// One run of a print, with the values for the statistics.
public struct PrintRun: Codable, Equatable, Sendable {
    public enum Result: String, Codable, Sendable {
        case completed, failed, stopped
    }

    public var printerID: Int?
    public var result: Result
    public var date: Date
    public var seconds: Int
    public var grams: Double
    public var material: String?
    /// The cost of the filament and of the energy, in the currency of the server.
    public var filamentCost: Double
    public var energyCost: Double

    public init(
        printerID: Int? = nil, result: Result = .completed, date: Date, seconds: Int, grams: Double,
        material: String? = nil, filamentCost: Double = 0, energyCost: Double = 0,
    ) {
        self.filamentCost = filamentCost
        self.energyCost = energyCost
        self.printerID = printerID
        self.result = result
        self.date = date
        self.seconds = seconds
        self.grams = grams
        self.material = material
    }
}

public extension PrintRun {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        guard let date = source.date("created_at") ?? source.date("completed_at") else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "a run without a date"))
        }
        self.date = date
        printerID = source.int("printer_id")
        result = switch source.string("status") {
        case "completed": .completed
        case "failed", "aborted": .failed
        default: .stopped
        }
        seconds = max(source.int("actual_time_seconds") ?? source.int("print_time_seconds") ?? 0, 0)
        grams = max(source.double("filament_used_grams") ?? 0, 0)
        material = source.string("filament_type")
        filamentCost = max(source.double("cost") ?? 0, 0)
        energyCost = max(source.double("energy_cost") ?? 0, 0)
    }
}

/// The values of a spool that a person can change. nil stays as it is.
public struct SpoolChange: Encodable, Equatable, Sendable {
    public var material: String?
    public var brand: String?
    public var colorName: String?
    /// `RRGGBB`
    public var color: String?
    public var labelGrams: Int?
    public var usedGrams: Double?
    public var place: String?
    public var pricePerKg: Double?

    public init() {}

    public var isEmpty: Bool {
        self == SpoolChange()
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        try fields.encodeIfPresent(material, forKey: AnyKey("material"))
        try fields.encodeIfPresent(brand, forKey: AnyKey("brand"))
        try fields.encodeIfPresent(colorName, forKey: AnyKey("color_name"))
        try fields.encodeIfPresent(color.map { $0 + "FF" }, forKey: AnyKey("rgba"))
        try fields.encodeIfPresent(labelGrams, forKey: AnyKey("label_weight"))
        try fields.encodeIfPresent(usedGrams, forKey: AnyKey("weight_used"))
        try fields.encodeIfPresent(place, forKey: AnyKey("storage_location"))
        try fields.encodeIfPresent(pricePerKg, forKey: AnyKey("cost_per_kg"))
    }
}

/// A maintenance task of one printer.
public struct CareTask: Codable, Equatable, Sendable, Identifiable {
    public enum Unit: String, Codable, Sendable {
        case hours, days, prints, grams
    }

    public var id: Int
    public var name: String
    public var unit: Unit
    public var interval: Double
    /// What is left of the interval. Below zero, the task is late.
    public var left: Double
    public var isDue: Bool
    public var isSoon: Bool
    public var lastDate: Date?

    public init(
        id: Int, name: String, unit: Unit = .hours, interval: Double, left: Double, isDue: Bool = false,
        isSoon: Bool = false, lastDate: Date? = nil,
    ) {
        self.id = id
        self.name = name
        self.unit = unit
        self.interval = interval
        self.left = left
        self.isDue = isDue
        self.isSoon = isSoon
        self.lastDate = lastDate
    }

    /// The used part of the interval, from 0 to 1.
    public var usedPart: Double {
        interval > 0 ? min(max(1 - left / interval, 0), 1) : 0
    }
}

struct CareTaskPayload: Decodable {
    let task: CareTask
    let isEnabled: Bool

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let unit = CareTask.Unit(rawValue: source.string("interval_type") ?? "") ?? .hours
        let left = switch unit {
        case .hours: source.double("hours_until_due")
        case .days: source.double("days_until_due")
        case .prints, .grams: source.double("count_until_due")
        }
        let interval = source.double("interval_hours") ?? 0
        isEnabled = source.bool("enabled") ?? true
        task = try CareTask(
            id: source.id(), name: source.string("maintenance_type_name") ?? "?", unit: unit, interval: interval,
            left: left ?? interval, isDue: source.bool("is_due") ?? false, isSoon: source.bool("is_warning") ?? false,
            lastDate: source.date("last_performed_at"),
        )
    }
}

struct CarePayload: Decodable {
    let tasks: [CareTask]

    init(from decoder: any Decoder) throws {
        tasks = try LenientContainer(decoder).list("maintenance_items", CareTaskPayload.self)
            .filter(\.isEnabled).map(\.task)
    }
}

/// The plug that gives power to a printer.
public struct SmartPlug: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    /// nil when the plug does not answer.
    public var isOn: Bool?
    public var watts: Double?
    /// The energy of today in kWh.
    public var today: Double?
    /// Some plugs only measure.
    public var hasSwitch: Bool

    public init(
        id: Int, name: String, isOn: Bool? = nil, watts: Double? = nil, today: Double? = nil, hasSwitch: Bool = true,
    ) {
        self.id = id
        self.name = name
        self.isOn = isOn
        self.watts = watts
        self.today = today
        self.hasSwitch = hasSwitch
    }
}

public extension SmartPlug {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        try self.init(
            id: source.id(), name: source.string("name") ?? "?", hasSwitch: source.string("plug_type") != "mqtt",
        )
    }
}

struct PlugStatusPayload: Decodable {
    struct Energy: Decodable {
        let power, today: Double?

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            power = source.double("power")
            today = source.double("today")
        }
    }

    let isOn: Bool?
    let energy: Energy?

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let isReachable = source.bool("reachable") ?? false
        isOn = isReachable ? source.string("state").map { $0.uppercased() == "ON" } : nil
        energy = source.value("energy", Energy.self)
    }
}
