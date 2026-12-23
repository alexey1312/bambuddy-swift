/// Work that `update` asks for. The model runs it after the state change.
public struct Effect<Message: Sendable>: Sendable {
    public typealias Send = @MainActor @Sendable (Message) -> Void

    enum Operation: Sendable {
        case run(id: String?, work: @MainActor @Sendable (@escaping Send) async -> Void)
        case cancel(id: String)
    }

    let operations: [Operation]

    public static var none: Effect {
        Effect(operations: [])
    }

    /// Starts a task. A task with the same `id` that still runs is cancelled first.
    public static func run(
        id: String? = nil,
        _ work: @escaping @MainActor @Sendable (_ send: @escaping Send) async -> Void,
    ) -> Effect {
        Effect(operations: [.run(id: id, work: work)])
    }

    public static func cancel(_ id: String) -> Effect {
        Effect(operations: [.cancel(id: id)])
    }

    public static func merge(_ effects: Effect...) -> Effect {
        Effect(operations: effects.flatMap(\.operations))
    }
}
