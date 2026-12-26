import BambuddyAPI
import Foundation
import ReflexKit

/// The values of the form for one project.
public struct ProjectDraft: Codable, Equatable, Sendable {
    /// nil for a new project.
    public var id: Int?
    public var name = ""
    /// `RRGGBB`
    public var color = "22B69E"
    public var notes = ""
    /// The tags with a comma between them.
    public var tags = ""
    public var link = ""
    /// The day as `2026-12-31`; nil without a date.
    public var dueDay: String?
    public var priority = Project.Priority.normal
    public var budget = ""
    public var printGoal = ""
    public var partGoal = ""
    /// How many good prints each file needs.
    public var setGoal = ""
    /// The project above this one.
    public var parentID: Int?

    public init() {}

    init(_ project: Project) {
        id = project.id
        name = project.name
        color = project.color ?? "9AA1A8"
        notes = project.notes ?? ""
        tags = project.tags.joined(separator: ", ")
        link = project.link ?? ""
        dueDay = project.dueDay
        priority = project.priority
        budget = Amount.text(project.budget)
        printGoal = project.printGoal.map(String.init) ?? ""
        partGoal = project.partGoal.map(String.init) ?? ""
        setGoal = project.setGoal.map(String.init) ?? ""
        parentID = project.parentID
    }

    public var hasWrongLink: Bool {
        !link.trimmed.isEmpty && WebLink.url(link) == nil
    }

    public var hasWrongBudget: Bool {
        !budget.trimmed.isEmpty && Amount.value(budget) == nil
    }

    public var hasWrongGoal: Bool {
        [printGoal, partGoal, setGoal].contains { !$0.trimmed.isEmpty && Self.goal($0) == nil }
    }

    public var isComplete: Bool {
        !name.trimmed.isEmpty && !hasWrongLink && !hasWrongBudget && !hasWrongGoal
    }

    private static func goal(_ text: String) -> Int? {
        Int(text.trimmed).flatMap { $0 > 0 && $0 < 1_000_000 ? $0 : nil }
    }

    /// Only the changed values. A second person can change the other ones at the same time.
    func change(from project: Project?) -> ProjectChange {
        let isNew = project == nil
        let old = project.map(ProjectDraft.init) ?? ProjectDraft()
        func text(_ path: KeyPath<ProjectDraft, String>) -> FieldChange<String>? {
            let value = self[keyPath: path].trimmed
            guard value != old[keyPath: path] else { return nil }
            return value.isEmpty ? .clear : .set(value)
        }
        var change = ProjectChange()
        if name.trimmed != old.name { change.name = name.trimmed }
        if color != old.color || isNew { change.color = color }
        if notes.trimmed != old.notes { change.notes = notes.trimmed }
        if priority != old.priority { change.priority = priority }
        change.tags = text(\.tags)
        change.link = text(\.link)
        if dueDay != old.dueDay { change.dueDay = dueDay.map { .set($0) } ?? .clear }
        if budget.trimmed != old.budget { change.budget = Amount.value(budget).map { .set($0) } ?? .clear }
        if printGoal.trimmed != old.printGoal { change.printGoal = Self.goal(printGoal) }
        if partGoal.trimmed != old.partGoal { change.partGoal = Self.goal(partGoal) }
        if setGoal.trimmed != old.setGoal { change.setGoal = Self.goal(setGoal).map { .set($0) } ?? .clear }
        if parentID != old.parentID { change.parent = parentID.map { .set($0) } ?? .clear }
        return change
    }
}

public enum ProjectFormAction: Sendable {
    case edit(ProjectDraft)
    case save
    case requestDelete, confirmDelete, cancelDelete
    /// The first offer in the question before a delete: a person can take it back.
    case archive
    /// A form with changes asks first.
    case closeForm
    case discardChanges, keepChanges
}

public enum ProjectFormMessage: Sendable {
    case open(Project?, parents: [Project], canDelete: Bool)
    case saved(Result<Project, APIError>)
    case deleted(Int, APIError?)
}

public struct ProjectFormState: Codable, Equatable, Sendable {
    /// The form is open while this has a value.
    public var draft: ProjectDraft?
    public var original: ProjectDraft?
    public var status = Project.Status.active
    public var canDelete = false
    /// The projects that can be above this one.
    public var parents: [Project] = []
    public var isSaving = false
    public var asksDelete = false
    public var asksDiscard = false
    public var error: UserError?

    public init() {}

    public var hasChanges: Bool {
        draft != original
    }

    public var canSave: Bool {
        draft?.isComplete == true && hasChanges && !isSaving
    }

    /// The person removed a goal, and the server cannot remove it.
    public var keepsPrintGoal: Bool {
        draft?.printGoal.trimmed.isEmpty == true && original?.printGoal.isEmpty == false
    }

    public var keepsPartGoal: Bool {
        draft?.partGoal.trimmed.isEmpty == true && original?.partGoal.isEmpty == false
    }
}

public final class ProjectFormModel: ScreenModel<ProjectFormState, ProjectFormAction, ProjectFormMessage> {
    var onSaved: (@MainActor (Project) -> Void)?
    var onDeleted: (@MainActor (Int) -> Void)?

    private let client: BambuddyClient
    private var project: Project?

    init(client: BambuddyClient) {
        self.client = client
        super.init(initialState: ProjectFormState())
    }

    override public func update(_ state: inout ProjectFormState, _ event: Event) -> Effect<ProjectFormMessage> {
        switch event {
        case let .action(action): return act(&state, action)
        case let .message(.open(project, parents, canDelete)):
            guard !state.isSaving else { return .none }
            self.project = project
            state = ProjectFormState()
            state.draft = project.map(ProjectDraft.init) ?? ProjectDraft()
            state.original = state.draft
            state.status = project?.status ?? .active
            state.parents = parents
            state.canDelete = canDelete && project != nil
        case let .message(.saved(.success(project))):
            state = ProjectFormState()
            return .run { [weak self] _ in self?.onSaved?(project) }
        case let .message(.saved(.failure(error))):
            state.isSaving = false
            state.error = UserError(error)
        case let .message(.deleted(id, nil)):
            state = ProjectFormState()
            return .run { [weak self] _ in self?.onDeleted?(id) }
        case let .message(.deleted(_, error?)):
            state.isSaving = false
            state.error = UserError(error)
        }
        return .none
    }

    private func act(_ state: inout ProjectFormState, _ action: ProjectFormAction) -> Effect<ProjectFormMessage> {
        guard let draft = state.draft, !state.isSaving else { return .none }
        switch action {
        case let .edit(new):
            guard new.id == draft.id else { return .none }
            state.draft = new
        case .save:
            guard draft.isComplete else { return .none }
            let change = draft.change(from: project)
            guard !change.isEmpty else {
                // Only a goal that the server keeps has a change.
                state.draft = state.original
                return .none
            }
            return send(&state, change)
        case .requestDelete: state.asksDelete = state.canDelete
        case .cancelDelete: state.asksDelete = false
        case .archive:
            state.asksDelete = false
            guard project != nil, state.status != .archived else { return .none }
            var change = ProjectChange()
            change.status = .archived
            return send(&state, change)
        case .confirmDelete:
            guard state.asksDelete, let id = draft.id else { return .none }
            state.asksDelete = false
            state.isSaving = true
            return .run(id: "save") { [client] send in
                switch await attempt({ try await client.deleteProject(id) }) {
                case .success: send(.deleted(id, nil))
                case let .failure(error): send(.deleted(id, error))
                }
            }
        case .closeForm:
            if state.hasChanges {
                state.asksDiscard = true
            } else {
                state = ProjectFormState()
            }
        case .discardChanges: state = ProjectFormState()
        case .keepChanges: state.asksDiscard = false
        }
        return .none
    }

    private func send(_ state: inout ProjectFormState, _ change: ProjectChange) -> Effect<ProjectFormMessage> {
        state.isSaving = true
        state.error = nil
        let id = project?.id
        return .run(id: "save") { [client] send in
            await send(.saved(attempt {
                if let id {
                    try await client.changeProject(id, change)
                } else {
                    try await client.addProject(change)
                }
            }))
        }
    }
}
