import BambuddyCore

/// The way into the running app for the menu of the icon and for the actions of Siri.
@MainActor
enum AppDoor {
    private weak static var app: AppModel?

    static func open(_ app: AppModel) {
        self.app = app
    }

    static func send(_ action: AppAction) {
        app?.send(action)
    }
}
