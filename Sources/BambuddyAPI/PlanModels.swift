import Foundation

/// One use of a spool by a print.
public struct SpoolUse: Codable, Equatable, Sendable {
    public var spool: Int
    public var grams: Double
    public var date: Date

    public init(spool: Int, grams: Double, date: Date) {
        self.spool = spool
        self.grams = grams
        self.date = date
    }
}

public extension SpoolUse {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        guard let date = source.date("created_at") else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "a use without a date"))
        }
        try self.init(spool: source.id("spool_id"), grams: max(source.double("weight_used") ?? 0, 0), date: date)
    }
}

/// What makes two spools the same filament.
public struct FilamentKind: Codable, Hashable, Sendable {
    public var material: String
    public var subtype: String?
    public var brand: String?
    public var colorName: String?

    public init(material: String, subtype: String? = nil, brand: String? = nil, colorName: String? = nil) {
        self.material = material
        self.subtype = subtype
        self.brand = brand
        self.colorName = colorName
    }

    public init(_ spool: Spool) {
        self.init(
            material: spool.material, subtype: spool.subtype, brand: spool.brand, colorName: spool.colorName,
        )
    }

    /// People write the same name with different letters.
    public var key: String {
        [material, subtype, brand, colorName]
            .map { ($0 ?? "").trimmingCharacters(in: .whitespaces).lowercased() }.joined(separator: "|")
    }
}

/// A line of the shopping list on the server.
public struct ShoppingItem: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: FilamentKind
    public var count: Int
    public var isBought: Bool

    public init(id: Int, kind: FilamentKind, count: Int = 1, isBought: Bool = false) {
        self.id = id
        self.kind = kind
        self.count = count
        self.isBought = isBought
    }
}

public extension ShoppingItem {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        try self.init(
            id: source.id(),
            kind: FilamentKind(
                material: source.string("material") ?? "?", subtype: source.string("subtype"),
                brand: source.string("brand"), colorName: source.string("color_name"),
            ),
            count: source.int("quantity_spools") ?? 1, isBought: (source.string("status") ?? "pending") != "pending",
        )
    }
}

private struct NewShoppingItem: Encodable {
    let kind: FilamentKind

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        try fields.encode(kind.material, forKey: AnyKey("material"))
        try fields.encodeIfPresent(kind.subtype, forKey: AnyKey("subtype"))
        try fields.encodeIfPresent(kind.brand, forKey: AnyKey("brand"))
        try fields.encodeIfPresent(kind.colorName, forKey: AnyKey("color_name"))
        try fields.encode(1, forKey: AnyKey("quantity_spools"))
    }
}

/// A drying that the server starts at a later time.
public struct PlannedDrying: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var unit: Int
    public var temperature: Int
    public var hours: Int
    /// nil when it starts as soon as the printer is free.
    public var start: Date?
    public var hasFailed: Bool
    /// The words of the server about a failure or a delay.
    public var reason: String?

    public init(
        id: Int, unit: Int, temperature: Int, hours: Int, start: Date? = nil, hasFailed: Bool = false,
        reason: String? = nil,
    ) {
        self.id = id
        self.unit = unit
        self.temperature = temperature
        self.hours = hours
        self.start = start
        self.hasFailed = hasFailed
        self.reason = reason
    }
}

struct PlannedDryingPayload: Decodable {
    let drying: PlannedDrying
    let isRunning: Bool

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let status = source.string("status")
        isRunning = status == "running"
        drying = try PlannedDrying(
            id: source.id(), unit: source.int("ams_id") ?? 0, temperature: source.int("temp") ?? 0,
            hours: source.int("duration_hours") ?? 0, start: source.date("start_after"), hasFailed: status == "failed",
            reason: source.string("error_message") ?? source.string("waiting_reason"),
        )
    }
}

private struct NewDrying: Encodable {
    let printer: Int
    let unit: Int
    let temperature: Int
    let hours: Int
    let start: Date

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        try fields.encode(printer, forKey: AnyKey("printer_id"))
        try fields.encode(unit, forKey: AnyKey("ams_id"))
        try fields.encode(temperature, forKey: AnyKey("temp"))
        try fields.encode(hours, forKey: AnyKey("duration_hours"))
        try fields.encode(start.formatted(.iso8601), forKey: AnyKey("start_after"))
    }
}

/// The requests for the cost, the forecast and the drying at a later time.
public extension BambuddyClient {
    /// The currency of the costs, for example `EUR`. An account needs a permission for it.
    func currency() async throws -> String? {
        try await get("settings/", as: SettingsPayload.self).currency
    }

    /// The archived spools too: a spool that is empty now is a part of the use.
    func allSpools() async throws -> [Spool] {
        try await list("inventory/spools", ["include_archived": "true"])
    }

    /// The last uses, the newest first.
    func spoolUses(limit: Int = 500) async throws -> [SpoolUse] {
        try await list("inventory/usage", ["limit": String(limit)])
    }

    func shoppingList() async throws -> [ShoppingItem] {
        try await list("inventory/shopping-list")
    }

    func addToShoppingList(_ kind: FilamentKind) async throws -> ShoppingItem {
        try await decode(
            ShoppingItem.self, from: call("POST", "inventory/shopping-list", body: NewShoppingItem(kind: kind)),
        )
    }

    func setBought(_ isBought: Bool, item id: Int) async throws -> ShoppingItem {
        try await decode(ShoppingItem.self, from: call(
            "PATCH", "inventory/shopping-list/\(id)/status", body: ["status": isBought ? "purchased" : "pending"],
        ))
    }

    func removeFromShoppingList(_ id: Int) async throws {
        _ = try await call("DELETE", "inventory/shopping-list/\(id)")
    }

    /// The dryings that wait or failed. A drying that runs is in the status of the printer.
    func plannedDryings(printer: Int) async throws -> [PlannedDrying] {
        try await list("scheduled-dryings", ["printer_id": String(printer)], as: PlannedDryingPayload.self)
            .filter { !$0.isRunning }.map(\.drying)
    }

    func planDrying(unit: Int, temperature: Int, hours: Int, start: Date, printer: Int) async throws {
        _ = try await call("POST", "scheduled-dryings", body: NewDrying(
            printer: printer, unit: unit, temperature: temperature, hours: hours, start: start,
        ))
    }

    func cancelPlannedDrying(_ id: Int) async throws {
        _ = try await call("DELETE", "scheduled-dryings/\(id)")
    }
}
