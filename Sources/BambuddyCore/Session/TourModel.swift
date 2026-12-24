import ReflexKit

/// The steps of the tour: the way of one print through the app.
public enum TourPage: String, Codable, Sendable, CaseIterable, Identifiable {
    case welcome, models, queue, printers, filament, history, outside, start

    public var id: String {
        rawValue
    }

    /// The section that this page is about.
    public var section: Section? {
        switch self {
        case .models: .models
        case .queue: .queue
        case .printers: .printers
        case .filament: .filament
        case .history: .history
        case .welcome, .outside, .start: nil
        }
    }
}

public enum TourAction: Sendable {
    case next
    case back
    /// The button of the printer on its page. It works, so a person can try it.
    case togglePause
    case close
    case startDemo
}

public enum TourMessage: Sendable {}

public struct TourState: Codable, Equatable, Sendable {
    public var pages: [TourPage]
    public var page: TourPage
    public var isPaused = false

    public var index: Int {
        pages.firstIndex(of: page) ?? 0
    }

    public var isLast: Bool {
        page == pages.last
    }
}

public final class TourModel: ScreenModel<TourState, TourAction, TourMessage> {
    enum End {
        case closed, demo
    }

    private let onEnd: @MainActor @Sendable (End) -> Void

    /// - Parameter isFirst: The first start ends with the connection. The tour from the settings does not.
    init(isFirst: Bool, hasOutside: Bool, onEnd: @escaping @MainActor @Sendable (End) -> Void) {
        self.onEnd = onEnd
        let pages = TourPage.allCases.filter {
            switch $0 {
            case .outside: hasOutside
            case .start: isFirst
            default: true
            }
        }
        super.init(initialState: TourState(pages: pages, page: .welcome))
    }

    override public func update(_ state: inout TourState, _ event: Event) -> Effect<TourMessage> {
        guard case let .action(action) = event else { return .none }
        switch action {
        case .next:
            guard !state.isLast else { return end(.closed) }
            state.page = state.pages[state.index + 1]
            state.isPaused = false
        case .back:
            guard state.index > 0 else { return .none }
            state.page = state.pages[state.index - 1]
            state.isPaused = false
        case .togglePause:
            guard state.page == .printers else { return .none }
            state.isPaused.toggle()
        case .close: return end(.closed)
        case .startDemo:
            guard state.pages.contains(.start) else { return .none }
            return end(.demo)
        }
        return .none
    }

    private func end(_ end: End) -> Effect<TourMessage> {
        .run { [onEnd] _ in onEnd(end) }
    }
}
