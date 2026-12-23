import Foundation

/// The settings of a printer on the server.
public struct Printer: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var model: String?
    public var location: String?
    public var isActive: Bool
    public var cameraRotation: Int

    public init(
        id: Int, name: String, model: String? = nil, location: String? = nil,
        isActive: Bool = true, cameraRotation: Int = 0,
    ) {
        self.id = id
        self.name = name
        self.model = model
        self.location = location
        self.isActive = isActive
        self.cameraRotation = cameraRotation
    }
}

public extension Printer {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id()
        name = source.string("name") ?? "#\(id)"
        model = source.string("model")
        location = source.string("location")
        isActive = source.bool("is_active") ?? true
        cameraRotation = source.int("camera_rotation") ?? 0
    }
}

/// What a printer does now.
public enum PrinterPhase: String, Codable, Sendable, CaseIterable {
    case offline, idle, preparing, printing, paused, finished, failed
    /// The printer is connected but has not sent a report yet.
    case unknown
    /// A state that this version of the app does not know.
    case busy

    init(state: String?, connected: Bool) {
        guard connected else {
            self = .offline
            return
        }
        self = switch state?.uppercased() {
        case "RUNNING": .printing
        case "PAUSE", "PAUSED": .paused
        case "PREPARE", "SLICING", "INIT": .preparing
        case "FINISH", "FINISHED": .finished
        case "FAILED": .failed
        case "IDLE": .idle
        case nil, "UNKNOWN": .unknown
        default: .busy
        }
    }

    public var hasPrint: Bool {
        self == .printing || self == .paused || self == .preparing
    }
}

public struct Temperature: Codable, Equatable, Sendable {
    public var current: Double
    public var target: Double?

    public init(_ current: Double, target: Double? = nil) {
        self.current = current
        self.target = target
    }
}

public enum PrintSpeed: Int, Codable, Sendable, CaseIterable {
    case silent = 1, standard, sport, ludicrous
}

/// A problem that the printer reports (HMS: health management system).
public struct PrinterProblem: Codable, Equatable, Sendable, Identifiable {
    public enum Severity: Int, Codable, Sendable {
        case error = 1, warning, notice
    }

    public var code: String
    public var severity: Severity
    public var text: String?
    /// The printer waits for an answer to this problem.
    public var hasAction: Bool

    public var id: String {
        code
    }

    public var needsUser: Bool {
        severity != .notice || hasAction
    }

    public init(code: String, severity: Severity, text: String? = nil, hasAction: Bool = false) {
        self.code = code
        self.severity = severity
        self.text = text
        self.hasAction = hasAction
    }
}

public extension PrinterProblem {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        // The server uses the severity 0 for an invalid level.
        guard let code = source.string("full_code") ?? source.string("code"),
              let severity = source.int("severity").flatMap(Severity.init)
        else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "problem"))
        }
        self.code = code
        self.severity = severity
        text = source.string("description")
        hasAction = source.value("actions", [String].self).map { !$0.isEmpty } ?? false
    }
}

/// One place for filament: a slot of an AMS or the external spool.
public struct FilamentSlot: Codable, Equatable, Sendable, Identifiable {
    /// The number of the tray for the whole printer: `tray_now` uses the same number.
    public var id: Int
    public var material: String?
    public var name: String?
    /// `RRGGBB`, without the alpha part.
    public var color: String?
    /// From 0 to 100; nil when the spool has no tag.
    public var remaining: Int?
    public var isEmpty: Bool

    public init(
        id: Int, material: String?, name: String? = nil, color: String? = nil,
        remaining: Int? = nil, isEmpty: Bool = false,
    ) {
        self.id = id
        self.material = material
        self.name = name
        self.color = color
        self.remaining = remaining
        self.isEmpty = isEmpty
    }
}

public struct FilamentUnit: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var isHighTemperature: Bool
    /// Percent of relative humidity.
    public var humidity: Int?
    public var temperature: Double?
    public var slots: [FilamentSlot]

    public init(
        id: Int, isHighTemperature: Bool = false, humidity: Int? = nil,
        temperature: Double? = nil, slots: [FilamentSlot],
    ) {
        self.id = id
        self.isHighTemperature = isHighTemperature
        self.humidity = humidity
        self.temperature = temperature
        self.slots = slots
    }
}

/// The part of the status that the app shows.
public struct PrinterStatus: Codable, Equatable, Sendable {
    public var phase: PrinterPhase = .offline
    public var jobName: String?
    /// From 0 to 100.
    public var progress: Double?
    public var remainingMinutes: Int?
    public var layer: Int?
    public var totalLayers: Int?
    public var stage: String?
    public var nozzle: Temperature?
    public var secondNozzle: Temperature?
    public var bed: Temperature?
    public var chamber: Temperature?
    public var problems: [PrinterProblem] = []
    public var units: [FilamentUnit] = []
    public var external: [FilamentSlot] = []
    /// The number of the tray that feeds the nozzle.
    public var activeSlot: Int?
    public var speed: PrintSpeed?
    public var isLightOn: Bool?
    public var isDoorOpen: Bool?
    public var needsClearPlate = false
    public var archiveID: Int?
    /// The WiFi signal in dBm.
    public var signal: Int?
    public var firmware: String?

    public init() {}

    public var needsUser: Bool {
        needsClearPlate || phase == .paused || phase == .failed
            || (phase != .offline && problems.contains(where: \.needsUser))
    }
}

/// The status as the server sends it, in REST and in the WebSocket.
struct StatusPayload: Decodable {
    let status: PrinterStatus

    private struct Tray: Decodable {
        let id: Int
        let slot: FilamentSlot

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            let id = try source.id()
            let material = source.string("tray_type")
            let color = source.string("tray_color").map { String($0.prefix(6)).uppercased() }
            let remaining = source.int("remain").flatMap { (0 ... 100).contains($0) ? $0 : nil }
            self.id = id
            slot = FilamentSlot(
                id: id,
                material: material,
                name: source.string("tray_sub_brands"),
                color: color.flatMap { $0.count == 6 ? $0 : nil },
                remaining: material == nil ? nil : remaining,
                isEmpty: material == nil,
            )
        }
    }

    private struct Unit: Decodable {
        let unit: FilamentUnit

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            let id = try source.id()
            let slots = source.list("tray", Tray.self).map { tray in
                var slot = tray.slot
                // An AMS HT has one slot, and its unit number is also the tray number.
                slot.id = id >= 128 ? id : id * 4 + tray.id
                return slot
            }
            unit = FilamentUnit(
                id: id,
                isHighTemperature: source.bool("is_ams_ht") ?? (id >= 128),
                humidity: source.int("humidity"),
                temperature: source.double("temp"),
                slots: slots,
            )
        }
    }

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        var status = PrinterStatus()
        status.phase = PrinterPhase(state: source.string("state"), connected: source.bool("connected") ?? false)
        if status.phase.hasPrint || status.phase == .busy || status.phase == .finished || status.phase == .failed {
            status.jobName = source.string("subtask_name") ?? source.string("current_print")
            status.progress = source.double("progress").map { min(max($0, 0), 100) }
            status.layer = source.int("layer_num")
            status.totalLayers = source.int("total_layers").flatMap { $0 > 0 ? $0 : nil }
        }
        if status.phase.hasPrint || status.phase == .busy {
            status.remainingMinutes = source.int("remaining_time")
            status.stage = source.string("stg_cur_name")
        }
        let temperatures = source.value("temperatures", [String: JSONNumber].self) ?? [:]
        func temperature(_ name: String) -> Temperature? {
            temperatures[name]?.value.map { Temperature($0, target: temperatures[name + "_target"]?.value) }
        }
        status.nozzle = temperature("nozzle")
        status.secondNozzle = temperature("nozzle_2")
        status.bed = temperature("bed")
        status.chamber = temperature("chamber")
        status.problems = source.list("hms_errors", PrinterProblem.self)
        status.units = source.list("ams", Unit.self).map(\.unit)
        status.external = source.list("vt_tray", Tray.self).map(\.slot)
        // 255 means that no filament is loaded.
        status.activeSlot = source.int("tray_now").flatMap { $0 == 255 ? nil : $0 }
        status.speed = source.int("speed_level").flatMap(PrintSpeed.init)
        status.isLightOn = source.bool("chamber_light")
        status.isDoorOpen = source.bool("door_open")
        status.needsClearPlate = source.bool("awaiting_plate_clear") ?? false
        status.archiveID = source.int("current_archive_id")
        status.signal = source.int("wifi_signal").flatMap { $0 == 0 ? nil : $0 }
        status.firmware = source.string("firmware_version")
        self.status = status
    }
}

/// A number, or nil for each other JSON value.
struct JSONNumber: Decodable {
    let value: Double?

    init(from decoder: any Decoder) throws {
        value = try? decoder.singleValueContainer().decode(Double.self)
    }
}
