import Foundation
import ReflexKit

extension UploadModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "upload",
            state: state,
            actions: [
                IntrospectionAction("selectFolder", "id", Int?.self) { self.send(.selectFolder($0)) },
                IntrospectionAction("startUpload") { self.send(.start) },
                IntrospectionAction("stopUpload") { self.send(.stop) },
                IntrospectionAction("openUploaded") { self.send(.openUploaded) },
                IntrospectionAction("openSame") { self.send(.openSame) },
                IntrospectionAction("closeUpload") { self.send(.close) },
            ],
        )
    }

    var choiceActions: [IntrospectionAction] {
        [
            IntrospectionAction("chooseFile") { self.send(.choose) },
            IntrospectionAction("cancelChoice") { self.send(.cancelChoice) },
        ]
    }

    /// The path goes in, but no node gives it back.
    var selectAction: IntrospectionAction {
        IntrospectionAction("selectFile", "path", String.self) {
            self.send(.select(PickedFile(url: URL(fileURLWithPath: $0))))
        }
    }
}
