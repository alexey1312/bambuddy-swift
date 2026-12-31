import Foundation
import ReflexKit

extension LibraryModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "library",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("openFolder", "id", Int.self) { self.send(.openFolder($0)) },
                IntrospectionAction("closeFolder") { self.send(.closeFolder) },
                IntrospectionAction("search", "text", String.self) { self.send(.search($0)) },
                IntrospectionAction("showMore") { self.send(.showMore) },
                IntrospectionAction("openFile", "id", Int.self) { self.send(.openFile($0)) },
                IntrospectionAction("closeFile") { self.send(.closeFile) },
                IntrospectionAction("slice") { self.send(.slice) },
                IntrospectionAction("requestQueue") { self.send(.requestQueue) },
                IntrospectionAction("openLayers") { self.send(.openLayers) },
                IntrospectionAction("requestRemoval") { self.send(.requestRemoval) },
                IntrospectionAction("sliceFile", "id", Int.self) { self.send(.sliceFile($0)) },
                IntrospectionAction("requestFileQueue", "id", Int.self) { self.send(.requestFileQueue($0)) },
                IntrospectionAction("requestFileRemoval", "id", Int.self) { self.send(.requestFileRemoval($0)) },
                IntrospectionAction("requestRename", "id", Int.self) { self.send(.requestRename($0)) },
                IntrospectionAction("setName", "text", String.self) { self.send(.setName($0)) },
                IntrospectionAction("confirmRename") { self.send(.confirmRename) },
                IntrospectionAction("cancelRename") { self.send(.cancelRename) },
                IntrospectionAction("dismissSent") { self.send(.dismissSent) },
                IntrospectionAction("confirmRemoval") { self.send(.confirmRemoval) },
                IntrospectionAction("cancelRemoval") { self.send(.cancelRemoval) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}
