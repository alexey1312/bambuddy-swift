import BambuddyAPI
import Foundation

/// The projects of the simulated server.
struct DemoProjects {
    var items: [DemoServer.JSON]
    var parts: [Int: [DemoServer.JSON]]
    /// The project of each print.
    var prints: [Int: Int] = [:]
    /// The project of each item in the queue.
    var queue: [Int: Int] = [15: 1, 14: 2]
    /// The account may not change these prints.
    var lockedPrints: Set<Int> = []
    /// The account may not see these prints.
    var hiddenPrints: Set<Int> = []
    var serial = 100

    init(start: Date, archive: [DemoPrint]) {
        let day = start.addingTimeInterval(9 * 86400).formatted(.iso8601.year().month().day())
        items = [
            Self.project(1, "Desk lamp", "22B69E", [
                "target_parts_count": 10, "due_date": day + "T00:00:00", "priority": "high", "tags": "home, light",
                "notes": "Print the base first.", "budget": 40.0, "url": "https://example.com/desk-lamp",
            ]),
            Self.project(2, "Balcony garden", "6CBF4B", [:]),
            Self.project(3, "Gift for Anna", "E88BB5", ["target_count": 1, "status": "completed"]),
            Self.project(5, "Birthday box (Template)", "7A5AC8", ["target_count": 2, "is_template": true]),
            Self.project(4, "Lamp shade", "F3CA45", ["target_count": 2, "parent_id": 1]),
        ]
        parts = [
            1: [
                Self.part(1, "M3 × 12 screw", needed: 12, acquired: 8, price: 0.1),
                Self.part(2, "LED strip, 1 m", needed: 1, acquired: 1, price: 9.5)
                    .merging(["sourcing_url": "https://example.com/led"]) { $1 },
                Self.part(3, "USB-C cable", needed: 1, acquired: 0, price: 4),
            ],
            5: [Self.part(5, "Magnet", needed: 8, acquired: 0, price: 0.2)],
            2: [Self.part(4, "Hook", needed: 4, acquired: 0, price: nil)],
        ]
        for print in archive {
            switch print.job.name {
            case DemoContent.lamp.name: prints[print.id] = 1
            case DemoContent.planter.name: prints[print.id] = 2
            case DemoContent.vase.name where !prints.values.contains(3): prints[print.id] = 3
            default: break
            }
        }
    }

    static func project(_ id: Int, _ name: String, _ color: String?, _ values: DemoServer.JSON) -> DemoServer.JSON {
        var project: DemoServer.JSON = ["id": id, "name": name, "status": "active", "priority": "normal"]
        project["color"] = color.map { "#" + $0 }
        return project.merging(values) { $1 }
    }

    static func part(
        _ id: Int, _ name: String, needed: Int, acquired: Int, price: Double?,
    ) -> DemoServer.JSON {
        [
            "id": id, "name": name, "quantity_needed": needed, "quantity_acquired": acquired,
            "unit_price": price ?? NSNull(), "sourcing_url": NSNull(), "remarks": NSNull(),
        ]
    }
}

public extension DemoServer {
    func removeAllProjects() {
        projects.items = []
        projects.parts = [:]
        projects.prints = [:]
    }

    /// Makes many prints in a project.
    func fillProject(_ id: Int, prints count: Int) {
        let first = (archive.map(\.id).max() ?? 0) + 1
        for number in 0 ..< count {
            archive.append(DemoPrint(
                id: first + number, job: DemoContent.gear, printer: 1,
                completedAt: now().addingTimeInterval(-Double(number + 1) * 86400 * 30),
            ))
            projects.prints[first + number] = id
        }
    }

    func newestPrint(ofProject id: Int) -> Int {
        archive.filter { projects.prints[$0.id] == id }.max { $0.completedAt < $1.completedAt }?.id ?? 0
    }

    func hasPrint(_ id: Int) -> Bool {
        archive.contains { $0.id == id }
    }

    func hidePrint(_ id: Int) {
        projects.hiddenPrints.insert(id)
    }

    func lockPrint(_ id: Int) {
        projects.lockedPrints.insert(id)
    }

    func setPart(_ id: Int, ofProject project: Int, link: String) {
        guard let index = projects.parts[project]?.firstIndex(where: { $0["id"] as? Int == id }) else { return }
        projects.parts[project]?[index]["sourcing_url"] = link
    }

    func project(ofPrint id: Int) -> Int? {
        projects.prints[id]
    }
}

extension DemoServer {
    func projectRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        if entry.path == "projects/" {
            guard entry.method == "POST"
            else { return Self.json(projects.items.map { projectJSON($0, isFull: false) }) }
            projects.serial += 1
            let values = entry.json ?? [:]
            projects.items.insert(
                ["id": projects.serial, "status": "active", "priority": "normal"]
                    .merging(values) { $1 },
                at: 0,
            )
            return Self.json(projectJSON(projects.items[0], isFull: true))
        }
        if let answer = copyRoute(entry, parts) {
            return answer
        }
        guard parts.count >= 2, let id = Int(parts[1]),
              let index = projects.items.firstIndex(where: { $0["id"] as? Int == id })
        else { return Self.error(404, "Project not found") }
        switch (entry.method, parts.count > 2 ? parts[2] : "") {
        case ("GET", ""): return Self.json(projectJSON(projects.items[index], isFull: true))
        case ("PATCH", ""):
            for (key, value) in entry.json ?? [:] {
                // The server ignores an empty value for these fields.
                if key == "parent_id" {
                    projects.items[index][key] = value as? Int == 0 ? NSNull() : value
                    continue
                }
                let stays = ["name", "color", "description", "notes", "target_count", "target_parts_count"]
                if !(value is NSNull && stays.contains(key)) {
                    projects.items[index][key] = value
                }
            }
            return Self.json(projectJSON(projects.items[index], isFull: true))
        case ("DELETE", ""): return deleteProject(index, id)
        case ("GET", "archives"):
            let own = archive.filter { projects.prints[$0.id] == id && !projects.hiddenPrints.contains($0.id) }
                .sorted { $0.completedAt > $1.completedAt }
            let page = own.dropFirst(Int(entry.query["offset"] ?? "") ?? 0)
                .prefix(Int(entry.query["limit"] ?? "") ?? 100)
            return Self.json(page.map(archiveJSON))
        case ("POST", "add-archives"), ("POST", "remove-archives"):
            let prints = (entry.json?["archive_ids"] as? [Int] ?? []).filter { !projects.lockedPrints.contains($0) }
            for print in prints {
                projects.prints[print] = parts[2] == "add-archives" ? id : nil
            }
            return Self.json(["message": "ok", "count": prints.count])
        // The rows of the database: they have no name.
        case ("GET", "queue"):
            return Self.json(queue.filter { projects.queue[$0.id] == id }.map { ["id": $0.id, "project_id": id] })
        case ("POST", "add-queue"):
            let items = entry.json?["queue_item_ids"] as? [Int] ?? []
            for item in items {
                projects.queue[item] = id
            }
            return Self.json(["message": "ok", "count": items.count])
        case ("GET", "timeline"): return Self.json(timeline(id))
        case (_, "bom"): return partRoute(entry, parts, project: id)
        default: return Self.error(404, "Not found")
        }
    }

    private func deleteProject(_ index: Int, _ id: Int) -> HTTPResponse {
        let parent = projects.items[index]["parent_id"]
        projects.items.remove(at: index)
        for child in projects.items.indices where projects.items[child]["parent_id"] as? Int == id {
            projects.items[child]["parent_id"] = parent ?? NSNull()
        }
        projects.prints = projects.prints.filter { $0.value != id }
        projects.parts[id] = nil
        return Self.json(["message": "Project deleted"])
    }

    private func partRoute(_ entry: Entry, _ parts: [String], project: Int) -> HTTPResponse {
        var list = projects.parts[project] ?? []
        if entry.method == "GET" {
            return Self.json(list)
        }
        if entry.method == "POST" {
            projects.serial += 1
            let new = DemoProjects.part(projects.serial, "", needed: 1, acquired: 0, price: nil)
                .merging(entry.json ?? [:]) { $1 }
            projects.parts[project] = list + [new]
            return Self.json(new)
        }
        guard let index = list.firstIndex(where: { $0["id"] as? Int == Int(parts.last ?? "") }) else {
            return Self.error(404, "BOM item not found")
        }
        if entry.method == "DELETE" {
            projects.parts[project]?.remove(at: index)
            return Self.json(["message": "BOM item deleted"])
        }
        for (key, value) in entry.json ?? [:] {
            let isEmpty = (value as? String)?.isEmpty == true || (key == "unit_price" && value as? Double == 0)
            list[index][key] = isEmpty ? NSNull() : value
        }
        projects.parts[project] = list
        return Self.json(list[index])
    }

    private func projectJSON(_ item: JSON, isFull: Bool) -> JSON {
        let id = item["id"] as? Int ?? 0
        let own = archive.filter { projects.prints[$0.id] == id }.sorted { $0.completedAt > $1.completedAt }
        let done = own.count { $0.status == "completed" }
        var project = item
        if isFull {
            project["stats"] = [
                "total_archives": own.count,
                "completed_prints": done,
                "failed_prints": own.count - done,
            ]
            .merging(costs([id])) { $1 }
            let children = below(id)
            if !children.isEmpty {
                project["rollup_stats"] = costs([id] + children)
            }
        } else {
            // The list has no notes.
            project["notes"] = nil
            project["is_template"] = nil
            project["archive_count"] = own.count
            project["completed_count"] = done
            project["failed_count"] = own.count - done
            project["queue_count"] = 0
            project["archives"] = own.prefix(6).map(\.json)
        }
        return project
    }

    private func below(_ id: Int) -> [Int] {
        let children = projects.items.filter { $0["parent_id"] as? Int == id }.compactMap { $0["id"] as? Int }
        return children + children.flatMap(below)
    }

    private func costs(_ ids: [Int]) -> JSON {
        let own = archive.filter { projects.prints[$0.id].map(ids.contains) == true }
        let parts = ids.flatMap { projects.parts[$0] ?? [] }.reduce(0.0) {
            $0 + ($1["unit_price"] as? Double ?? 0) * Double($1["quantity_needed"] as? Int ?? 0)
        }
        return [
            "estimated_cost": own.reduce(0) { $0 + $1.cost }, "total_wear_cost": 0.0, "bom_cost": parts,
            "total_energy_cost": own.reduce(0) { $0 + Double($1.job.minutes) * 0.0004 },
        ]
    }

    private func timeline(_ id: Int) -> [JSON] {
        let prints = archive.filter { projects.prints[$0.id] == id }.sorted { $0.completedAt > $1.completedAt }
        let past: [JSON] = prints.prefix(50).map {
            let isDone = $0.status == "completed"
            return [
                "event_type": isDone ? "print_completed" : "print_failed", "title": "Print completed",
                "description": $0.job.name, "timestamp": $0.completedAt.formatted(.iso8601),
            ]
        }
        let next: [JSON] = queue.filter { projects.queue[$0.id] == id }.map {
            [
                "event_type": "queued", "title": "Added to queue", "description": $0.job.name,
                "timestamp": now().addingTimeInterval(-3600).formatted(.iso8601),
            ]
        }
        return next + past
    }

    /// The history shows the project of a print.
    func archiveJSON(_ print: DemoPrint) -> JSON {
        var json = print.json
        guard let id = projects.prints[print.id],
              let project = projects.items.first(where: { $0["id"] as? Int == id }) else { return json }
        json["project_id"] = id
        json["project_name"] = project["name"]
        return json
    }
}
