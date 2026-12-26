import Foundation

/// The prints and the parts of one object together.
public struct Project: Codable, Equatable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable, CaseIterable {
        case active, completed, archived
    }

    public enum Priority: String, Codable, Sendable, CaseIterable {
        case low, normal, high, urgent
    }

    public var id: Int
    public var name: String
    public var status = Status.active
    /// `RRGGBB`
    public var color: String?
    public var summary: String?
    /// Only the answer for one project has the notes.
    public var notes: String?
    public var tags: [String] = []
    /// The day as `2026-12-31`. A time zone must not move it.
    public var dueDay: String?
    public var priority = Priority.normal
    public var budget: Double?
    public var link: String?
    /// The goal for the number of prints.
    public var printGoal: Int?
    /// The goal for the number of printed parts.
    public var partGoal: Int?
    public var setGoal: Int?
    /// All prints, also the failed ones.
    public var prints = 0
    /// The parts of the prints that succeeded.
    public var completed = 0
    public var failed = 0
    public var queued = 0
    public var parentID: Int?
    /// The costs with the sub-projects. Only the answer for one project has them.
    public var costs: ProjectCosts?
    /// The name of the picture. A new picture has a new name.
    public var image: String?
    /// The newest prints with a picture.
    public var previews: [Int] = []
    public var isTemplate = false

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }

    /// What is ready and what is necessary; nil without a goal.
    public var progress: (done: Int, goal: Int)? {
        if let partGoal, partGoal > 0 {
            return (completed, partGoal)
        }
        guard let printGoal, printGoal > 0 else { return nil }
        // The server counts a failed print for this goal too. A person waits for a good one.
        return (max(prints - failed, 0), printGoal)
    }

    /// The link of a person can have any scheme. The app opens only a web page.
    public var page: URL? {
        WebLink.url(link)
    }
}

public enum WebLink {
    /// nil when the text is no address of a web page.
    public static func url(_ text: String?) -> URL? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), let url = URL(string: text),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host()?.isEmpty == false
        else { return nil }
        return url
    }
}

public extension Project {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id()
        name = source.string("name") ?? "#\(id)"
        status = source.string("status").flatMap(Status.init) ?? .active
        color = source.string("color").flatMap(HexColor.first)
        summary = source.string("description")
        notes = source.string("notes")
        tags = (source.string("tags") ?? "").split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        dueDay = source.string("due_date").map { String($0.prefix(10)) }
        priority = source.string("priority").flatMap(Priority.init) ?? .normal
        budget = source.double("budget")
        link = source.string("url")
        printGoal = source.int("target_count")
        partGoal = source.int("target_parts_count")
        setGoal = source.int("target_sets")
        parentID = source.int("parent_id")
        image = source.string("cover_image_filename")
        isTemplate = source.bool("is_template") ?? false
        previews = source.list("archives", ArchivedPrint.self).filter(\.hasImage).map(\.id)
        // The list and the page of one project give the same numbers with different names.
        let stats = source.value("stats", Counts.self)
        prints = stats?.prints ?? source.int("archive_count") ?? 0
        completed = stats?.completed ?? source.int("completed_count") ?? 0
        failed = stats?.failed ?? source.int("failed_count") ?? 0
        costs = source.value("rollup_stats", ProjectCosts.self) ?? source.value("stats", ProjectCosts.self)
        queued = stats?.queued ?? source.int("queue_count") ?? 0
    }

    private struct Counts: Decodable {
        let prints, completed, failed, queued: Int

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            prints = source.int("total_archives") ?? 0
            completed = source.int("completed_prints") ?? 0
            failed = source.int("failed_prints") ?? 0
            queued = (source.int("queued_prints") ?? 0) + (source.int("in_progress_prints") ?? 0)
        }
    }
}

/// A thing to get for a project, for example screws. It is not a printed part.
public struct ProjectPart: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var needed: Int
    public var acquired: Int
    public var price: Double?
    public var link: String?
    public var note: String?

    public init(
        id: Int, name: String, needed: Int = 1, acquired: Int = 0, price: Double? = nil, link: String? = nil,
        note: String? = nil,
    ) {
        self.id = id
        self.name = name
        self.needed = needed
        self.acquired = acquired
        self.price = price
        self.link = link
        self.note = note
    }

    public var isComplete: Bool {
        acquired >= needed
    }

    public var page: URL? {
        WebLink.url(link)
    }
}

public extension ProjectPart {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        try self.init(
            id: source.id(), name: source.string("name") ?? "", needed: source.int("quantity_needed") ?? 1,
            acquired: source.int("quantity_acquired") ?? 0, price: source.double("unit_price"),
            link: source.string("sourcing_url"), note: source.string("remarks"),
        )
    }
}

/// A new value of a field, or no value in it.
public enum FieldChange<Value: Encodable & Equatable & Sendable>: Equatable, Sendable {
    case set(Value)
    case clear
}

/// The values of a project that a person can change. nil stays as it is.
public struct ProjectChange: Encodable, Equatable, Sendable {
    public var name: String?
    public var status: Project.Status?
    public var color: String?
    public var summary: String?
    public var notes: String?
    public var priority: Project.Priority?
    /// The server cannot remove these two goals.
    public var printGoal, partGoal: Int?
    public var setGoal: FieldChange<Int>?
    public var tags: FieldChange<String>?
    public var dueDay: FieldChange<String>?
    public var budget: FieldChange<Double>?
    public var link: FieldChange<String>?
    public var parent: FieldChange<Int>?

    public init() {}

    public var isEmpty: Bool {
        self == ProjectChange()
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        func put(_ change: FieldChange<some Encodable>?, _ key: String) throws {
            switch change {
            case let .set(value): try fields.encode(value, forKey: AnyKey(key))
            case .clear: try fields.encodeNil(forKey: AnyKey(key))
            case nil: break
            }
        }
        try fields.encodeIfPresent(name, forKey: AnyKey("name"))
        try fields.encodeIfPresent(status, forKey: AnyKey("status"))
        try fields.encodeIfPresent(color.map { "#" + $0 }, forKey: AnyKey("color"))
        try fields.encodeIfPresent(summary, forKey: AnyKey("description"))
        try fields.encodeIfPresent(notes, forKey: AnyKey("notes"))
        try fields.encodeIfPresent(priority, forKey: AnyKey("priority"))
        try fields.encodeIfPresent(printGoal, forKey: AnyKey("target_count"))
        try fields.encodeIfPresent(partGoal, forKey: AnyKey("target_parts_count"))
        try put(setGoal, "target_sets")
        try put(tags, "tags")
        try put(budget, "budget")
        try put(link, "url")
        switch parent {
        case let .set(id): try fields.encode(id, forKey: AnyKey("parent_id"))
        // The server ignores null here. Zero removes the parent.
        case .clear: try fields.encode(0, forKey: AnyKey("parent_id"))
        case nil: break
        }
        switch dueDay {
        case let .set(day): try fields.encode(day + "T00:00:00", forKey: AnyKey("due_date"))
        case .clear: try fields.encodeNil(forKey: AnyKey("due_date"))
        case nil: break
        }
    }
}

/// The values of a part that a person can change. nil stays as it is, and an empty text removes the value.
public struct PartChange: Encodable, Equatable, Sendable {
    public var name: String?
    public var needed: Int?
    public var acquired: Int?
    /// Zero removes the price.
    public var price: Double?
    public var link: String?
    public var note: String?

    public init() {}

    public var isEmpty: Bool {
        self == PartChange()
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        try fields.encodeIfPresent(name, forKey: AnyKey("name"))
        try fields.encodeIfPresent(needed, forKey: AnyKey("quantity_needed"))
        try fields.encodeIfPresent(acquired, forKey: AnyKey("quantity_acquired"))
        try fields.encodeIfPresent(price, forKey: AnyKey("unit_price"))
        try fields.encodeIfPresent(link, forKey: AnyKey("sourcing_url"))
        try fields.encodeIfPresent(note, forKey: AnyKey("remarks"))
    }
}

struct ChangedPayload: Decodable {
    let isChanged: Bool

    init(from decoder: any Decoder) throws {
        isChanged = try LenientContainer(decoder).int("count") ?? 0 > 0
    }
}

/// The requests for projects.
public extension BambuddyClient {
    static let projectPage = 100

    /// The templates are in the same list, and only a second list tells which ones they are.
    func projects() async throws -> [Project] {
        async let all = list("projects/", as: Project.self)
        let templates = try await Set(list("projects/templates", as: Project.self).map(\.id))
        return try await all.map { project in
            var project = project
            project.isTemplate = templates.contains(project.id)
            return project
        }
    }

    func project(_ id: Int) async throws -> Project {
        try await get("projects/\(id)")
    }

    func addProject(_ change: ProjectChange) async throws -> Project {
        try await decode(Project.self, from: call("POST", "projects/", body: change))
    }

    func changeProject(_ id: Int, _ change: ProjectChange) async throws -> Project {
        try await decode(Project.self, from: call("PATCH", "projects/\(id)", body: change))
    }

    /// The prints and the files stay on the server.
    func deleteProject(_ id: Int) async throws {
        _ = try await call("DELETE", "projects/\(id)")
    }

    /// The prints that this account may see, with the newest first.
    func prints(ofProject id: Int, offset: Int = 0) async throws -> [ArchivedPrint] {
        try await list("projects/\(id)/archives", ["limit": String(Self.projectPage), "offset": String(offset)])
    }

    /// False when the account may not change this print: the server gives no error for it.
    func addPrint(_ print: Int, toProject id: Int) async throws -> Bool {
        let answer = try await call("POST", "projects/\(id)/add-archives", body: ["archive_ids": [print]])
        return try decode(ChangedPayload.self, from: answer).isChanged
    }

    func removePrint(_ print: Int, fromProject id: Int) async throws -> Bool {
        let answer = try await call("POST", "projects/\(id)/remove-archives", body: ["archive_ids": [print]])
        return try decode(ChangedPayload.self, from: answer).isChanged
    }

    func parts(ofProject id: Int) async throws -> [ProjectPart] {
        try await list("projects/\(id)/bom")
    }

    func addPart(_ change: PartChange, toProject id: Int) async throws -> ProjectPart {
        try await decode(ProjectPart.self, from: call("POST", "projects/\(id)/bom", body: change))
    }

    func changePart(_ part: Int, ofProject id: Int, _ change: PartChange) async throws -> ProjectPart {
        try await decode(ProjectPart.self, from: call("PATCH", "projects/\(id)/bom/\(part)", body: change))
    }

    func deletePart(_ part: Int, ofProject id: Int) async throws {
        _ = try await call("DELETE", "projects/\(id)/bom/\(part)")
    }

    func projectImage(_ id: Int) async throws -> Data {
        try await call("GET", "projects/\(id)/cover-image")
    }
}
