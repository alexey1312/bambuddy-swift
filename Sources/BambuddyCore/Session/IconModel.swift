import ReflexKit

/// The icons of the app on the Home Screen.
public enum AppIcon: String, CaseIterable, Codable, Identifiable, Sendable {
    case classic, carbon, paper, tangerine, multicolor
    case newYearTree, newYearSnow, valentine, nauryz, halloween, birthday, easter

    public static let everyday: [AppIcon] = [.classic, .carbon, .paper, .tangerine, .multicolor]
    public static let holidays: [AppIcon] = [
        .newYearTree, .newYearSnow, .valentine, .nauryz, .easter, .halloween, .birthday,
    ]

    public var id: String {
        rawValue
    }
}

/// The system keeps the selected icon, so the app does not save it.
public protocol IconSwitch: Sendable {
    @MainActor func current() -> AppIcon
    @MainActor func set(_ icon: AppIcon) async throws
}

public enum IconAction: Sendable {
    case open, close
    case select(AppIcon)
    /// Asks for the refused icon again.
    case retry
    case closeError
}

public enum IconMessage: Sendable {
    /// The settings are on the screen.
    case appeared
    case changed(AppIcon, isDone: Bool)
}

public struct IconState: Codable, Equatable, Sendable {
    public var isOpen = false
    public var selected = AppIcon.classic
    /// The icon that the system sets now.
    public var pending: AppIcon?
    /// The icon that the system did not set.
    public var refused: AppIcon?
}

/// The page with the icons of the app.
public final class IconModel: ScreenModel<IconState, IconAction, IconMessage> {
    private let system: any IconSwitch

    init(system: any IconSwitch) {
        self.system = system
        super.init(initialState: IconState())
    }

    override public func update(_ state: inout IconState, _ event: Event) -> Effect<IconMessage> {
        switch event {
        case .action(.open):
            state.isOpen = true
            state.selected = system.current()
        case .action(.close):
            state.isOpen = false
            state.refused = nil
        case .action(.closeError): state.refused = nil
        case .message(.appeared):
            state.selected = system.current()
        case let .action(.select(icon)): return change(&state, to: icon)
        case .action(.retry):
            guard let icon = state.refused else { return .none }
            return change(&state, to: icon)
        case let .message(.changed(icon, isDone)):
            state.pending = nil
            if isDone {
                state.selected = icon
            } else {
                state.refused = icon
            }
        }
        return .none
    }

    private func change(_ state: inout IconState, to icon: AppIcon) -> Effect<IconMessage> {
        guard state.pending == nil, state.selected != icon else { return .none }
        state.pending = icon
        state.refused = nil
        return .run { [system] send in
            do {
                try await system.set(icon)
                await send(.changed(icon, isDone: true))
            } catch {
                await send(.changed(icon, isDone: false))
            }
        }
    }
}
