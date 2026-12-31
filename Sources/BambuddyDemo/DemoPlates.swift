import BambuddyAPI
import Foundation

/// The plates of the demo files. The desk organizer has two of them and three colors.
enum DemoPlates {
    static let names = ["Tray", "Lid"]

    private static func filament(_ slot: Int, _ material: String, _ color: String, _ grams: Double) -> DemoServer.JSON {
        ["slot_id": slot, "type": material, "color": "#" + color, "used_grams": grams, "tray_info_idx": ""]
    }

    /// All filaments of the project, and the numbers of the ones that the plate uses.
    static func filaments(_ object: DemoObject, plate: Int) -> [DemoServer.JSON] {
        guard object.shape == "tray" else {
            var only = filament(1, object.material, object.color, object.grams)
            only["used_in_plate"] = true
            return [only]
        }
        let grams = plate == 1 ? [60.0, 0, 22] : [0, 0, 36]
        return [("PLA", object.color), ("PLA", "FCFBF7"), ("PETG", "FF853D")].enumerated().map { index, kind in
            var one = filament(index + 1, kind.0, kind.1, grams[index])
            one["used_in_plate"] = grams[index] > 0
            return one
        }
    }

    static func used(_ object: DemoObject, plate: Int) -> [DemoServer.JSON] {
        filaments(object, plate: plate).filter { $0["used_in_plate"] as? Bool == true }
    }

    static func list(_ object: DemoObject) -> [DemoServer.JSON] {
        let count = object.shape == "tray" ? 2 : 1
        return (1 ... count).map { plate in
            let part = count == 1 ? 1.0 : plate == 1 ? 0.7 : 0.3
            return [
                "index": plate, "name": count == 1 ? NSNull() : names[plate - 1] as Any, "has_thumbnail": true,
                "print_time_seconds": Int(Double(object.minutes) * 60 * part),
                "filament_used_grams": used(object, plate: plate).compactMap { $0["used_grams"] as? Double }
                    .reduce(0, +),
                "filaments": used(object, plate: plate),
            ]
        }
    }
}

extension DemoServer {
    /// nil when the path is not about the plates of a file.
    func plateRoute(_ entry: Entry, _ object: DemoObject, _ parts: [String]) -> HTTPResponse? {
        guard entry.method == "GET" else { return nil }
        if parts.last == "plates" {
            let supports: [JSON] = [
                ["key": "enable_support", "value": "1"], ["key": "support_type", "value": "tree(auto)"],
            ]
            return Self.json([
                "plates": DemoPlates.list(object), "design_overrides": maker.hasFileSupports ? supports : [],
            ])
        }
        if parts.last == "filament-requirements" {
            let plate = Int(entry.query["plate_id"] ?? "") ?? 1
            let isWhole = entry.query["full_slots"] == "true"
            return Self.json([
                "filaments": isWhole
                    ? DemoPlates.filaments(object, plate: plate) : DemoPlates.used(object, plate: plate),
            ])
        }
        if parts.contains("plate-thumbnail") {
            return HTTPResponse(status: 200, body: DemoPictures.model(object.shape))
        }
        return nil
    }

    /// Adds a file or an old print to the queue, one time for each copy.
    func newQueueItem(_ entry: Entry) -> HTTPResponse {
        guard let body = entry.json else { return Self.error(422, "The request has no body") }
        let file = body["library_file_id"] as? Int, print = body["archive_id"] as? Int
        let object = file.flatMap { id in maker.files.first { $0.id == id }?.object }
            ?? print.flatMap { id in archive.first { $0.id == id }?.job }
        guard let object else { return Self.error(404, file == nil ? "Archive not found" : "File not found") }
        var first: DemoJob?
        for _ in 0 ..< max(body["quantity"] as? Int ?? 1, 1) {
            let job = appendJob(object, printer: body["printer_id"] as? Int, archive: print, file: file)
            first = first ?? job
            if let index = queue.firstIndex(where: { $0.id == job.id }) {
                queue[index].needsManualStart = body["manual_start"] as? Bool ?? false
                queue[index].startsAt = body["scheduled_time"] as? String
            }
        }
        return Self.json(["id": first?.id ?? 0, "position": first?.position ?? 0, "status": "pending"])
    }
}
