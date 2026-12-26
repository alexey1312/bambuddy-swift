import BambuddyAPI
import Foundation

/// The maintenance tasks and the plugs of the demo printers.
struct DemoCare {
    struct Task {
        let id: Int
        let printer: Int
        let name: String
        let unit: String
        let interval: Double
        var used: Double

        var json: DemoServer.JSON {
            let left = interval - used
            return [
                "id": id, "printer_id": printer, "maintenance_type_name": name, "enabled": true,
                "interval_hours": interval, "interval_type": unit,
                "hours_until_due": left, "days_until_due": unit == "days" ? left : NSNull(),
                "count_until_due": unit == "prints" ? left : NSNull(),
                "is_due": left <= 0, "is_warning": left > 0 && left <= interval / 10,
                "last_performed_at": NSNull(),
            ]
        }
    }

    var tasks = [1, 2, 3].flatMap(Self.tasks)

    private static func tasks(of printer: Int) -> [Task] {
        let first = printer * 10
        let plate = printer == 1 ? 31.0 : 9
        let rails = printer == 3 ? 47.0 : 22
        return [
            Task(id: first + 1, printer: printer, name: "Clean Build Plate", unit: "hours", interval: 25, used: plate),
            Task(
                id: first + 2,
                printer: printer,
                name: "Lubricate Linear Rails",
                unit: "hours",
                interval: 50,
                used: rails,
            ),
            Task(id: first + 3, printer: printer, name: "Check Belt Tension", unit: "hours", interval: 200, used: 85),
            Task(id: first + 4, printer: printer, name: "Clean Nozzle/Hotend", unit: "days", interval: 30, used: 12),
        ]
    }

    /// The printers with a plug and the state of it.
    var plugs = [1: true, 2: true]
}

extension DemoServer {
    /// Changes the plugs. A printer without an entry has no plug.
    public func setPlugs(_ plugs: [Int: Bool]) {
        care.plugs = plugs
    }

    func careRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        switch (entry.method, parts.count) {
        case ("GET", 3):
            let tasks = care.tasks.filter { $0.printer == Int(parts[2]) }
            return Self.json(["printer_id": Int(parts[2]) ?? 0, "maintenance_items": tasks.map(\.json)])
        case ("POST", 4):
            guard let index = care.tasks.firstIndex(where: { $0.id == Int(parts[2]) }) else {
                return Self.error(404, "Maintenance item not found")
            }
            care.tasks[index].used = 0
            return Self.json(care.tasks[index].json)
        default: return Self.error(404, "Not found")
        }
    }

    /// The number of a plug is the number of its printer plus 100.
    func plugRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        if entry.method == "GET", parts.count == 3, parts[1] == "by-printer", let printer = Int(parts[2]) {
            guard care.plugs[printer] != nil else { return HTTPResponse(status: 200, body: Data("null".utf8)) }
            return Self.json(["id": printer + 100, "name": "Plug \(printer)", "plug_type": "tasmota"])
        }
        guard parts.count == 3, let id = Int(parts[1]), let isOn = care.plugs[id - 100] else {
            return Self.error(404, "Smart plug not found")
        }
        if parts[2] == "control" {
            let isOn = entry.json?["action"] as? String == "on"
            care.plugs[id - 100] = isOn
            change(printer: id - 100) { printer in
                if !isOn {
                    printer.activity = .offline
                } else if printer.activity == .offline {
                    printer.activity = .idle
                }
            }
            return Self.json(["success": true])
        }
        let isPrinting = printers.first { $0.id == id - 100 }?.activity == .printing
        return Self.json([
            "state": isOn ? "ON" : "OFF", "reachable": true,
            "energy": ["power": isOn ? (isPrinting ? 118.0 : 9.0) : 0.0, "today": 0.84] as JSON,
        ])
    }

    func spoolRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        if parts.count > 1, parts[1] == "shopping-list" {
            return shoppingRoute(entry, parts)
        }
        if parts.count > 1, parts[1] == "assignments" {
            return placeRoute(entry, parts)
        }
        if entry.path == "inventory/usage" {
            return Self.json(plan.uses(now: now()))
        }
        if entry.method == "GET" {
            return parts.last == "spools" ? Self.json(spools) : Self.error(404, "Not found")
        }
        if entry.method == "POST", parts.count == 2 {
            var spool = entry.json ?? [:]
            spool["id"] = (spools.compactMap { $0["id"] as? Int }.max() ?? 0) + 1
            spools.append(spool)
            broadcast(#"{"type":"inventory_changed"}"#)
            return Self.json(spool)
        }
        guard parts.count >= 3, let index = spools.firstIndex(where: { $0["id"] as? Int == Int(parts[2]) }) else {
            return Self.error(404, "Spool not found")
        }
        if parts.last == "archive" {
            let spool = spools.remove(at: index)
            return Self.json(spool)
        }
        if parts.last == "link-tag" {
            return linkTag(entry, index)
        }
        spools[index].merge(entry.json ?? [:]) { $1 }
        return Self.json(spools[index])
    }

    private func linkTag(_ entry: Entry, _ index: Int) -> HTTPResponse {
        let tag = entry.json?["tag_uid"] as? String
        if let owner = spools.firstIndex(where: { $0["tag_uid"] as? String == tag }), owner != index {
            guard entry.json?["move"] as? Bool == true else {
                return Self.error(409, "Tag UID is already linked")
            }
            guard entry.json?["source_spool_id"] as? Int == spools[owner]["id"] as? Int else {
                return Self.error(422, "A move requires a different source spool")
            }
            guard spools[index]["tag_uid"] as? String == nil else {
                return Self.error(409, "The selected spool already has another tag")
            }
            spools[owner]["tag_uid"] = NSNull()
        }
        spools[index]["tag_uid"] = tag
        return Self.json(spools[index])
    }
}
