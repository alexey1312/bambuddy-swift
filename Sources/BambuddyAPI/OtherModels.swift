import Foundation

public struct AuthStatus: Equatable, Sendable, Decodable {
    public var isEnabled: Bool

    public init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }

    public init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        // This field is the proof that the answer is from a Bambuddy server.
        guard let isEnabled = source.bool("auth_enabled") else { throw APIError.badAnswer }
        self.isEnabled = isEnabled
    }
}

public enum LoginResult: Equatable, Sendable {
    case signedIn(token: String)
    case needsCode(CodeChallenge)
}

/// The second step of a sign-in. It exists only in memory.
public struct CodeChallenge: Equatable, Sendable {
    public var ticket: String
    /// The server ties the ticket to this cookie.
    public var cookie: String?
    public var methods: [String]

    public init(ticket: String, cookie: String? = nil, methods: [String]) {
        self.ticket = ticket
        self.cookie = cookie
        self.methods = methods
    }
}

struct LoginPayload: Decodable {
    let result: LoginResult

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        if let token = source.string("access_token") {
            result = .signedIn(token: token)
        } else if source.bool("requires_2fa") == true, let ticket = source.string("pre_auth_token") {
            result = .needsCode(CodeChallenge(
                ticket: ticket, methods: source.value("two_fa_methods", [String].self) ?? [],
            ))
        } else {
            throw APIError.badAnswer
        }
    }
}

struct TokenPayload: Decodable {
    let token: String
}

struct NamePayload: Decodable {
    let name: String?

    init(from decoder: any Decoder) throws {
        name = try LenientContainer(decoder).string("username")
    }
}

struct SettingsPayload: Decodable {
    let lowPercent: Double?
    let hasSlicer: Bool
    let currency: String?
    let usesSpoolman: Bool
    let checksFirmware: Bool?

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        usesSpoolman = source.bool("spoolman_enabled") ?? false
        checksFirmware = source.bool("check_printer_firmware")
        lowPercent = source.double("low_stock_threshold")
        hasSlicer = source.bool("use_slicer_api") ?? false
        currency = source.string("currency")
    }
}

struct VersionPayload: Decodable {
    let version: String?

    init(from decoder: any Decoder) throws {
        version = try LenientContainer(decoder).string("version")
    }
}

public struct QueueItem: Codable, Equatable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable {
        case pending, printing, other
    }

    public var id: Int
    public var status: Status
    public var name: String
    public var printerID: Int?
    /// The name of the printer, or the model when each printer of this model can take the item.
    public var printerName: String?
    public var position: Int
    public var archiveID: Int?
    /// The file of the library, when the item did not come from an old print.
    public var fileID: Int?
    public var seconds: Int?
    public var grams: Double?
    public var material: String?
    public var color: String?
    public var scheduledAt: Date?
    public var needsManualStart: Bool
    public var lacksFilament: Bool
    public var waitingReason: String?

    public init(
        id: Int, status: Status = .pending, name: String, printerID: Int? = nil, printerName: String? = nil,
        position: Int, archiveID: Int? = nil, fileID: Int? = nil, seconds: Int? = nil, grams: Double? = nil,
        material: String? = nil, color: String? = nil, scheduledAt: Date? = nil, needsManualStart: Bool = false,
        lacksFilament: Bool = false,
        waitingReason: String? = nil,
    ) {
        self.id = id
        self.status = status
        self.name = name
        self.printerID = printerID
        self.printerName = printerName
        self.position = position
        self.archiveID = archiveID
        self.fileID = fileID
        self.seconds = seconds
        self.grams = grams
        self.material = material
        self.color = color
        self.scheduledAt = scheduledAt
        self.needsManualStart = needsManualStart
        self.lacksFilament = lacksFilament
        self.waitingReason = waitingReason
    }
}

public extension QueueItem {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id()
        status = source.string("status").flatMap(Status.init) ?? .other
        name = source.string("archive_name") ?? source.string("library_file_name")
            ?? source.string("label") ?? "#\(id)"
        printerID = source.int("printer_id")
        printerName = source.string("printer_name") ?? source.string("target_model")
        position = source.int("position") ?? 0
        archiveID = source.int("archive_id")
        fileID = source.int("library_file_id")
        seconds = source.int("print_time_seconds")
        grams = source.double("filament_used_grams")
        material = source.string("filament_type")
        color = source.string("filament_color").flatMap(HexColor.first)
        scheduledAt = source.date("scheduled_time")
        needsManualStart = source.bool("manual_start") ?? false
        lacksFilament = source.bool("filament_short") ?? false
        waitingReason = source.string("waiting_reason")
    }
}

public struct ArchivedPrint: Codable, Equatable, Sendable, Identifiable {
    public enum Result: String, Codable, Sendable {
        case completed, failed, cancelled, printing, archived
    }

    public var id: Int
    public var name: String
    public var printerID: Int?
    public var result: Result
    public var completedAt: Date?
    public var seconds: Int?
    public var grams: Double?
    public var material: String?
    public var color: String?
    public var layerHeight: Double?
    public var totalLayers: Int?
    public var isFavorite: Bool
    public var failureReason: String?
    public var cost: Double?
    public var printCount: Int
    public var hasImage: Bool
    /// Apple devices play this video. The server converts other formats after some time.
    public var hasTimelapse = false
    public var projectID: Int?
    public var projectName: String?

    public init(
        id: Int, name: String, printerID: Int? = nil, result: Result = .completed, completedAt: Date? = nil,
        seconds: Int? = nil, grams: Double? = nil, material: String? = nil, color: String? = nil,
        layerHeight: Double? = nil, totalLayers: Int? = nil, isFavorite: Bool = false, failureReason: String? = nil,
        cost: Double? = nil, printCount: Int = 1, hasImage: Bool = false,
    ) {
        self.id = id
        self.name = name
        self.printerID = printerID
        self.result = result
        self.completedAt = completedAt
        self.seconds = seconds
        self.grams = grams
        self.material = material
        self.color = color
        self.layerHeight = layerHeight
        self.totalLayers = totalLayers
        self.isFavorite = isFavorite
        self.failureReason = failureReason
        self.cost = cost
        self.printCount = printCount
        self.hasImage = hasImage
    }
}

public extension ArchivedPrint {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id()
        name = source.string("print_name") ?? source.string("filename") ?? "#\(id)"
        printerID = source.int("printer_id")
        result = switch source.string("status") {
        case "completed": .completed
        case "failed": .failed
        case "cancelled", "stopped", "aborted": .cancelled
        case "printing": .printing
        default: .archived
        }
        hasTimelapse = source.string("timelapse_path")?.lowercased().hasSuffix(".mp4") ?? false
        completedAt = source.date("completed_at") ?? source.date("created_at")
        seconds = source.int("actual_time_seconds") ?? source.int("print_time_seconds")
        grams = source.double("filament_used_grams")
        material = source.string("filament_type")
        color = source.string("filament_color").flatMap(HexColor.first)
        layerHeight = source.double("layer_height")
        totalLayers = source.int("total_layers")
        isFavorite = source.bool("is_favorite") ?? false
        failureReason = source.string("failure_reason")
        cost = source.double("cost").map { $0 + (source.double("energy_cost") ?? 0) }
        printCount = max(source.int("run_count") ?? 1, 1)
        hasImage = source.string("thumbnail_path") != nil
        projectID = source.int("project_id")
        projectName = source.string("project_name")
    }
}

public struct Spool: Codable, Equatable, Sendable, Identifiable {
    public static let defaultLowPercent = 20.0

    public var id: Int
    public var material: String
    public var subtype: String?
    public var brand: String?
    public var colorName: String?
    public var color: String?
    public var labelGrams: Double
    public var usedGrams: Double
    public var lowPercent: Int?
    public var place: String?
    public var pricePerKg: Double?
    public var isArchived = false
    public var tag: SpoolTag?

    public init(
        id: Int, material: String, subtype: String? = nil, brand: String? = nil, colorName: String? = nil,
        color: String? = nil, labelGrams: Double = 1000, usedGrams: Double = 0, lowPercent: Int? = nil,
        place: String? = nil, pricePerKg: Double? = nil,
    ) {
        self.pricePerKg = pricePerKg
        self.id = id
        self.material = material
        self.subtype = subtype
        self.brand = brand
        self.colorName = colorName
        self.color = color
        self.labelGrams = labelGrams
        self.usedGrams = usedGrams
        self.lowPercent = lowPercent
        self.place = place
    }

    public var remainingGrams: Double {
        max(labelGrams - usedGrams, 0)
    }

    /// From 0 to 1.
    public var remainingPart: Double {
        labelGrams > 0 ? min(remainingGrams / labelGrams, 1) : 0
    }

    public func isLow(serverLimit: Double) -> Bool {
        remainingPart * 100 < (lowPercent.map(Double.init) ?? serverLimit)
    }
}

public extension Spool {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id()
        material = source.string("material") ?? "?"
        subtype = source.string("subtype")
        brand = source.string("brand")
        colorName = source.string("color_name")
        color = source.string("rgba").flatMap(HexColor.first)
        labelGrams = source.double("label_weight") ?? 1000
        usedGrams = source.double("weight_used") ?? 0
        lowPercent = source.int("low_stock_threshold_pct")
        place = source.string("storage_location")
        pricePerKg = source.double("cost_per_kg")
        isArchived = source.string("archived_at") != nil
        tag = source.string("tag_uid").flatMap(SpoolTag.init)
    }
}

/// The server writes `#RRGGBB`, `RRGGBBAA` or a list with commas.
enum HexColor {
    static func first(_ text: String) -> String? {
        let part = text.split(whereSeparator: { $0 == "," || $0 == ";" }).first ?? ""
        let hex = part.trimmingCharacters(in: CharacterSet(charactersIn: "# ")).prefix(6).uppercased()
        return hex.count == 6 && hex.allSatisfy(\.isHexDigit) ? hex : nil
    }
}

/// A live message of the server.
public enum ServerEvent: Equatable, Sendable {
    case status(printerID: Int, PrinterStatus)
    /// A print started or ended, or the archive changed.
    case archiveChanged
    case inventoryChanged
    case queueChanged
    case libraryChanged
    /// A message that the app does not use. It proves that the connection works.
    case other
}

extension ServerEvent {
    private struct Envelope: Decodable {
        let type: String
        let printerID: Int?
        let payload: StatusPayload?

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            type = source.string("type") ?? ""
            printerID = source.int("printer_id")
            payload = type == "printer_status" ? source.value("data", StatusPayload.self) : nil
        }
    }

    init(text: String) {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: Data(text.utf8)) else {
            self = .other
            return
        }
        if let id = envelope.printerID, let payload = envelope.payload {
            self = .status(printerID: id, payload.status)
        } else if envelope.type.hasPrefix("archive_") || envelope.type.hasPrefix("print_") {
            self = .archiveChanged
        } else if envelope.type.hasPrefix("inventory_") || envelope.type.hasPrefix("spool_") {
            self = .inventoryChanged
        } else if envelope.type.hasPrefix("queue_") {
            self = .queueChanged
        } else if envelope.type.hasPrefix("library_") {
            self = .libraryChanged
        } else {
            self = .other
        }
    }
}
