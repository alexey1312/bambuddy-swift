import BambuddyAPI
import Foundation

/// The virtual printer of the demo server and the files that wait for a decision.
struct DemoInbox: Sendable {
    struct Upload: Sendable {
        var id: Int
        var object: DemoObject
        var date: Date
    }

    var mode = "review"
    var isEnabled = true
    var isRunning = true
    var uploads: [Upload]

    /// The last file arrives while a person looks at the demo.
    init(start: Date) {
        uploads = [
            Upload(id: 41, object: DemoContent.planter, date: start.addingTimeInterval(-5400)),
            Upload(id: 42, object: DemoContent.gear, date: start.addingTimeInterval(-900)),
            Upload(id: 43, object: DemoContent.lamp, date: start.addingTimeInterval(12)),
        ]
    }
}

public extension DemoServer {
    /// Changes the virtual printer. The modes have the names of the real server.
    func setVirtualPrinter(mode: String, isEnabled: Bool = true, isRunning: Bool = true) {
        inbox.mode = mode
        inbox.isEnabled = isEnabled
        inbox.isRunning = isRunning
    }
}

extension DemoServer {
    func inboxRoute() -> HTTPResponse {
        let printer: JSON = [
            "id": 1, "name": "From the slicer", "enabled": inbox.isEnabled, "mode": inbox.mode, "model": "BL-P001",
            "model_name": "X1C",
            "library_folder_id": NSNull(),
            "status": ["running": inbox.isRunning, "pending_files": arrived.count] as JSON,
        ]
        return Self.json(["printers": [printer], "models": ["BL-P001": "X1C"]])
    }

    private var arrived: [DemoInbox.Upload] {
        inbox.uploads.filter { $0.date <= now() }
    }

    func uploadRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        if entry.method == "GET" {
            return Self.json(arrived.map { upload in
                [
                    "id": upload.id, "filename": upload.object.name + ".gcode.3mf", "display_name": upload.object.name,
                    "file_size": Int(upload.object.grams * 41000), "status": "pending",
                    "uploaded_at": upload.date.formatted(.iso8601),
                ] as JSON
            })
        }
        guard parts.count >= 2, let index = inbox.uploads.firstIndex(where: { $0.id == Int(parts[1]) }) else {
            return Self.error(404, "Upload not found")
        }
        let upload = inbox.uploads.remove(at: index)
        guard entry.method == "POST" else { return Self.json(["message": "Upload discarded"]) }
        let file = addFile(upload.object.name + ".gcode.3mf", upload.object, link: nil, folder: 4)
        return Self.json(["id": file.id, "filename": file.name, "folder_id": 4])
    }
}
