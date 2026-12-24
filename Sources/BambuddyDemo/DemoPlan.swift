import BambuddyAPI
import Foundation

/// The use of the spools, the shopping list and the dryings that start later.
struct DemoPlan {
    /// The grams that each spool gives in one day.
    static let rates: [Int: Double] = [1: 31, 2: 9, 3: 24, 4: 14, 5: 8, 7: 12]

    var items: [DemoServer.JSON] = [[
        "id": 1, "material": "PETG", "subtype": "HF", "brand": "Bambu Lab", "color_name": "Tangerine",
        "quantity_spools": 2, "status": "pending",
    ]]
    var dryings: [DemoServer.JSON] = []

    func uses(now: Date) -> [DemoServer.JSON] {
        (0 ..< 30).flatMap { day in
            Self.rates.sorted { $0.key < $1.key }.map { spool, grams in
                [
                    "id": day * 100 + spool, "spool_id": spool, "weight_used": grams, "percent_used": 1,
                    "status": "completed",
                    "created_at": now.addingTimeInterval(-Double(day) * 86400 - 3600).formatted(.iso8601),
                ]
            }
        }
    }
}

extension DemoServer {
    func shoppingRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        let index = parts.count > 2 ? plan.items.firstIndex { $0["id"] as? Int == Int(parts[2]) } : nil
        switch (entry.method, index) {
        case ("GET", _): return Self.json(plan.items)
        case ("POST", _):
            var item = entry.json ?? [:]
            item["id"] = (plan.items.compactMap { $0["id"] as? Int }.max() ?? 0) + 1
            item["status"] = "pending"
            plan.items.insert(item, at: 0)
            return Self.json(item)
        case let ("PATCH", index?):
            plan.items[index]["status"] = entry.json?["status"]
            return Self.json(plan.items[index])
        case let ("DELETE", index?):
            plan.items.remove(at: index)
            return Self.json(["status": "deleted"])
        default: return Self.error(404, "Item not found")
        }
    }

    func dryingRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        switch entry.method {
        case "GET":
            let printer = Int(entry.query["printer_id"] ?? "")
            return Self.json(plan.dryings.filter { printer == nil || $0["printer_id"] as? Int == printer })
        case "POST":
            var drying = entry.json ?? [:]
            drying["id"] = (plan.dryings.compactMap { $0["id"] as? Int }.max() ?? 0) + 1
            drying["status"] = "pending"
            plan.dryings.append(drying)
            return Self.json(drying)
        case "DELETE":
            plan.dryings.removeAll { $0["id"] as? Int == Int(parts.last ?? "") }
            return Self.json(["status": "cancelled"])
        default: return Self.error(404, "Not found")
        }
    }
}
