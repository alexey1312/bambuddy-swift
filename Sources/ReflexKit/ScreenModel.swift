/// The base of each screen: one state, one writer.
///
/// A view reads `state` and calls `send`. A subclass overrides `update`, the only function that changes the state.
/// `update` is synchronous: a caller sees the result immediately after `send`.
@MainActor
open class ScreenModel<State: Equatable & Sendable, Action: Sendable, Message: Sendable> {
    public enum Event: Sendable {
        /// The user did something.
        case action(Action)
        /// The app received something: an answer, a live update, a timer.
        case message(Message)
    }

    public private(set) var state: State

    /// The interface keeps its observable copy of the state here, one for each model.
    public var attachment: AnyObject?

    /// The interface sets this closure. The model calls it one time after each change.
    public var onChange: (@MainActor () -> Void)?

    private var tasks: [String: (serial: Int, task: Task<Void, Never>)] = [:]
    private var serial = 0
    private var isClosed = false

    public init(initialState: State) {
        state = initialState
    }

    public final func send(_ action: Action) {
        handle(.action(action))
    }

    /// Only the model and its parent call this function. A view calls `send`.
    public final func receive(_ message: Message) {
        handle(.message(message))
    }

    /// Changes `state` and returns the work that follows.
    open func update(_: inout State, _: Event) -> Effect<Message> {
        .none
    }

    /// A container creates and closes its child models here, after the state change.
    open func stateDidChange(from _: State, to _: State) {}

    /// Cancels all work. The owner calls it when the screen goes away: `deinit` is not reliable on Android.
    open func close() {
        isClosed = true
        for entry in tasks.values {
            entry.task.cancel()
        }
        tasks = [:]
    }

    private func handle(_ event: Event) {
        guard !isClosed else { return }
        let old = state
        var next = old
        let effect = update(&next, event)
        if next != old {
            state = next
            stateDidChange(from: old, to: next)
            onChange?()
        }
        for operation in effect.operations {
            perform(operation)
        }
    }

    private func perform(_ operation: Effect<Message>.Operation) {
        switch operation {
        case let .cancel(id):
            tasks.removeValue(forKey: id)?.task.cancel()
        case let .run(id, work):
            serial += 1
            let current = serial
            let key = id ?? "effect-\(current)"
            tasks.removeValue(forKey: key)?.task.cancel()
            let task = Task { @MainActor [weak self] in
                await work { message in
                    // A task that was replaced must not deliver an old answer.
                    guard self?.tasks[key]?.serial == current else { return }
                    self?.receive(message)
                }
                if self?.tasks[key]?.serial == current {
                    self?.tasks[key] = nil
                }
            }
            tasks[key] = (current, task)
        }
    }
}
