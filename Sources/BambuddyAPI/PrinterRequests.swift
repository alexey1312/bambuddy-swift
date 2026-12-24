import Foundation

/// The requests for one printer.
public extension BambuddyClient {
    func printers() async throws -> [Printer] {
        try await list("printers/")
    }

    func status(of printer: Int) async throws -> PrinterStatus {
        try await get("printers/\(printer)/status", as: StatusPayload.self).status
    }

    func pause(_ printer: Int) async throws {
        try await command("printers/\(printer)/print/pause")
    }

    func resume(_ printer: Int) async throws {
        try await command("printers/\(printer)/print/resume")
    }

    func stop(_ printer: Int) async throws {
        try await command("printers/\(printer)/print/stop")
    }

    func setLight(_ isOn: Bool, printer: Int) async throws {
        try await command("printers/\(printer)/chamber-light", ["on": String(isOn)])
    }

    func setSpeed(_ speed: PrintSpeed, printer: Int) async throws {
        try await command("printers/\(printer)/print-speed", ["mode": String(speed.rawValue)])
    }

    /// `nozzle` is 0 for the right or the only nozzle and 1 for the left one.
    func setNozzle(_ target: Int, nozzle: Int = 0, printer: Int) async throws {
        try await command(
            "printers/\(printer)/temperature/nozzle", ["target": String(target), "nozzle": String(nozzle)],
        )
    }

    func setChamber(_ target: Int, printer: Int) async throws {
        try await command("printers/\(printer)/temperature/chamber", ["target": String(target)])
    }

    func setFan(_ fan: Fan, speed: Int, printer: Int) async throws {
        try await command("printers/\(printer)/fan-speed", ["fan": fan.rawValue, "speed": String(speed)])
    }

    func load(slot: Int, nozzle: Int?, printer: Int) async throws {
        var query = ["tray_id": String(slot)]
        query["extruder_id"] = nozzle.map(String.init)
        try await command("printers/\(printer)/ams/load", query)
    }

    func unload(slot: Int, printer: Int) async throws {
        try await command("printers/\(printer)/ams/unload", ["tray_id": String(slot)])
    }

    func dryingPlan(unit: Int, printer: Int) async throws -> DryingPlan {
        try await get("printers/\(printer)/ams/\(unit)/drying-plan")
    }

    func startDrying(unit: Int, temperature: Int, hours: Int, printer: Int) async throws {
        try await command(
            "printers/\(printer)/drying/start",
            ["ams_id": String(unit), "temp": String(temperature), "duration": String(hours)],
        )
    }

    func stopDrying(unit: Int, printer: Int) async throws {
        try await command("printers/\(printer)/drying/stop", ["ams_id": String(unit)])
    }

    func objects(printer: Int) async throws -> [PrintObject] {
        try await get("printers/\(printer)/print/objects", as: PrintObjectsPayload.self).objects
    }

    func skip(objects: [Int], printer: Int) async throws {
        _ = try await call("POST", "printers/\(printer)/print/skip-objects", body: objects)
    }

    func goToStart(_ printer: Int) async throws {
        try await command("printers/\(printer)/home-axes")
    }

    /// Moves the nozzle over the plate, in mm.
    func move(x: Double, y: Double, printer: Int) async throws {
        try await command("printers/\(printer)/xy-jog", ["x": String(x), "y": String(y)])
    }

    /// A positive distance opens the gap between the nozzle and the bed on each model.
    func changeGap(_ distance: Double, printer: Int) async throws {
        try await command("printers/\(printer)/bed-jog", ["distance": String(distance)])
    }

    func setBed(_ target: Int, printer: Int) async throws {
        try await command("printers/\(printer)/temperature/bed", ["target": String(target)])
    }

    func clearPlate(_ printer: Int) async throws {
        try await command("printers/\(printer)/clear-plate")
    }

    func clearProblems(_ printer: Int) async throws {
        try await command("printers/\(printer)/hms/clear")
    }
}
