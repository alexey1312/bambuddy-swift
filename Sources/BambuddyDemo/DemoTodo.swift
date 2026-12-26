import BambuddyAPI
import Foundation

struct DemoTodo {
    var heldModels: Set<String> = []
    var isKnown = true
}

/// What the queue of the demo needs from a person.
extension DemoServer {
    /// The last print of each printer with this model failed.
    public func hold(model: String) {
        todo.heldModels.insert(model)
    }

    /// Bambuddy before 1.4.
    public func removeTodo() {
        todo.isKnown = false
    }

    func readTodo() -> HTTPResponse {
        todo.isKnown ? Self.json(["groups": todoJSON()]) : Self.error(422, "Input should be a valid integer")
    }

    func resume(_ model: String) -> HTTPResponse {
        todo.heldModels.remove(model.removingPercentEncoding ?? model)
        return Self.json(["restored": 0])
    }

    private func todoJSON() -> [JSON] {
        let groups = printers.map { printer -> JSON in
            let waiting = queue.filter { $0.printer == printer.id }
            var entries: [JSON] = []
            if printer.needsClearPlate, !waiting.isEmpty {
                entries.append(Self.entry("plate_clear", waiting))
            }
            if let short = waiting.first(where: \.lacksFilament) {
                entries.append(Self.entry("load_filament", [short], filaments: [[
                    "type": short.job.material, "color": "#" + short.job.color, "color_name": "", "short": true,
                    "short_trays": [["ams_id": 0, "tray_id": 3, "remaining_grams": 40]],
                    "required_grams": short.job.grams,
                ]]))
            }
            let staged = waiting.filter { $0.needsManualStart && !$0.lacksFilament }
            if !staged.isEmpty, !printer.needsClearPlate {
                entries.append(Self.entry("start_staged", staged))
            }
            return ["printer_id": printer.id, "printer_name": printer.name, "entries": entries]
        }
        let models = todo.heldModels.sorted().map { model -> JSON in
            var entry = Self.entry("last_print_failed", Array(queue.prefix(1)))
            entry["model"] = model
            entry["printers"] = printers.filter { $0.model == model }.map { ["id": $0.id, "name": $0.name] }
            return ["printer_id": NSNull(), "printer_name": "", "target_model": model, "entries": [entry]]
        }
        return groups.filter { !(($0["entries"] as? [JSON])?.isEmpty ?? true) } + models
    }

    private static func entry(_ kind: String, _ jobs: [DemoJob], filaments: [JSON] = []) -> JSON {
        [
            "kind": kind, "filaments": filaments,
            "jobs": jobs.map { ["id": $0.id, "name": $0.job.name, "can_start": $0.needsManualStart] },
        ]
    }
}
