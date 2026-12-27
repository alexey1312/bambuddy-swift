import Foundation

/// The object of a print. The name selects the picture.
public struct DemoObject: Equatable, Sendable {
    public var name: String
    public var shape: String
    public var minutes: Int
    public var grams: Double
    public var layers: Int
    public var material: String
    public var color: String
}

public struct DemoPrinter: Sendable {
    public enum Activity: Sendable {
        case idle, printing, paused, finished, offline
    }

    public var id: Int
    public var name: String
    public var model: String
    public var activity: Activity
    public var job: DemoObject?
    /// The printed part when `since` was set.
    public var doneBefore = 0.0
    public var since: Date
    public var speed = 2
    public var isLightOn = true
    public var needsClearPlate = false
    public var nozzleTarget = 0
    public var bedTarget = 0
    public var problem: (code: String, severity: Int, text: String, actions: [String])?
    /// Material, color and rest in percent for each slot of the AMS.
    public var slots: [(material: String, name: String, color: String, rest: Int)] = []
    public var activeSlot = 255
    public var hasChamber = true
    public var hasChamberHeater = false
    public var chamberTarget = 0
    /// Speed in percent. The names are the names of the server.
    public var fans = ["part": 0, "aux": 0, "chamber": 0]
    /// The type of the AMS: 1 without a dryer, 3 with one, 6 for a rack of nozzles.
    public var unitType = 1
    public var dryUntil: Date?
    public var dryTarget = 0
    public var dryReasons: [Int] = []
    public var driesFromDisplayOnly = false
    /// The filament change goes on until this time.
    public var changeEnd: Date?
    /// Name, position on the plate in mm.
    public var objects: [(name: String, x: Double, y: Double)] = []
    public var skipped: Set<Int> = []
    public var hasTwoNozzles = false
    public var checks = DemoChecks()
    var calibration: DemoCalibration?
    public var firmware = "01.08.02.00"

    static let firstObject = 501

    /// The number that a person entered for a new printer.
    var newSerial: String?

    var serial: String {
        newSerial ?? "00M00A00000000\(id)"
    }

    func isChanging(at now: Date) -> Bool {
        changeEnd.map { $0 > now } ?? false
    }

    /// The status of this printer changes without a command.
    func isBusy(at now: Date) -> Bool {
        activity == .printing || calibration != nil || changeEnd.map { $0.addingTimeInterval(6) > now } ?? false
    }

    public func part(at now: Date) -> Double {
        guard let job, activity == .printing else { return activity == .finished ? 1 : doneBefore }
        let pace: Double = switch speed {
        case 1: 0.5
        case 3: 1.24
        case 4: 1.66
        default: 1
        }
        let minutes: Double = now.timeIntervalSince(since) / 60 * pace
        return min(doneBefore + minutes / Double(job.minutes), 1)
    }

    mutating func finishIfDone(at now: Date) -> Bool {
        if let run = calibration, run.stage(at: now) == nil {
            calibration = nil
            return true
        }
        guard activity == .printing, part(at: now) >= 1 else { return false }
        activity = .finished
        needsClearPlate = true
        nozzleTarget = 0
        bedTarget = 0
        return true
    }

    mutating func perform(_ command: String, _ query: [String: String], at now: Date) {
        let part = part(at: now)
        func keepPart() {
            doneBefore = part
            since = now
        }
        switch command {
        case "print/pause" where activity == .printing:
            keepPart()
            activity = .paused
        case "print/resume" where activity == .paused:
            keepPart()
            activity = .printing
            problem = nil
        case "print/stop":
            activity = .idle
            job = nil
            doneBefore = 0
            problem = nil
            nozzleTarget = 0
            bedTarget = 0
            activeSlot = 255
        case "clear-plate":
            needsClearPlate = false
            activity = .idle
            job = nil
            doneBefore = 0
        case "print-speed":
            keepPart()
            speed = Int(query["mode"] ?? "") ?? speed
        case "chamber-light": isLightOn = query["on"] == "true"
        case "temperature/nozzle": nozzleTarget = Int(query["target"] ?? "") ?? 0
        case "temperature/bed": bedTarget = Int(query["target"] ?? "") ?? 0
        case "hms/clear": problem = nil
        default: performTool(command, query, at: now)
        }
    }

    /// The path after the number of the printer, and the body of the request.
    mutating func perform(_ path: ArraySlice<String>, _ query: [String: String], _ body: Data?, at now: Date) {
        guard path.last == "execute-action", let body else {
            return perform(path.joined(separator: "/"), query, at: now)
        }
        answer((try? JSONDecoder().decode([String: String].self, from: body))?["action"] ?? "", at: now)
    }

    /// The answer of a person to a problem.
    private mutating func answer(_ action: String, at now: Date) {
        switch action {
        case "STOP_PRINTING": perform("print/stop", [:], at: now)
        // The problem stays, only the sound ends.
        case "TURN_OFF_FIRE_ALARM": break
        case _ where action.contains("RESUME") || action.hasPrefix("IGNORE") || action == "PROCEED":
            perform("print/resume", [:], at: now)
        default: problem = nil
        }
    }

    private mutating func performTool(_ command: String, _ query: [String: String], at now: Date) {
        func number(_ name: String) -> Int {
            Int(query[name] ?? "") ?? 0
        }
        switch command {
        case "temperature/chamber": chamberTarget = number("target")
        // A real printer has 16 speeds.
        case "fan-speed":
            fans[query["fan"] ?? ""] = Int((Double(number("speed")) / 100 * 15).rounded() / 15 * 100)
        case "ams/load":
            activeSlot = number("tray_id")
            changeEnd = now.addingTimeInterval(8)
        case "ams/unload":
            activeSlot = 255
            changeEnd = now.addingTimeInterval(8)
        case "drying/start":
            dryUntil = now.addingTimeInterval(Double(number("duration")) * 3600)
            dryTarget = number("temp")
        case "drying/stop": dryUntil = nil
        case "calibration": calibration = DemoCalibration(query, at: now)
        case "print-options": checks.set(query, at: now)
        default: break
        }
    }

    var objectList: DemoServer.JSON {
        [
            "objects": objects.enumerated().map { index, object in
                [
                    "id": Self.firstObject + index, "name": object.name, "x": object.x, "y": object.y,
                    "skipped": skipped.contains(Self.firstObject + index),
                ] as DemoServer.JSON
            },
            "total": objects.count, "skipped_count": skipped.count, "is_printing": true, "bbox_all": NSNull(),
        ]
    }

    var settings: DemoServer.JSON {
        [
            "id": id, "name": name, "model": model, "is_active": true, "camera_rotation": 0, "location": NSNull(),
            "ip_address": address, "serial_number": serial,
            // The server gives the code to an administrator. The app must ignore it.
            "access_code": "demo-secret",
        ]
    }

    func status(at now: Date) -> DemoServer.JSON {
        let part = part(at: now)
        let state = switch activity {
        case .idle: "IDLE"
        case .printing: "RUNNING"
        case .paused: "PAUSE"
        case .finished: "FINISH"
        case .offline: "RUNNING"
        }
        // A small wave makes the values look measured.
        let wave = sin(now.timeIntervalSinceReferenceDate / 7)
        var temperatures: DemoServer.JSON = [
            "nozzle": nozzleTarget > 0 ? Double(nozzleTarget) + wave : 24.0, "nozzle_target": nozzleTarget,
            "bed": bedTarget > 0 ? Double(bedTarget) + wave / 3 : 23.0, "bed_target": bedTarget,
        ]
        if hasChamber {
            temperatures["chamber"] = chamberTarget > 0 ? Double(chamberTarget) - 2 : bedTarget > 0 ? 36.0 : 25.0
            if hasChamberHeater {
                temperatures["chamber_target"] = chamberTarget
            }
        }
        if hasTwoNozzles {
            temperatures["nozzle_2"] = 24.0
            temperatures["nozzle_2_target"] = 0
        }
        var status: DemoServer.JSON = [
            "id": id, "name": name, "connected": activity != .offline, "state": state, "progress": part * 100,
            "temperatures": temperatures, "speed_level": speed, "chamber_light": isLightOn, "door_open": false,
            "awaiting_plate_clear": needsClearPlate, "tray_now": isChanging(at: now) ? 255 : activeSlot,
            "wifi_signal": -52,
            "firmware_version": firmware, "vt_tray": [DemoServer.JSON](), "ams": [DemoServer.JSON](),
        ]
        status.merge(tools(at: now)) { $1 }
        status.merge(calibration?.json(at: now) ?? [:]) { $1 }
        if let job {
            status["subtask_name"] = job.name
            status["layer_num"] = Int(part * Double(job.layers))
            status["total_layers"] = job.layers
            status["remaining_time"] = Int((1 - part) * Double(job.minutes))
        }
        if let problem {
            status["hms_errors"] = [[
                "code": problem.code, "full_code": problem.code, "severity": problem.severity, "module": 7,
                "description": problem.text, "actions": problem.actions, "job_id": "demo-\(id)",
            ] as DemoServer.JSON]
        }
        if !slots.isEmpty {
            status["ams"] = [[
                "id": unitType == 6 ? 32 : 0, "humidity": 24, "temp": 26.5, "is_ams_ht": false, "ams_type": unitType,
                "module_type": unitType == 3 ? "n3f" : unitType == 6 ? "n10a" : "ams",
                "dry_time": dryUntil.map { max(Int($0.timeIntervalSince(now) / 60), 0) } ?? 0,
                "dry_target_temp": dryTarget, "dry_sf_reason": dryReasons,
                "tray": slots.enumerated().map { index, slot in
                    slot.material.isEmpty ? ["id": index] : [
                        "id": index, "tray_type": slot.material, "tray_sub_brands": slot.name,
                        "tray_color": slot.color + "FF", "remain": slot.rest,
                    ] as DemoServer.JSON
                },
            ] as DemoServer.JSON]
        }
        return status
    }

    private func tools(at now: Date) -> DemoServer.JSON {
        [
            "cooling_fan_speed": fans["part"] ?? NSNull(), "big_fan1_speed": fans["aux"] ?? NSNull(),
            "big_fan2_speed": fans["chamber"] ?? NSNull(), "ams_status_main": isChanging(at: now) ? 1 : 0,
            "supports_chamber_heater": hasChamberHeater, "supports_drying": unitType != 1 && !driesFromDisplayOnly,
            "supports_drying_while_printing": unitType == 3, "drying_screen_only": driesFromDisplayOnly,
            "printable_objects_count": job == nil ? 0 : objects.count, "print_options": checks.json(at: now),
        ]
    }

    func cameraImage(at now: Date) -> Data {
        DemoPictures.camera(job?.shape, part: part(at: now), isOpen: model.hasPrefix("A1"))
    }
}

struct DemoJob: Sendable {
    var id: Int
    var printer: Int?
    var archive: Int?
    var file: Int?
    var job: DemoObject
    var position: Int
    var needsManualStart = false
    var lacksFilament = false
    var startsAt: String?

    func json(status: String, printerName: String?) -> DemoServer.JSON {
        [
            "id": id, "status": status, "printer_id": printer ?? NSNull(), "printer_name": printerName ?? NSNull(),
            "archive_id": archive ?? NSNull(), "library_file_id": file ?? NSNull(), "archive_name": job.name,
            "position": position,
            "print_time_seconds": job.minutes * 60, "filament_used_grams": job.grams, "filament_type": job.material,
            "filament_color": "#" + job.color, "manual_start": needsManualStart, "filament_short": lacksFilament,
            "waiting_reason": NSNull(), "scheduled_time": startsAt ?? NSNull(),
        ]
    }
}

struct DemoPrint: Sendable {
    var id: Int
    var job: DemoObject
    var printer: Int
    var status = "completed"
    var completedAt: Date
    var isFavorite = false
    var reason: String?
    var video: Data?

    var json: DemoServer.JSON {
        [
            "id": id, "print_name": job.name, "filename": job.name + ".3mf", "printer_id": printer, "status": status,
            "completed_at": completedAt.formatted(.iso8601), "print_time_seconds": job.minutes * 60,
            "cost": cost, "filament_used_grams": job.grams, "filament_type": job.material,
            "filament_color": "#" + job.color,
            "layer_height": 0.2, "total_layers": job.layers, "is_favorite": isFavorite,
            "failure_reason": reason ?? NSNull(), "run_count": 1, "thumbnail_path": "demo",
            "timelapse_path": video == nil ? NSNull() : "demo.mp4" as Any,
        ]
    }
}

extension DemoPrint {
    /// One line of the short list for the statistics.
    var run: DemoServer.JSON {
        [
            "printer_id": printer, "status": status, "created_at": completedAt.formatted(.iso8601),
            // A print that did not end used a part of its time and its filament.
            "actual_time_seconds": job.minutes * (status == "completed" ? 60 : 20),
            "filament_used_grams": job.grams * (status == "completed" ? 1 : 0.35), "filament_type": job.material,
            "cost": cost, "energy_cost": Double(job.minutes) * 0.0004,
        ]
    }

    /// The price of all demo spools is 24 for one kilogram.
    var cost: Double {
        job.grams * (status == "completed" ? 1 : 0.35) * 0.024
    }
}

struct DemoContent {
    static let vase = DemoObject(
        name: "Spiral vase", shape: "vase", minutes: 156, grams: 86, layers: 310, material: "PLA", color: "22B69E",
    )
    static let stand = DemoObject(
        name: "Phone stand", shape: "stand", minutes: 48, grams: 32, layers: 140, material: "PLA", color: "FCFBF7",
    )
    static let tray = DemoObject(
        name: "Desk organizer", shape: "tray", minutes: 130, grams: 118, layers: 220, material: "PLA", color: "4281DC",
    )
    static let gear = DemoObject(
        name: "Drive gear", shape: "gear", minutes: 36, grams: 24, layers: 90, material: "PETG", color: "F3CA45",
    )
    static let box = DemoObject(
        name: "Parts box", shape: "box", minutes: 210, grams: 164, layers: 260, material: "PETG", color: "FF853D",
    )
    static let planter = DemoObject(
        name: "Ribbed planter", shape: "planter", minutes: 115, grams: 95, layers: 240, material: "PLA",
        color: "4281DC",
    )
    static let lamp = DemoObject(
        name: "Mushroom lamp", shape: "lamp", minutes: 200, grams: 142, layers: 330, material: "PLA", color: "DD5057",
    )

    let printers: [DemoPrinter]
    let queue: [DemoJob]
    let archive: [DemoPrint]

    private static func queue(archive prints: [DemoPrint]) -> [DemoJob] {
        func archiveID(_ job: DemoObject) -> Int? {
            prints.first { $0.job.name == job.name }?.id
        }
        return [
            DemoJob(id: 11, printer: 1, archive: archiveID(stand), job: stand, position: 1),
            DemoJob(
                id: 12,
                printer: 2,
                archive: archiveID(tray),
                job: tray,
                position: 2,
                needsManualStart: true,
            ),
            DemoJob(
                id: 13, printer: 3, archive: archiveID(gear), job: gear, position: 3,
                needsManualStart: true, lacksFilament: true,
            ),
            DemoJob(id: 14, printer: 1, archive: archiveID(planter), job: planter, position: 4),
            DemoJob(id: 15, printer: 2, archive: archiveID(lamp), job: lamp, position: 5),
        ]
    }

    init(start: Date) {
        printers = [
            DemoPrinter(
                id: 1, name: "Workshop", model: "X1C", activity: .printing, job: Self.vase, doneBefore: 0.46,
                since: start, nozzleTarget: 220, bedTarget: 55,
                slots: [
                    ("PLA", "PLA Basic", "22B69E", 72), ("PLA", "PLA Matte", "FCFBF7", 54),
                    ("PLA", "PLA Basic", "24282D", 36), ("PETG", "PETG HF", "FF853D", 8),
                ],
                activeSlot: 0, fans: ["part": 100, "aux": 40, "chamber": 60], unitType: 3,
            ),
            DemoPrinter(
                id: 2, name: "Studio", model: "A1", activity: .idle, since: start,
                slots: [
                    ("PLA", "PLA Basic", "4281DC", 62), ("PLA", "PLA Basic", "DD5057", 41),
                    ("", "", "", 0), ("", "", "", 0),
                ],
                hasChamber: false, fans: ["part": 0],
            ),
            DemoPrinter(
                id: 3, name: "Office", model: "P1S", activity: .paused, job: Self.box, doneBefore: 0.62, since: start,
                nozzleTarget: 245, bedTarget: 70,
                problem: (
                    "0700230000020001", 2, "AMS A slot 4 has run out of filament. Insert a new filament.",
                    ["FILAMENT_LOAD_RESUME", "STOP_PRINTING"],
                ),
                slots: [
                    ("PETG", "PETG HF", "F3CA45", 88), ("PETG", "PETG HF", "24282D", 47),
                    ("PLA", "PLA Basic", "FFFFFF", 23), ("PETG", "PETG HF", "FF853D", 0),
                ],
                activeSlot: 3, fans: ["part": 0, "aux": 0, "chamber": 40], unitType: 3, driesFromDisplayOnly: true,
                objects: [
                    ("Parts box 1", 62, 178), ("Parts box 2", 178, 182), ("Parts box 3", 70, 66),
                    ("Parts box lid", 184, 72),
                ],
            ),
        ]
        let recent: [(DemoObject, Int, String, String?)] = [
            (Self.planter, 2, "completed", nil), (Self.stand, 1, "completed", nil),
            (Self.gear, 3, "failed", "First layer did not stick"), (Self.vase, 1, "completed", nil),
            (Self.tray, 2, "completed", nil), (Self.lamp, 2, "completed", nil), (Self.box, 3, "cancelled", nil),
        ]
        // More than one page, so the demo also shows the next page.
        let prints = (0 ..< 42).map { index -> DemoPrint in
            let (job, printer, status, reason) = recent[index % recent.count]
            return DemoPrint(
                id: 106 - index, job: job, printer: printer, status: status,
                completedAt: start.addingTimeInterval(-Double(index * 17 + 2) * 3600),
                isFavorite: index == 0 || index == 3, reason: reason,
            )
        }
        archive = prints
        queue = Self.queue(archive: prints)
    }

    static var spools: [DemoServer.JSON] {
        let rows: [(String, String, String, String, String, Double, String)] = [
            ("PLA", "Basic", "Lagoon", "22B69E", "Bambu Lab", 280, "Workshop A1"),
            ("PLA", "Matte", "Porcelain", "FCFBF7", "Bambu Lab", 460, "Workshop A2"),
            ("PLA", "Basic", "Graphite", "24282D", "Polymaker", 640, "Workshop A3"),
            ("PETG", "HF", "Tangerine", "FF853D", "Bambu Lab", 920, "Workshop A4"),
            ("PLA", "Basic", "Ocean", "4281DC", "eSUN", 380, "Shelf"),
            ("PLA", "Basic", "Cherry", "DD5057", "Polymaker", 590, "Shelf"),
            ("PETG", "HF", "Lemon", "F3CA45", "Bambu Lab", 120, "Office A1"),
            ("TPU", "95A", "Black", "101010", "Bambu Lab", 870, "Dry box"),
        ]
        return rows.enumerated().map { index, row in
            [
                "id": index + 1, "material": row.0, "subtype": row.1, "color_name": row.2, "rgba": row.3 + "FF",
                "brand": row.4, "label_weight": 1000, "weight_used": row.5, "storage_location": row.6,
                "low_stock_threshold_pct": NSNull(), "cost_per_kg": 24.0,
            ]
        }
    }
}
