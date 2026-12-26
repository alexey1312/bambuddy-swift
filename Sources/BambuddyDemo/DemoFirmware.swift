import Foundation

/// The answer of the demo server about a firmware. The versions and the notes are not real.
public struct DemoFirmware: Sendable {
    public var isChecked = true
    /// nil when Bambu Lab does not answer the server.
    public var latest: String? = "01.09.00.00"
    public var notes: String? = """
    Demo notes. This is not a real version.

    - The first layer is more even.
    - The printer reads a spool faster.
    """

    public init() {}

    func json(printer: DemoPrinter) -> DemoServer.JSON {
        let current = printer.firmware
        guard isChecked, let latest else {
            return ["printer_id": printer.id, "current_version": current, "latest_version": NSNull()]
        }
        return [
            "printer_id": printer.id, "current_version": current, "latest_version": latest,
            "update_available": latest != current, "release_notes": notes ?? NSNull(),
        ]
    }
}

public extension DemoServer {
    func setFirmware(_ change: @Sendable (inout DemoFirmware) -> Void) {
        change(&firmware)
    }
}
