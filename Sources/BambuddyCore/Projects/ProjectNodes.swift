import BambuddyAPI
import ReflexKit

struct PartStep: Decodable, Sendable {
    let id: Int
    let by: Int
}

extension ProjectsModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "projects",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("showAll", "isOn", Bool.self) { self.send(.showAll($0)) },
                IntrospectionAction("openProject", "id", Int.self) { self.send(.open($0)) },
                IntrospectionAction("closeProject") { self.send(.close) },
                IntrospectionAction("newProject") { self.send(.newProject) },
                IntrospectionAction("editProject") { self.send(.editProject) },
                IntrospectionAction("setStatus", "status", Project.Status.self) { self.send(.setStatus($0)) },
                IntrospectionAction("showMorePrints") { self.send(.showMorePrints) },
                IntrospectionAction("openPrint", "id", Int.self) { self.send(.openPrint($0)) },
                IntrospectionAction("openQueue") { self.send(.openQueue) },
                IntrospectionAction("showAllEvents") { self.send(.showAllEvents) },
                IntrospectionAction("changePart", "step", PartStep.self) { self.send(.changePart($0.id, by: $0.by)) },
                IntrospectionAction("completePart", "id", Int.self) { self.send(.completePart($0)) },
                IntrospectionAction("addPart") { self.send(.addPart) },
                IntrospectionAction("editPart", "id", Int.self) { self.send(.editPart($0)) },
                IntrospectionAction("changePartForm", "draft", PartDraft.self) { self.send(.changePartForm($0)) },
                IntrospectionAction("savePart") { self.send(.savePart) },
                IntrospectionAction("closePart") { self.send(.closePart) },
                IntrospectionAction("requestDeletePart") { self.send(.requestDeletePart) },
                IntrospectionAction("confirmDeletePart") { self.send(.confirmDeletePart) },
                IntrospectionAction("cancelDeletePart") { self.send(.cancelDeletePart) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}

extension ProjectFormModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "projectForm",
            state: state,
            actions: [
                IntrospectionAction("editDraft", "draft", ProjectDraft.self) { self.send(.edit($0)) },
                IntrospectionAction("saveProject") { self.send(.save) },
                IntrospectionAction("requestDelete") { self.send(.requestDelete) },
                IntrospectionAction("confirmDelete") { self.send(.confirmDelete) },
                IntrospectionAction("cancelDelete") { self.send(.cancelDelete) },
                IntrospectionAction("archiveProject") { self.send(.archive) },
                IntrospectionAction("closeForm") { self.send(.closeForm) },
                IntrospectionAction("discardChanges") { self.send(.discardChanges) },
                IntrospectionAction("keepChanges") { self.send(.keepChanges) },
            ],
        )
    }
}

extension PrintProjectModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "printProject",
            state: state,
            actions: [
                IntrospectionAction("selectProject", "id", Int.self) { self.send(.select($0)) },
                IntrospectionAction("confirmMove") { self.send(.confirmMove) },
                IntrospectionAction("cancelMove") { self.send(.cancelMove) },
                IntrospectionAction("removeFromProject") { self.send(.removeFromProject) },
                IntrospectionAction("closeProjectChoice") { self.send(.close) },
            ],
        )
    }

    /// The queue lends this action.
    func chooseQueuedAction(_ queue: QueueModel) -> IntrospectionAction {
        IntrospectionAction("chooseProjectForItem", "id", Int.self) { id in
            if let item = queue.state.items.first(where: { $0.id == id }) {
                self.send(.chooseQueued(item))
            }
        }
    }

    /// The history lends this action for its opened print.
    func chooseAction(_ archive: ArchiveModel) -> IntrospectionAction {
        IntrospectionAction("chooseProject") {
            if let print = archive.state.openedPrint {
                self.send(.choose(print))
            }
        }
    }
}
