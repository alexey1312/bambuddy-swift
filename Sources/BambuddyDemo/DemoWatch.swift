import BambuddyAPI
import Foundation

/// The failure detection of the demo server.
struct DemoWatch {
    var isEnabled = true
    var verdicts: [Int: WatchVerdict] = [:]
}

public extension DemoServer {
    func setVerdict(_ verdict: WatchVerdict, printer: Int) {
        watch.verdicts[printer] = verdict
    }

    func setWatch(_ isEnabled: Bool) {
        watch.isEnabled = isEnabled
    }
}

extension DemoServer {
    func watchRoute(_ parts: [String]) -> HTTPResponse {
        switch parts.last {
        case "printer-status":
            var readings: JSON = [:]
            for printer in printers where watch.isEnabled && [.printing, .paused].contains(printer.activity) {
                let verdict = watch.verdicts[printer.id] ?? .safe
                readings[String(printer.id)] = [
                    "class": verdict.rawValue, "frame_count": 40, "score": verdict.isAlarm ? 0.8 : 0, "error": NSNull(),
                ]
            }
            return Self.json(["enabled": watch.isEnabled, "monitored_printers": NSNull(), "per_printer": readings])
        case "status":
            let rows: [(Int, String, Double, WatchVerdict)] = [
                (1, "Spiral vase", 0.4, .warning), (3, "Drive gear", 26, .failure), (3, "Drive gear", 26.1, .warning),
                (1, "Phone stand", 51, .warning),
            ]
            return Self.json(["enabled": watch.isEnabled, "history": rows.map { printer, job, hours, verdict in
                [
                    "printer_id": printer, "task_name": job, "class": verdict.rawValue, "detections": 1,
                    "timestamp": now().addingTimeInterval(-hours * 3600).formatted(.iso8601),
                ] as JSON
            }])
        default: return Self.error(404, "Not found")
        }
    }
}
