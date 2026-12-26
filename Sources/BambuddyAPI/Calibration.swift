import Foundation

/// One part of a calibration. The raw value is the name of the switch in the API.
public enum CalibrationPart: String, Codable, Sendable, CaseIterable, Identifiable {
    case bedLevel = "bed_leveling"
    case vibration
    case motorNoise = "motor_noise"
    case nozzleOffset = "nozzle_offset"
    case hotBed = "high_temp_heatbed"

    public var id: String {
        rawValue
    }

    /// The motor noise of the X1, P1 and P2S comes from the guides of Bambu Lab for the screen of the printer.
    /// All other lines come from the list of functions that Bambu Lab publishes with Bambu Studio.
    private static let models: [String: Set<CalibrationPart>] = [
        "X1": [.motorNoise], "X1C": [.motorNoise], "X1E": [],
        "P1P": [.motorNoise], "P1S": [.motorNoise], "P2S": [.motorNoise, .hotBed],
        "A1": [.motorNoise], "A1 MINI": [.motorNoise], "A2L": [.motorNoise, .hotBed],
        "X2D": [.nozzleOffset, .hotBed], "H2S": [.hotBed], "H2C": [.nozzleOffset, .hotBed],
        "H2D": [.nozzleOffset, .hotBed], "H2D PRO": [.nozzleOffset, .hotBed],
        "H3C": [.nozzleOffset], "P3C": [.nozzleOffset],
    ]

    /// The parts that the model has. The server does not check this, and a printer ignores a wrong part silently.
    public static func parts(of model: String?, hasTwoNozzles: Bool) -> [CalibrationPart] {
        let name = PrinterModelName.name(model ?? "").uppercased().replacingOccurrences(of: "BAMBU LAB ", with: "")
        var parts: Set<CalibrationPart> = [.bedLevel, .vibration]
        parts.formUnion(models[name] ?? [])
        if hasTwoNozzles {
            parts.insert(.nozzleOffset)
        }
        return allCases.filter(parts.contains)
    }
}

/// What the printer does now. The numbers are from the protocol of the printer.
public enum CalibrationStep: String, Codable, Sendable {
    case start, bedLevel, vibration, motorNoise, nozzleOffset, hotBed, heating, cooling, cleaning

    init?(stage: Int?) {
        switch stage {
        case 13: self = .start
        case 1, 47, 48: self = .bedLevel
        case 3, 36, 37, 38: self = .vibration
        case 25, 31: self = .motorNoise
        case 39: self = .nozzleOffset
        case 40: self = .hotBed
        case 2, 7, 49, 54, 58, 63: self = .heating
        case 29, 50: self = .cooling
        case 14: self = .cleaning
        default: return nil
        }
    }
}

extension PrinterStatus {
    /// The printer reports its own calibration as a print with one of these names.
    static func isCalibration(file: String?, job: String?) -> Bool {
        [file, job].compactMap(\.self).contains { text in
            let name = text.split(separator: "/").last?.lowercased() ?? ""
            return name.hasPrefix("auto_cali_for_user")
        }
    }
}

public extension BambuddyClient {
    /// Success only says that the server sent the command. The status shows the calibration.
    func calibrate(_ parts: Set<CalibrationPart>, printer: Int) async throws {
        let query = CalibrationPart.allCases.map { ($0.rawValue, String(parts.contains($0))) }
        try await command("printers/\(printer)/calibration", Dictionary(uniqueKeysWithValues: query))
    }
}
