import Foundation

/// What a project costs until now, in the currency of the server.
public struct ProjectCosts: Codable, Equatable, Sendable {
    public var filament = 0.0
    public var energy = 0.0
    public var wear = 0.0
    /// All parts of the list, also the ones that are not there yet.
    public var parts = 0.0

    public init() {}

    public var total: Double {
        filament + energy + wear + parts
    }
}

public extension ProjectCosts {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        filament = source.double("estimated_cost") ?? 0
        energy = source.double("total_energy_cost") ?? 0
        wear = source.double("total_wear_cost") ?? 0
        parts = source.double("bom_cost") ?? 0
    }
}

/// One line in the past of a project.
public struct ProjectEvent: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case created = "project_created"
        case completed = "print_completed"
        case failed = "print_failed"
        case started = "print_started"
        case queued
    }

    /// nil for an event that this app does not know.
    public var kind: Kind?
    /// The title of the server, in English.
    public var title: String
    /// The name of the print.
    public var name: String?
    public var date: Date

    public init(kind: Kind?, title: String = "", name: String? = nil, date: Date) {
        self.kind = kind
        self.title = title
        self.name = name
        self.date = date
    }
}

public extension ProjectEvent {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        guard let date = source.date("timestamp") else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "No date"))
        }
        kind = source.string("event_type").flatMap(Kind.init)
        title = source.string("title") ?? ""
        // The text of a new project is an English sentence, not a name.
        name = kind == .created ? nil : source.string("description")
        self.date = date
    }
}

private struct ItemID: Decodable {
    let id: Int

    init(from decoder: any Decoder) throws {
        id = try LenientContainer(decoder).id()
    }
}

public extension BambuddyClient {
    /// The items of the queue that belong to a project.
    ///
    /// The answer for the project has no names, and the answer for the queue has no project.
    func queue(ofProject id: Int) async throws -> [QueueItem] {
        let own = try await Set(list("projects/\(id)/queue", as: ItemID.self).map(\.id))
        guard !own.isEmpty else { return [] }
        return try await queue().filter { own.contains($0.id) }
    }

    /// The newest events first.
    func events(ofProject id: Int) async throws -> [ProjectEvent] {
        try await list("projects/\(id)/timeline", ["limit": "50"])
    }

    /// False when the account may not change this item.
    func addQueueItem(_ item: Int, toProject id: Int) async throws -> Bool {
        let answer = try await call("POST", "projects/\(id)/add-queue", body: ["queue_item_ids": [item]])
        return try decode(ChangedPayload.self, from: answer).isChanged
    }
}
