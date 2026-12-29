/// The menu of the icon, the search of the phone and Siri open these places.
extension MainModel {
    /// Closes the panels that would hide a place. An open scanner can have a result, so the scanner itself keeps it.
    func uncover(for place: AppPlace? = nil) {
        if place != .scan, scan.state.isOpen {
            scan.send(.close)
        }
        if place != .sendFile, upload.state.isChoosing {
            upload.send(.cancelChoice)
        }
    }

    func open(_ state: inout MainState, _ place: AppPlace) {
        state.isSettingsOpen = place == .icon && settings.icon != nil
        uncover(for: place)
        switch place {
        case .icon: settings.icon?.send(.open)
        case .queue: state.section = .queue
        case .scan:
            state.section = .filament
            if !scan.state.isOpen {
                scan.send(.open)
            }
        case .sendFile, .model:
            state.section = .models
            state.modelsPage = .library
            importer.send(.close)
            if case let .model(id) = place {
                library.receive(.showFile(id, folder: nil))
            } else {
                upload.send(.choose)
            }
        }
    }
}
