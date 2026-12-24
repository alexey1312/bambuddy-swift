import BambuddyCore
import LayerbayDesign
import LayerbayUI
import SwiftUI

@main
struct LayerbayApp: App {
    @State private var app: AppModel

    init() {
        let app = AppModel(services: AppServices(
            store: KeychainSessionStore(),
            preferences: KeychainPreferenceStore(),
            open: { url in
                #if os(macOS)
                    NSWorkspace.shared.open(url)
                #else
                    UIApplication.shared.open(url)
                #endif
            },
        ))
        _app = State(initialValue: app)
        #if os(iOS)
            WatchLink.shared.start(app)
        #endif
        startIntrospection(app)
        app.send(.start)
    }

    var body: some Scene {
        #if os(macOS)
            Window(Product.name, id: "main") {
                RootView(app).frame(minWidth: 860, minHeight: 560)
            }
            .defaultSize(width: 1180, height: 780)
        #else
            WindowGroup {
                RootView(app)
            }
        #endif
    }
}
