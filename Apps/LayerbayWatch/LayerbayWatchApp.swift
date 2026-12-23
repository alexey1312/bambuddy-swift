import BambuddyCore
import LayerbayUI
import LayerbayWatch
import SwiftUI

@main
struct LayerbayWatchApp: App {
    @State private var app: AppModel

    init() {
        let app = AppModel(services: AppServices(store: KeychainSessionStore()))
        _app = State(initialValue: app)
        WatchLink.shared.start(app)
        startIntrospection(app)
        app.send(.start)
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView(app)
        }
    }
}
