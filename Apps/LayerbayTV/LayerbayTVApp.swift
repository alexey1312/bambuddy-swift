import BambuddyCore
import LayerbayTV
import LayerbayUI
import SwiftUI

@main
struct LayerbayTVApp: App {
    @State private var app: AppModel

    init() {
        let app = AppModel(services: AppServices(store: KeychainSessionStore(), preferences: KeychainPreferenceStore()))
        _app = State(initialValue: app)
        startIntrospection(app)
        app.send(.start)
    }

    var body: some Scene {
        WindowGroup {
            TVRootView(app)
        }
    }
}
