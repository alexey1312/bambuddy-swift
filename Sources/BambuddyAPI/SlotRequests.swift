import Foundation

/// The place of a spool in the numbers of the inventory: they are different from the numbers of the printer status.
public struct SlotPlace: Codable, Hashable, Sendable {
    /// The unit number of each holder outside of the AMS.
    public static let externalUnit = 255

    public var printer: Int
    public var unit: Int
    public var slot: Int

    public init(printer: Int, unit: Int, slot: Int) {
        self.printer = printer
        self.unit = unit
        self.slot = slot
    }
}

/// The connection of a spool of the inventory with a slot of a printer.
public struct SlotAssignment: Codable, Equatable, Sendable {
    public var place: SlotPlace
    public var spool: Spool

    public init(place: SlotPlace, spool: Spool) {
        self.place = place
        self.spool = spool
    }
}

/// What happened with the filament values of the slot. The printer does not confirm them.
public enum SlotDelivery: String, Codable, Sendable {
    case sent
    /// The slot is empty: the server sends the values after a spool is in it.
    case waitsForSpool
    case waitsForPrinter
    /// The connection is saved, but the server sent nothing.
    case notSent
}

public extension PrinterStatus {
    /// The numbers of the inventory for a slot of this status.
    func place(of id: Int, printer: Int) -> SlotPlace? {
        for unit in units {
            if let index = unit.slots.firstIndex(where: { $0.id == id }) {
                return SlotPlace(printer: printer, unit: unit.id, slot: unit.slots[index].tray ?? index)
            }
        }
        guard external.contains(where: { $0.id == id }) else { return nil }
        // The holders have 254 and 255. A printer with a rack has more of them, and these start at 247.
        let slot = id >= 254 ? id - 254 : id - 247 + 2
        return SlotPlace(printer: printer, unit: SlotPlace.externalUnit, slot: slot)
    }

    func slot(at place: SlotPlace) -> FilamentSlot? {
        slots.first { self.place(of: $0.id, printer: place.printer) == place }
    }
}

public extension SlotAssignment {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        guard let spool = source.value("spool", Spool.self) else {
            throw DecodingError.valueNotFound(Spool.self, .init(codingPath: [], debugDescription: "spool"))
        }
        self.spool = spool
        place = try SlotPlace(
            printer: source.id("printer_id"), unit: source.id("ams_id"), slot: source.id("tray_id"),
        )
    }
}

private struct DeliveryPayload: Decodable {
    let delivery: SlotDelivery

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        delivery = if source.bool("printer_offline") == true {
            .waitsForPrinter
        } else if source.bool("pending_config") == true {
            .waitsForSpool
        } else {
            source.bool("configured") == true ? .sent : .notSent
        }
    }
}

private struct NewAssignment: Encodable {
    let spool: Int
    let place: SlotPlace

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        try fields.encode(spool, forKey: AnyKey("spool_id"))
        try fields.encode(place.printer, forKey: AnyKey("printer_id"))
        try fields.encode(place.unit, forKey: AnyKey("ams_id"))
        try fields.encode(place.slot, forKey: AnyKey("tray_id"))
        // A real spool is in one place only.
        try fields.encode(true, forKey: AnyKey("move"))
    }
}

public extension BambuddyClient {
    func slotAssignments() async throws -> [SlotAssignment] {
        try await list("inventory/assignments")
    }

    /// Replaces the spool of the slot, and removes this spool from each other slot.
    func assign(spool: Int, to place: SlotPlace) async throws -> SlotDelivery {
        let body = NewAssignment(spool: spool, place: place)
        return try await decode(
            DeliveryPayload.self, from: call("POST", "inventory/assignments", body: body),
        ).delivery
    }

    /// A slot that has no spool is not an error: somebody was faster.
    func unassign(_ place: SlotPlace) async throws {
        do {
            _ = try await call("DELETE", "inventory/assignments/\(place.printer)/\(place.unit)/\(place.slot)")
        } catch APIError.rejected(404, _) {}
    }

    /// With Spoolman, the server keeps the spools in a different program.
    func usesSpoolman() async throws -> Bool {
        try await get("settings/", as: SettingsPayload.self).usesSpoolman
    }
}
