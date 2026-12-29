import BambuddyAPI
import Foundation
import ReflexKit

public enum FilamentAction: Sendable {
    case refresh
    case showLowOnly(Bool)
    case search(String)
    case addSpool
    case openSpool(Int)
    case edit(SpoolDraft)
    case save
    case requestArchive, confirmArchive, cancelArchive
    /// A form with changes asks first.
    case closeSpool
    case discardChanges, keepChanges
}

public enum FilamentMessage: Sendable {
    case setVisible(Bool)
    case changed
    case loaded(Result<[Spool], APIError>)
    case limit(Double)
    case forecast([Shortage])
    case saved(Result<Spool, APIError>)
    case archived(Int, Result<Bool, APIError>)
}

/// The values of the form for one spool.
public struct SpoolDraft: Codable, Equatable, Sendable {
    public static let materials = ["PLA", "PETG", "ABS", "ASA", "TPU", "PC", "PA", "PVA"]
    public static let weights = [250, 500, 750, 1000]

    /// nil for a new spool.
    public var id: Int?
    public var material = "PLA"
    public var brand = ""
    public var colorName = ""
    public var color = "22B69E"
    public var labelGrams = 1000
    public var remainingGrams = 1000
    public var place = ""
    /// The price of one kilogram as the person writes it.
    public var price = ""

    public init() {}

    init(_ spool: Spool) {
        id = spool.id
        material = spool.material
        brand = spool.brand ?? ""
        colorName = spool.colorName ?? ""
        color = spool.color ?? "9AA1A8"
        labelGrams = Int(spool.labelGrams.rounded())
        remainingGrams = Int(spool.remainingGrams.rounded())
        place = spool.place ?? ""
        price = spool.pricePerKg.map(Self.text) ?? ""
    }

    private static func text(_ price: Double) -> String {
        price == price.rounded() ? String(Int(price)) : String((price * 100).rounded() / 100)
    }

    /// nil when the text is no price.
    var pricePerKg: Double? {
        Double(price.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
            .flatMap { $0 >= 0 && $0 < 1_000_000 ? $0 : nil }
    }

    /// From 0 to 1.
    public var part: Double {
        labelGrams > 0 ? min(Double(remainingGrams) / Double(labelGrams), 1) : 0
    }

    public var isComplete: Bool {
        !material.trimmingCharacters(in: .whitespaces).isEmpty && labelGrams > 0
    }

    /// Only the changed values: the server locks a weight that it gets, so an old one must not go with a new name.
    func change(from spool: Spool?) -> SpoolChange {
        let old = spool.map(SpoolDraft.init)
        func text(_ path: KeyPath<SpoolDraft, String>) -> String? {
            let value = self[keyPath: path].trimmingCharacters(in: .whitespaces)
            // A new spool needs no empty values. An old spool can lose its value.
            return value == old?[keyPath: path] || (old == nil && value.isEmpty) ? nil : value
        }
        var change = SpoolChange()
        change.material = text(\.material)
        change.brand = text(\.brand)
        change.colorName = text(\.colorName)
        change.color = text(\.color)
        change.place = text(\.place)
        if price != old?.price {
            change.pricePerKg = price.isEmpty ? 0 : pricePerKg
        }
        if labelGrams != old?.labelGrams {
            change.labelGrams = labelGrams
        }
        if remainingGrams != old?.remainingGrams || labelGrams != old?.labelGrams {
            change.usedGrams = Double(max(labelGrams - remainingGrams, 0))
        }
        return change
    }
}

extension Spool {
    /// The search of a person. An empty text matches each spool.
    func matches(_ query: String) -> Bool {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        return text.isEmpty || [material, subtype, brand, colorName, place]
            .contains { $0?.lowercased().contains(text) ?? false }
    }
}

public struct FilamentState: Codable, Equatable, Sendable {
    public var spools: [Spool] = []
    public var hasLoaded = false
    public var isVisible = false
    public var isLowOnly = false
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    public var query = ""
    /// The limit of the server in percent, for spools without their own limit.
    public var lowLimit = Spool.defaultLowPercent
    public var error: UserError?
    /// The form is open while this has a value.
    public var draft: SpoolDraft?
    /// The form before the changes of the person.
    public var original: SpoolDraft?
    public var isSaving = false
    public var asksArchive = false
    public var asksDiscard = false
    /// The days that a filament lasts, for each one that ends soon.
    public var daysLeft: [String: Int] = [:]

    /// Why a spool is in the list "Ends soon".
    public enum Warning: Equatable, Sendable {
        /// All spools of this filament together end in this number of days.
        case days(Int)
        /// This spool is almost empty.
        case low
    }

    public func warning(_ spool: Spool) -> Warning? {
        if let days = daysLeft[FilamentKind(spool).key] {
            return .days(days)
        }
        return spool.isLow(serverLimit: lowLimit) ? .low : nil
    }

    public var lowCount: Int {
        spools.count { warning($0) != nil }
    }

    public var hasChanges: Bool {
        draft != original
    }

    /// The spools for the screen: with the least filament first when the user wants only the low ones.
    public var visible: [Spool] {
        let found = spools.filter { (!isLowOnly || warning($0) != nil) && $0.matches(query) }
        return isLowOnly ? found.sorted { $0.remainingPart < $1.remainingPart } : found
    }
}

public final class FilamentModel: ScreenModel<FilamentState, FilamentAction, FilamentMessage> {
    private let client: BambuddyClient

    init(client: BambuddyClient) {
        self.client = client
        super.init(initialState: FilamentState())
    }

    override public func update(_ state: inout FilamentState, _ event: Event) -> Effect<FilamentMessage> {
        switch event {
        case .action(.refresh): return load()
        case let .action(.showLowOnly(isLowOnly)): state.isLowOnly = isLowOnly
        case let .action(.search(text)): state.query = text
        case .action(.addSpool): open(&state, SpoolDraft())
        case let .action(.openSpool(id)):
            guard let spool = state.spools.first(where: { $0.id == id }) else { return .none }
            open(&state, SpoolDraft(spool))
        case let .action(.edit(draft)): edit(&state, draft)
        case .action(.save): return save(&state)
        case .action(.requestArchive): state.asksArchive = state.draft?.id != nil && !state.isSaving
        case .action(.cancelArchive): state.asksArchive = false
        case .action(.confirmArchive): return archive(&state)
        case .action(.closeSpool):
            guard !state.isSaving else { return .none }
            if state.hasChanges {
                state.asksDiscard = true
            } else {
                open(&state, nil)
            }
        case .action(.discardChanges): open(&state, nil)
        case .action(.keepChanges): state.asksDiscard = false
        case let .message(.saved(result)):
            state.isSaving = false
            switch result {
            case let .success(spool):
                state.spools = state.spools.filter { $0.id != spool.id } + [spool]
                state.successes += 1
                open(&state, nil)
                // The server decides about the order.
                return load()
            case let .failure(error): state.error = UserError(error)
            }
        case let .message(.archived(id, result)):
            state.isSaving = false
            switch result {
            case .success:
                state.spools.removeAll { $0.id == id }
                state.successes += 1
                open(&state, nil)
                // A read that started before the change still has the spool.
                return load()
            case let .failure(error): state.error = UserError(error)
            }
        case let .message(.setVisible(isVisible)):
            state.isVisible = isVisible
            return isVisible ? load() : .none
        case .message(.changed):
            return state.isVisible ? load() : .none
        case let .message(.loaded(result)): show(&state, result)
        case let .message(.limit(limit)):
            state.lowLimit = limit
        case let .message(.forecast(shortages)):
            state.daysLeft = Dictionary(shortages.map { ($0.id, $0.days) }) { first, _ in first }
        }
        return .none
    }

    private func show(_ state: inout FilamentState, _ result: Result<[Spool], APIError>) {
        if case let .success(spools) = result {
            state.spools = spools
            state.hasLoaded = true
        }
        // An open form shows the error of its own request.
        guard state.draft == nil else { return }
        state.error = if case let .failure(error) = result { UserError(error) } else { nil }
    }

    private func open(_ state: inout FilamentState, _ draft: SpoolDraft?) {
        guard !state.isSaving else { return }
        state.draft = draft
        state.original = draft
        state.asksArchive = false
        state.asksDiscard = false
        state.error = nil
    }

    private func edit(_ state: inout FilamentState, _ draft: SpoolDraft) {
        guard let old = state.draft, !state.isSaving else { return }
        var draft = draft
        draft.id = old.id
        if draft.labelGrams != old.labelGrams, old.remainingGrams == old.labelGrams {
            // A full spool stays full with a different size.
            draft.remainingGrams = draft.labelGrams
        }
        draft.remainingGrams = min(max(draft.remainingGrams, 0), max(draft.labelGrams, 0))
        state.draft = draft
    }

    private func save(_ state: inout FilamentState) -> Effect<FilamentMessage> {
        guard let draft = state.draft, draft.isComplete, !state.isSaving else { return .none }
        let change = draft.change(from: state.spools.first { $0.id == draft.id })
        guard !change.isEmpty else {
            open(&state, nil)
            return .none
        }
        state.isSaving = true
        state.error = nil
        return .run(id: "save") { [client] send in
            await send(.saved(attempt {
                if let id = draft.id {
                    try await client.changeSpool(id, change)
                } else {
                    try await client.addSpool(change)
                }
            }))
        }
    }

    private func archive(_ state: inout FilamentState) -> Effect<FilamentMessage> {
        guard state.asksArchive, let id = state.draft?.id else { return .none }
        state.asksArchive = false
        state.isSaving = true
        return .run(id: "save") { [client] send in
            await send(.archived(id, attempt {
                try await client.archiveSpool(id)
                return true
            }))
        }
    }

    private func load() -> Effect<FilamentMessage> {
        .run(id: "load") { [client] send in
            await send(.loaded(attempt { try await client.spools() }))
            // An account without this permission keeps the usual limit.
            if let limit = try? await client.lowStockLimit() {
                send(.limit(limit))
            }
        }
    }
}
