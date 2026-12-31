import ReflexKit

/// The slices that ended after their card closed.
extension MainModel {
    func changeSlices(_ state: inout MainState, _ event: Event) -> Effect<MainMessage> {
        switch event {
        case let .action(.dismissSlice(id)): state.slices.removeAll { $0.id == id }
        case let .action(.showSlice(id)):
            guard let file = state.slices.first(where: { $0.id == id })?.sliced else { return .none }
            state.slices.removeAll { $0.id == id }
            return .run { [weak self] _ in self?.showFile(file.id) }
        case let .message(.sliced(result)):
            state.slices.removeAll { $0.id == result.id }
            state.slices.append(result)
        default: break
        }
        return .none
    }

    func showFile(_ id: Int) {
        send(.selectModelsPage(.library))
        send(.selectSection(.models))
        library.receive(.showFile(id, folder: nil))
    }
}
