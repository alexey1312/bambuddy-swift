import Foundation

/// A check that the printer does itself during a print. The failure detection of the server is a different thing.
public enum PrintCheck: String, Codable, Sendable, CaseIterable, Identifiable {
    case firstLayer = "first_layer_inspector"
    /// Loose filament in place of a print.
    case spaghetti = "spaghetti_detector"

    public var id: String {
        rawValue
    }
}

public enum CheckSensitivity: String, Codable, Sendable, CaseIterable, Identifiable {
    case low, medium, high

    public var id: String {
        rawValue
    }
}

/// The checks as the status shows them. The server does not say if a model has a check: a missing one looks like "off".
public struct PrintChecks: Codable, Equatable, Sendable {
    public var firstLayer: Bool
    public var spaghetti: Bool
    /// The sensitivity of the "spaghetti" check.
    public var sensitivity: CheckSensitivity

    public init(firstLayer: Bool, spaghetti: Bool, sensitivity: CheckSensitivity) {
        self.firstLayer = firstLayer
        self.spaghetti = spaghetti
        self.sensitivity = sensitivity
    }

    public func isOn(_ check: PrintCheck) -> Bool {
        switch check {
        case .firstLayer: firstLayer
        case .spaghetti: spaghetti
        }
    }
}

struct PrintChecksPayload: Decodable {
    let checks: PrintChecks

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        checks = PrintChecks(
            firstLayer: source.bool(PrintCheck.firstLayer.rawValue) ?? false,
            spaghetti: source.bool(PrintCheck.spaghetti.rawValue) ?? false,
            sensitivity: source.string("halt_print_sensitivity").flatMap(CheckSensitivity.init) ?? .medium,
        )
    }
}

public extension BambuddyClient {
    /// Without a sensitivity, the server sends "medium" and replaces the value of the person.
    func setCheck(_ check: PrintCheck, isOn: Bool, sensitivity: CheckSensitivity, printer: Int) async throws {
        try await command("printers/\(printer)/print-options", [
            "module_name": check.rawValue, "enabled": String(isOn), "sensitivity": sensitivity.rawValue,
        ])
    }

    /// The printer sends its complete status to the server again.
    func refreshStatus(of printer: Int) async throws {
        try await command("printers/\(printer)/refresh-status")
    }
}
