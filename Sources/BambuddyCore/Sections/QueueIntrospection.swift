import BambuddyAPI
import Foundation
import ReflexKit

extension QueueModel: IntrospectionProviding {
    private struct Move: Decodable {
        let id, to: Int
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "queue",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("requestStart", "id", Int.self) { self.send(.requestStart($0)) },
                IntrospectionAction("confirmStart") { self.send(.confirmStart) },
                IntrospectionAction("cancelStart") { self.send(.cancelStart) },
                IntrospectionAction("move", "item", Move.self) { self.send(.move(id: $0.id, to: $0.to)) },
                IntrospectionAction("requestRemoval", "id", Int.self) { self.send(.requestRemoval($0)) },
                IntrospectionAction("confirmRemoval") { self.send(.confirmRemoval) },
                IntrospectionAction("cancelRemoval") { self.send(.cancelRemoval) },
                IntrospectionAction("requestTask", "task", TodoTask.self) { self.send(.requestTask($0)) },
                IntrospectionAction("confirmTask") { self.send(.confirmTask) },
                IntrospectionAction("cancelTask") { self.send(.cancelTask) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}
