import Foundation

/// What a print can start from.
public enum PrintSource: Codable, Hashable, Sendable {
    case file(Int)
    case archive(Int)

    public var fileID: Int? {
        if case let .file(id) = self { id } else { nil }
    }

    var path: String {
        switch self {
        case let .file(id): "library/files/\(id)"
        case let .archive(id): "archives/\(id)"
        }
    }
}

/// One color of a plate.
public struct PlateFilament: Codable, Equatable, Sendable, Identifiable {
    /// The number of the filament in the file. It starts at 1.
    public var id: Int
    public var material: String?
    public var color: String?
    public var grams: Double?
    /// The nozzle that prints this color. Only a file for a printer with two nozzles has it.
    public var nozzle: Int?
    /// A project can have filaments that a plate does not use.
    public var isUsed: Bool

    public init(
        id: Int, material: String? = nil, color: String? = nil, grams: Double? = nil, nozzle: Int? = nil,
        isUsed: Bool = true,
    ) {
        self.id = id
        self.material = material
        self.color = color
        self.grams = grams
        self.nozzle = nozzle
        self.isUsed = isUsed
    }
}

public extension PlateFilament {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id("slot_id")
        material = source.string("type")
        color = source.string("color").flatMap(HexColor.first)
        grams = source.double("used_grams")
        nozzle = source.int("nozzle_id")
        isUsed = source.bool("used_in_plate") ?? true
    }
}

/// One plate of a file.
public struct PrintPlate: Codable, Equatable, Sendable, Identifiable {
    /// The number of the plate. It starts at 1.
    public var id: Int
    public var name: String?
    public var seconds: Int?
    public var grams: Double?
    public var hasImage: Bool
    public var filaments: [PlateFilament]

    public init(
        id: Int, name: String? = nil, seconds: Int? = nil, grams: Double? = nil, hasImage: Bool = false,
        filaments: [PlateFilament] = [],
    ) {
        self.id = id
        self.name = name
        self.seconds = seconds
        self.grams = grams
        self.hasImage = hasImage
        self.filaments = filaments
    }
}

public extension PrintPlate {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id("index")
        name = source.string("name")
        seconds = source.int("print_time_seconds")
        grams = source.double("filament_used_grams")
        hasImage = source.bool("has_thumbnail") ?? false
        filaments = source.list("filaments", PlateFilament.self)
    }
}

/// A calibration that the printer can also decide itself.
public enum PrintStep: String, Codable, Sendable, CaseIterable {
    case off, on, auto
}

/// The options of one print. nil leaves the option to the settings of the server.
public struct PrintOptions: Codable, Equatable, Sendable {
    public var hasTimelapse: Bool?
    public var bedLevelling: PrintStep?
    public var flowCalibration: PrintStep?
    public var vibrationCalibration: Bool?
    public var checksFirstLayer: Bool?
    public var nozzleOffset: PrintStep?

    public init() {}

    /// The number of options that do not come from the settings of the server.
    public var changes: Int {
        [
            hasTimelapse != nil, bedLevelling != nil, flowCalibration != nil, vibrationCalibration != nil,
            checksFirstLayer != nil, nozzleOffset != nil,
        ].count(where: \.self)
    }

    /// These options, and the other ones where these have no value.
    public func filled(from other: PrintOptions) -> PrintOptions {
        var options = self
        options.hasTimelapse = hasTimelapse ?? other.hasTimelapse
        options.bedLevelling = bedLevelling ?? other.bedLevelling
        options.flowCalibration = flowCalibration ?? other.flowCalibration
        options.vibrationCalibration = vibrationCalibration ?? other.vibrationCalibration
        options.checksFirstLayer = checksFirstLayer ?? other.checksFirstLayer
        options.nozzleOffset = nozzleOffset ?? other.nozzleOffset
        return options
    }
}

private struct DefaultsPayload: Decodable {
    let options: PrintOptions

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        func step(_ name: String) -> PrintStep? {
            // An older server writes a plain yes or no.
            source.string(name).flatMap(PrintStep.init) ?? source.bool(name).map { $0 ? .on : .off }
        }
        var options = PrintOptions()
        options.hasTimelapse = source.bool("default_timelapse")
        options.bedLevelling = step("default_bed_levelling")
        options.flowCalibration = step("default_flow_cali")
        options.vibrationCalibration = source.bool("default_vibration_cali")
        options.checksFirstLayer = source.bool("default_layer_inspect")
        options.nozzleOffset = step("default_nozzle_offset_cali")
        self.options = options
    }
}

/// Everything that the queue must know about a new print.
public struct PrintOrder: Equatable, Sendable {
    public var source: PrintSource
    public var printer: Int
    public var plate: Int?
    /// The tray for each filament of the file. nil lets the server select the trays.
    public var trays: [Int: Int]?
    public var copies = 1
    public var startsAt: Date?
    /// The print waits in the queue until a person starts it.
    public var waitsForPerson = false
    public var options = PrintOptions()

    public init(source: PrintSource, printer: Int) {
        self.source = source
        self.printer = printer
    }

    /// The place in the list is the number of the filament. -1 marks a filament that the plate does not use.
    var mapping: [Int]? {
        guard let trays, let last = trays.keys.max(), last > 0 else { return nil }
        return (1 ... last).map { trays[$0] ?? -1 }
    }
}

extension PrintOrder: Encodable {
    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        switch source {
        case let .file(id): try fields.encode(id, forKey: AnyKey("library_file_id"))
        case let .archive(id): try fields.encode(id, forKey: AnyKey("archive_id"))
        }
        try fields.encode(printer, forKey: AnyKey("printer_id"))
        try fields.encodeIfPresent(plate, forKey: AnyKey("plate_id"))
        try fields.encodeIfPresent(mapping, forKey: AnyKey("ams_mapping"))
        try fields.encode(copies, forKey: AnyKey("quantity"))
        try fields.encodeIfPresent(startsAt?.formatted(.iso8601), forKey: AnyKey("scheduled_time"))
        try fields.encode(waitsForPerson, forKey: AnyKey("manual_start"))
        try fields.encodeIfPresent(options.hasTimelapse, forKey: AnyKey("timelapse"))
        try fields.encodeIfPresent(options.bedLevelling, forKey: AnyKey("bed_levelling"))
        try fields.encodeIfPresent(options.flowCalibration, forKey: AnyKey("flow_cali"))
        try fields.encodeIfPresent(options.vibrationCalibration, forKey: AnyKey("vibration_cali"))
        try fields.encodeIfPresent(options.checksFirstLayer, forKey: AnyKey("layer_inspect"))
        try fields.encodeIfPresent(options.nozzleOffset, forKey: AnyKey("nozzle_offset_cali"))
    }
}

private struct PlatesPayload: Decodable {
    let plates: [PrintPlate]

    init(from decoder: any Decoder) throws {
        plates = try LenientContainer(decoder).list("plates", PrintPlate.self)
    }
}

private struct FilamentsPayload: Decodable {
    let filaments: [PlateFilament]

    init(from decoder: any Decoder) throws {
        filaments = try LenientContainer(decoder).list("filaments", PlateFilament.self)
    }
}

public extension BambuddyClient {
    /// The plates of a file. A plain G-code file has none.
    func plates(of source: PrintSource) async throws -> [PrintPlate] {
        try await get(source.path + "/plates", as: PlatesPayload.self).plates
    }

    /// The colors of one plate. `isWholeProject` also gives the filaments that the plate does not use.
    /// The server can slice a preview for this answer.
    func filaments(
        of source: PrintSource, plate: Int?, isWholeProject: Bool = false,
    ) async throws -> [PlateFilament] {
        var query: [String: String] = [:]
        query["plate_id"] = plate.map(String.init)
        query["full_slots"] = isWholeProject ? "true" : nil
        var request = try request("GET", source.path + "/filament-requirements", query)
        request.isSlow = true
        return try await decode(FilamentsPayload.self, from: exchange(request).body).filaments
    }

    func plateImage(of source: PrintSource, plate: Int) async throws -> Data {
        try await call("GET", source.path + "/plate-thumbnail/\(plate)")
    }

    /// The options of a print that names none.
    func defaultPrintOptions() async throws -> PrintOptions {
        try await get("settings/", as: DefaultsPayload.self).options
    }

    func startPrint(_ order: PrintOrder) async throws {
        _ = try await call("POST", "queue/", body: order)
    }
}
