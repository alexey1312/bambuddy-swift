import Foundation

/// A calibration of the demo printer: 20 seconds for each part, after the move to the start position.
struct DemoCalibration {
    static let seconds = 20.0
    private static let stages = [
        ("bed_leveling", 1), ("vibration", 3), ("motor_noise", 25), ("nozzle_offset", 39), ("high_temp_heatbed", 40),
    ]

    let start: Date
    let stages: [Int]

    init(_ query: [String: String], at now: Date) {
        start = now
        stages = [13] + Self.stages.filter { query[$0.0] == "true" }.map(\.1)
    }

    /// nil after the end.
    func stage(at now: Date) -> Int? {
        let index = Int(now.timeIntervalSince(start) / Self.seconds)
        return stages.indices.contains(index) ? stages[index] : nil
    }

    /// The real printer reports its calibration as a print.
    func json(at now: Date) -> DemoServer.JSON {
        [
            "state": stage(at: now) == nil ? "FINISH" : "RUNNING", "stg_cur": stage(at: now) ?? 255,
            "gcode_file": "/usr/etc/print/auto_cali_for_user.gcode", "subtask_name": "auto_cali_for_user",
        ]
    }
}

public extension DemoServer {
    /// A person starts a calibration on the display of the printer.
    func startCalibration(printer: Int) {
        let time = now()
        change(printer: printer) { $0.calibration = DemoCalibration(["bed_leveling": "true"], at: time) }
    }
}
