import BambuddyAPI
import Foundation

/// What the server permits for projects.
public struct ProjectRights: Codable, Equatable, Sendable {
    public var creates = true
    public var changes = true
    public var deletes = true
    public var connectsFolders = true

    public init() {}

    init(_ rights: AccountRights) {
        creates = rights.allows(.createProject)
        changes = rights.allows(.changeProject)
        deletes = rights.allows(.deleteProject)
        connectsFolders = rights.allows(.changeLibrary)
    }
}

/// The values of the form for one part.
public struct PartDraft: Codable, Equatable, Sendable {
    /// nil for a new part.
    public var id: Int?
    public var name = ""
    public var needed = 1
    /// The price of one piece as the person writes it.
    public var price = ""
    public var link = ""
    public var note = ""

    public init() {}

    init(_ part: ProjectPart) {
        id = part.id
        name = part.name
        needed = part.needed
        price = Amount.text(part.price)
        link = part.link ?? ""
        note = part.note ?? ""
    }

    public var hasWrongPrice: Bool {
        !price.trimmed.isEmpty && Amount.value(price) == nil
    }

    public var hasWrongLink: Bool {
        !link.trimmed.isEmpty && WebLink.url(link) == nil
    }

    public var isComplete: Bool {
        !name.trimmed.isEmpty && needed > 0 && !hasWrongPrice && !hasWrongLink
    }

    func change(from part: ProjectPart?) -> PartChange {
        let old = part.map(PartDraft.init) ?? PartDraft()
        var change = PartChange()
        if name.trimmed != old.name { change.name = name.trimmed }
        if needed != old.needed || part == nil { change.needed = needed }
        if price != old.price { change.price = Amount.value(price) ?? 0 }
        if link.trimmed != old.link { change.link = link.trimmed }
        if note.trimmed != old.note { change.note = note.trimmed }
        return change
    }
}

/// An amount of money as a person writes it.
enum Amount {
    static func text(_ amount: Double?) -> String {
        guard let amount else { return "" }
        return amount == amount.rounded() ? String(Int(amount)) : String((amount * 100).rounded() / 100)
    }

    static func value(_ text: String) -> Double? {
        Double(text.trimmed.replacingOccurrences(of: ",", with: "."))
            .flatMap { $0 >= 0 && $0 < 1_000_000_000 ? $0 : nil }
    }
}

public struct ProjectsState: Codable, Equatable, Sendable {
    public var projects: [Project] = []
    public var templates: [Project] = []
    /// The person selected this template, and the app asks what to do.
    public var template: Int?
    /// A copy from or to a template is in progress.
    public var isCopying = false
    /// The opened project is the source of a new template.
    public var hasNewTemplate = false
    /// An error of a template or of a folder.
    public var shelfError: UserError?
    public var hasLoaded = false
    public var isVisible = false
    /// The list also has the complete and the archived projects.
    public var showsAll = false
    public var rights = ProjectRights()
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    /// The server refused the list.
    public var listError: UserError?
    /// A change of a project failed after the person left the project. A read of the list does not remove it.
    public var lateError: UserError?
    public var error: UserError?

    public var opened: Int?
    /// The opened project with its notes.
    public var project: Project?
    public var prints: [ArchivedPrint] = []
    public var hasPrints = false
    public var hasMorePrints = false
    public var isLoadingPrints = false
    /// nil before the first answer.
    public var parts: [ProjectPart]?
    public var plan = ProjectPlan()
    public var isChoosingFolder = false
    /// All folders of the library; nil before the answer.
    public var folderChoice: [LibraryFolder]?
    public var folderToMove: Int?
    public var busyFolder: Int?
    /// The list of events has all lines, not only the newest ones.
    public var showsAllEvents = false
    /// The numbers that the server does not have yet.
    public var unsent: [Int: Int] = [:]

    /// The form of a part is open while this has a value.
    public var part: PartDraft?
    public var originalPart: PartDraft?
    public var isSavingPart = false
    public var asksDeletePart = false
    public var partError: UserError?

    public init() {}

    public var visible: [Project] {
        let ranks: [Project.Status: Int] = [.active: 0, .completed: 1, .archived: 2]
        return projects.enumerated()
            .filter { showsAll || $0.element.status == .active }
            .sorted { (ranks[$0.element.status] ?? 0, $0.offset) < (ranks[$1.element.status] ?? 0, $1.offset) }
            .map(\.element)
    }

    public var openedProject: Project? {
        project ?? projects.first { $0.id == opened }
    }

    /// The server counts prints that this account may not see.
    public var hidesPrints: Bool {
        guard hasPrints, !hasMorePrints, let project = openedProject else { return false }
        // One print of the history can have some runs.
        return project.prints > prints.reduce(0) { $0 + $1.printCount }
    }
}
