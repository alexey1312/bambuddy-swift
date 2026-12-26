import BambuddyAPI
import Foundation

/// A spool of the inventory in a slot of a printer.
struct DemoPlace: Equatable {
    var printer, unit, slot, spool: Int

    static let start = [
        DemoPlace(printer: 1, unit: 0, slot: 0, spool: 1), DemoPlace(printer: 1, unit: 0, slot: 1, spool: 2),
        DemoPlace(printer: 1, unit: 0, slot: 2, spool: 3), DemoPlace(printer: 1, unit: 0, slot: 3, spool: 4),
        DemoPlace(printer: 3, unit: 0, slot: 0, spool: 7),
    ]
}

public extension DemoServer {
    func setUsesSpoolman(_ isOn: Bool) {
        usesSpoolman = isOn
    }

    /// A different person takes the spool out of a slot. The app gets no message.
    func clearPlace(printer: Int, unit: Int, slot: Int) {
        places.removeAll { $0.printer == printer && $0.unit == unit && $0.slot == slot }
    }
}

extension DemoServer {
    func placeRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        switch entry.method {
        case "GET": return Self.json(places.compactMap(json))
        case "POST": return assign(entry.json ?? [:])
        default:
            let numbers = parts.dropFirst(2).compactMap(Int.init)
            guard numbers.count == 3, let index = places.firstIndex(where: {
                $0.printer == numbers[0] && $0.unit == numbers[1] && $0.slot == numbers[2]
            }) else { return Self.error(404, "Assignment not found") }
            places.remove(at: index)
            broadcast(#"{"type":"spool_assignment_changed"}"#)
            return Self.json(["status": "deleted"])
        }
    }

    private func json(_ place: DemoPlace) -> JSON? {
        spools.first { $0["id"] as? Int == place.spool }.map { spool in
            [
                "id": place.spool, "spool_id": place.spool, "printer_id": place.printer, "ams_id": place.unit,
                "tray_id": place.slot, "spool": spool,
            ]
        }
    }

    private func assign(_ body: JSON) -> HTTPResponse {
        guard let printer = body["printer_id"] as? Int, let unit = body["ams_id"] as? Int,
              let slot = body["tray_id"] as? Int, let id = body["spool_id"] as? Int,
              let index = printers.firstIndex(where: { $0.id == printer }),
              let spool = spools.first(where: { $0["id"] as? Int == id })
        else { return Self.error(404, "Spool not found") }
        let place = DemoPlace(printer: printer, unit: unit, slot: slot, spool: id)
        places.removeAll {
            ($0.printer == printer && $0.unit == unit && $0.slot == slot) ||
                (body["move"] as? Bool == true && $0.spool == id)
        }
        places.append(place)
        var answer = json(place) ?? [:]
        let isOffline = printers[index].activity == .offline
        let isEmpty = !printers[index].slots.indices.contains(slot) || printers[index].slots[slot].material.isEmpty
        answer["printer_offline"] = isOffline
        answer["pending_config"] = !isOffline && isEmpty
        answer["configured"] = !isOffline && !isEmpty
        if !isOffline, !isEmpty {
            let material = spool["material"] as? String ?? "PLA"
            let name = [material, spool["subtype"] as? String ?? ""].joined(separator: " ")
            let color = String((spool["rgba"] as? String ?? "9AA1A8").prefix(6))
            change(printer: printer) { $0.slots[slot] = (material, name, color, $0.slots[slot].rest) }
        }
        broadcast(#"{"type":"spool_assignment_changed"}"#)
        return Self.json(answer)
    }
}
