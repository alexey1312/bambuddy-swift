import Foundation

/// What the waiting prints of one printer need from a person.
public struct TodoGroup: Codable, Equatable, Sendable, Identifiable {
    /// nil when the prints can go to each printer of a model.
    public var printer: Int?
    public var name: String
    public var entries: [TodoEntry]

    public var id: String {
        printer.map(String.init) ?? name
    }

    public init(printer: Int?, name: String, entries: [TodoEntry]) {
        self.printer = printer
        self.name = name
        self.entries = entries
    }
}

public struct TodoEntry: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case clearPlate = "plate_clear"
        case refillPlates = "plate_changer_empty"
        case insertCard = "no_sd_card"
        case loadFilament = "load_filament"
        case start = "start_staged"
        case sensor = "sensor_interlock"
        case power = "power_on_failed"
        case lastPrintFailed = "last_print_failed"
        case missingFile = "restore_file"
    }

    public struct Job: Codable, Equatable, Sendable, Identifiable {
        public var id: Int
        public var name: String
        public var canStart: Bool

        public init(id: Int, name: String, canStart: Bool = false) {
            self.id = id
            self.name = name
            self.canStart = canStart
        }
    }

    public struct Filament: Codable, Equatable, Sendable {
        public var material: String
        public var color: String?
        public var colorName: String?
        /// No spool of the inventory has it.
        public var isOutOfStock = false
        /// The filament is in the printer, but its spool has too little.
        public var isShort = false
        /// Where the short spool is, and what it has.
        public var slots: [Slot] = []
        public var neededGrams: Double?
    }

    public struct Slot: Codable, Equatable, Sendable {
        public var unit: Int
        public var slot: Int
        public var remainingGrams: Double?
    }

    public var kind: Kind
    public var jobs: [Job]
    public var filaments: [Filament]
    /// The printers of a model that the entry is about.
    public var printers: [String]
    /// The name of a file or the reason of a sensor, in the words of the server.
    public var detail: String?
    /// The model for `resume(model:)`.
    public var model: String?

    public init(
        kind: Kind, jobs: [Job] = [], filaments: [Filament] = [], printers: [String] = [], detail: String? = nil,
        model: String? = nil,
    ) {
        self.kind = kind
        self.jobs = jobs
        self.filaments = filaments
        self.printers = printers
        self.detail = detail
        self.model = model
    }
}

public extension TodoGroup {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let model = source.string("target_model")
        printer = source.int("printer_id")
        name = source.string("printer_name") ?? model ?? "?"
        entries = source.list("entries", TodoEntry.self)
    }
}

public extension TodoEntry {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        guard let kind = source.string("kind").flatMap(Kind.init) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "an unknown kind"))
        }
        self.init(
            kind: kind, jobs: source.list("jobs", Job.self), filaments: source.list("filaments", Filament.self),
            printers: source.list("printers", Name.self).map(\.name), detail: source.string("detail"),
            model: source.string("model"),
        )
    }

    private struct Name: Decodable {
        let name: String
    }
}

public extension TodoEntry.Job {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        try self.init(id: source.id(), name: source.string("name") ?? "", canStart: source.bool("can_start") ?? false)
    }
}

public extension TodoEntry.Filament {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        material = source.string("type") ?? "?"
        color = source.string("color").flatMap(HexColor.first)
        colorName = source.string("color_name")
        isOutOfStock = source.bool("no_stock") ?? false
        isShort = source.bool("short") ?? false
        slots = source.list("short_trays", TodoEntry.Slot.self)
        neededGrams = source.double("required_grams")
    }
}

public extension TodoEntry.Slot {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        unit = source.int("ams_id") ?? 0
        slot = source.int("tray_id") ?? 0
        remainingGrams = source.double("remaining_grams")
    }
}

public extension BambuddyClient {
    /// Bambuddy before 1.4 does not have the list.
    func todo() async throws -> [TodoGroup] {
        struct Answer: Decodable {
            let groups: LenientList<TodoGroup>
        }
        do {
            return try await decode(Answer.self, from: call("GET", "queue/todo")).groups.items
                .filter { !$0.entries.isEmpty }
        } catch APIError.rejected(404, _) {
            return []
        } catch APIError.rejected(422, _) {
            // An old server reads "todo" as the number of a print.
            return []
        }
    }

    /// The person put clean plates into the plate changer.
    func refillPlates(_ printer: Int) async throws {
        try await command("printers/\(printer)/refill-plates")
    }

    /// The queue continues after a failed print, on each printer of the model.
    func resumeQueue(model: String) async throws {
        guard let name = model.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return }
        try await command("queue/model/\(name)/resume")
    }

    func resumeQueue(printer: Int) async throws {
        try await command("queue/printer/\(printer)/resume")
    }
}
