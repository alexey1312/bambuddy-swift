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
    /// The answers that the app can send.
    public var answers: [ProblemAnswer] = []
    /// The job of the problem. The printer compares it with an answer.
    public var job: String?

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
    /// The place that has no filament.
    enum EmptyPlace: Equatable, Sendable {
        /// The same number as `FilamentSlot.id`.
        case slot(Int)
        case external
    }

    /// The module 07 is the AMS: `07`, the unit, `2` and the slot, `00`, and then the problem `0002 0001`.
    /// The unit `FF` is the holder outside of the AMS.
    var emptyPlace: EmptyPlace? {
        let digits = code.uppercased().filter(\.isHexDigit)
        guard digits.count == 16, digits.hasPrefix("07"), digits.hasSuffix("0000020001") else { return nil }
        let parts = Array(digits)
        if parts[2 ... 3] == ["F", "F"] {
            return .external
        }
        guard parts[4] == "2", let unit = Int(String(parts[2 ... 3]), radix: 16), unit < 4,
              let slot = parts[5].hexDigitValue, slot < 4
        else { return nil }
        return .slot(unit * 4 + slot)
    }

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
        job = source.string("job_id")
        let actions = source.list("actions", String.self)
        hasAction = !actions.isEmpty
        answers = hasFullCode ? ProblemAnswer.known(actions) : []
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
    /// The filament is in a nozzle.
    public var isLoaded = false
    /// The number inside the unit. The inventory uses it.
    public var tray: Int?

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
    /// The slots of a rack AMS feed one nozzle each.
    public var rack: Rack?
    /// The only nozzle that this unit feeds. nil when it feeds each nozzle.
    public var nozzle: Int?
    /// nil for a unit without a dryer.
    public var dryer: Dryer?

    public enum Rack: String, Codable, Sendable {
        case ams3H = "AMS 3H", ams3P = "AMS 3P"
    }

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
    /// The speed in percent of each fan that the printer has.
    public var fans: [Fan: Int] = [:]
    /// The printer moves filament to a nozzle or away from it.
    public var isChangingFilament = false
    /// The nozzle that a load must name: only a printer with a switch for the filament needs it.
    public var loadNozzle: Int?
    public var hasChamberHeater = false
    public var canDry = false
    public var canDryDuringPrint = false
    /// The dryer works only from the display of the printer.
    public var driesFromDisplayOnly = false
    /// The number of objects in the current print.
    public var objectCount = 0
    /// nil when the server sends no checks.
    public var checks: PrintChecks?
    /// The printer calibrates itself. The phase is then `busy`.
    public var isCalibrating = false
    public var calibrationStep: CalibrationStep?

    public init() {}

    public var slots: [FilamentSlot] {
        units.flatMap(\.slots) + external
    }

    public var hasRack: Bool {
        units.contains { $0.rack != nil }
    }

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
        let isInNozzle: Bool?

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            let id = try source.id()
            let material = source.string("tray_type")
            let color = source.string("tray_color").map { String($0.prefix(6)).uppercased() }
            let remaining = source.int("remain").flatMap { (0 ... 100).contains($0) ? $0 : nil }
            self.id = id
            isInNozzle = source.bool("in_hotend")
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
            let type = source.int("ams_type") ?? (id == 32 ? 6 : id == 33 ? 7 : 0)
            let slots = source.list("tray", Tray.self).map { tray in
                var slot = tray.slot
                slot.id = Self.number(unit: id, type: type, tray: tray.id)
                slot.isLoaded = tray.isInNozzle ?? false
                slot.tray = tray.id
                return slot
            }
            var unit = FilamentUnit(
                id: id,
                isHighTemperature: source.bool("is_ams_ht") ?? (id >= 128),
                humidity: source.int("humidity"),
                temperature: source.double("temp"),
                slots: slots,
            )
            unit.rack = type == 6 ? .ams3H : type == 7 ? .ams3P : nil
            unit.dryer = Self.dryer(source, type: type)
            self.unit = unit
        }

        /// The printer counts the trays of each type of AMS in its own range.
        private static func number(unit: Int, type: Int, tray: Int) -> Int {
            // An AMS HT has one slot, and its unit number is also the tray number.
            if unit >= 128 {
                return unit
            }
            return switch type {
            case 5: 24 + tray
            case 6: 28 + tray
            case 7: 37 + tray
            default: unit * 4 + tray
            }
        }

        private static func dryer(_ source: LenientContainer, type: Int) -> Dryer? {
            let module = source.string("module_type")
            guard module == "n3f" || module == "n3s" || type == 6 else { return nil }
            var dryer = Dryer(limit: module == "n3f" ? 65 : 85)
            let isStalled = source.bool("dry_countdown_stalled") ?? false
            dryer.minutes = isStalled ? 0 : max(source.int("dry_time") ?? 0, 0)
            dryer.target = source.int("dry_target_temp")
            dryer.obstacle = dryer.isOn ? nil : Dryer.Obstacle(codes: source.value("dry_sf_reason", [Int].self) ?? [])
            return dryer
        }
    }

    private struct Switch: Decodable {
        let isInstalled: Bool

        init(from decoder: any Decoder) throws {
            isInstalled = try LenientContainer(decoder).bool("installed") ?? false
        }
    }

    private struct NozzleSlot: Decodable {
        let unit, slot: Int?

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            let hasFilament = source.bool("has_filament") ?? false
            unit = hasFilament ? source.int("ams_id") : nil
            slot = source.int("slot_id")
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
        Self.readCalibration(source, &status)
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
        Self.readNozzles(source, &status)
        status.external = source.list("vt_tray", Tray.self).map(\.slot)
        // 255 means that no filament is loaded.
        status.activeSlot = source.int("tray_now").flatMap { $0 == 255 ? nil : $0 }
        status.speed = source.int("speed_level").flatMap(PrintSpeed.init)
        status.isLightOn = source.bool("chamber_light")
        status.isDoorOpen = source.bool("door_open")
        // The server can keep the request of the last print after the next print starts.
        status.needsClearPlate = !status.phase.hasPrint && source.bool("awaiting_plate_clear") ?? false
        status.archiveID = source.int("current_archive_id")
        status.signal = source.int("wifi_signal").flatMap { $0 == 0 ? nil : $0 }
        status.firmware = source.string("firmware_version")
        Self.readTools(source, &status)
        Self.markLoadedSlots(source, &status)
        self.status = status
    }

    /// The printer reports its own calibration as a print. Without this change, the app shows a print
    /// that no person started, and says that it is finished.
    private static func readCalibration(_ source: LenientContainer, _ status: inout PrinterStatus) {
        guard PrinterStatus.isCalibration(file: source.string("gcode_file"), job: source.string("subtask_name"))
        else { return }
        if status.phase.hasPrint || status.phase == .busy {
            status.phase = .busy
            status.isCalibrating = true
            status.calibrationStep = CalibrationStep(stage: source.int("stg_cur"))
        } else if status.phase == .finished || status.phase == .failed {
            status.phase = .idle
        }
        (status.jobName, status.stage, status.progress, status.remainingMinutes) = (nil, nil, nil, nil)
        (status.layer, status.totalLayers) = (nil, nil)
    }

    /// On a printer with two nozzles, a tube connects each unit to one of them. A switch connects it to both.
    private static func readNozzles(_ source: LenientContainer, _ status: inout PrinterStatus) {
        guard source.value("fila_switch", Switch.self)?.isInstalled != true,
              let nozzles = source.value("ams_extruder_map", [String: JSONNumber].self)
        else { return }
        for index in status.units.indices where status.units[index].rack == nil {
            status.units[index].nozzle = nozzles[String(status.units[index].id)]?.value.map { Int($0) }
        }
    }

    private static func readTools(_ source: LenientContainer, _ status: inout PrinterStatus) {
        let fans: [(Fan, String)] = [
            (.part, "cooling_fan_speed"), (.aux, "big_fan1_speed"), (.secondAux, "left_aux_fan_speed"),
            (.chamber, "big_fan2_speed"),
        ]
        for (fan, name) in fans {
            status.fans[fan] = source.int(name)
        }
        status.isChangingFilament = source.int("ams_status_main") == 1
        if source.value("fila_switch", Switch.self)?.isInstalled == true {
            status.loadNozzle = source.int("active_extruder") ?? 0
        }
        status.hasChamberHeater = source.bool("supports_chamber_heater") ?? false
        status.canDry = source.bool("supports_drying") ?? false
        status.canDryDuringPrint = source.bool("supports_drying_while_printing") ?? false
        status.driesFromDisplayOnly = source.bool("drying_screen_only") ?? false
        status.objectCount = source.int("printable_objects_count") ?? 0
        status.checks = source.value("print_options", PrintChecksPayload.self)?.checks
    }

    /// `tray_now` names one slot. A printer with two nozzles also reports the slot of each nozzle.
    private static func markLoadedSlots(_ source: LenientContainer, _ status: inout PrinterStatus) {
        let feeds = (source.value("extruder_slots", [String: NozzleSlot].self) ?? [:]).values
        for unit in status.units.indices {
            for index in status.units[unit].slots.indices {
                let feedsNozzle = feeds.contains { $0.unit == status.units[unit].id && $0.slot == index }
                if feedsNozzle || status.units[unit].slots[index].id == status.activeSlot {
                    status.units[unit].slots[index].isLoaded = true
                }
            }
        }
        for index in status.external.indices where status.external[index].id == status.activeSlot {
            status.external[index].isLoaded = true
        }
    }
}

/// A number, or nil for each other JSON value.
struct JSONNumber: Decodable {
    let value: Double?

    init(from decoder: any Decoder) throws {
        value = try? decoder.singleValueContainer().decode(Double.self)
    }
}
