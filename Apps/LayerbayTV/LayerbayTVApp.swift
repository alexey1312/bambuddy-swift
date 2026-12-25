import BambuddyCore
import LayerbayTV
import LayerbayUI
import SwiftUI

@main
struct LayerbayTVApp: App {
    @State private var app: AppModel

    init() {
        var services = AppServices(store: KeychainSessionStore(), preferences: KeychainPreferenceStore())
        services.pairingHost = LocalPairingHost()
        let app = AppModel(services: services)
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
