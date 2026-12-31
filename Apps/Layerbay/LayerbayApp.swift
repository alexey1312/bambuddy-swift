import BambuddyAPI
import BambuddyCore
import LayerbayDesign
import LayerbayUI
import SwiftUI

@main
struct LayerbayApp: App {
    @State private var app: AppModel
    #if os(macOS)
        @NSApplicationDelegateAdaptor private var delegate: MacDelegate
    #endif
    #if os(iOS)
        @Environment(\.scenePhase) private var phase
        @UIApplicationDelegateAdaptor private var delegate: PhoneDelegate
    #endif

    init() {
        var services = AppServices(
            store: KeychainSessionStore(),
            preferences: KeychainPreferenceStore(),
            open: { url in
                #if os(macOS)
                    NSWorkspace.shared.open(url)
                #else
                    UIApplication.shared.open(url)
                #endif
            },
        )
        services.hasRating = true
        #if os(macOS)
            services.hasMenuBar = true
        #endif
        services.lock = SystemLock()
        services.pairingSender = LocalPairingSender()
        #if DEBUG
            // A test build without the signature of the team cannot read the keychain: the system asks the user.
            if ProcessInfo.processInfo.environment["LAYERBAY_MEMORY"] != nil {
                services.store = MemorySessionStore()
                services.preferences = MemoryPreferenceStore()
            }
        #endif
        #if canImport(CTailscale)
            services.transport = TailnetTransport(.shared)
            services.tailnet = TailnetNode.shared
        #endif
        services.searchReader = ModelReader()
        #if os(iOS)
            services.notifier = SystemNotifier()
            services.icons = PhoneIcons()
            services.push = PushService.address.map { PushService(address: $0, transport: URLSessionTransport()) }
        #endif
        IntentHost.app.withLock { [services] in $0 = services }
        let app = AppModel(services: services)
        AppDoor.open(app)
        _app = State(initialValue: app)
        #if os(iOS)
            WatchLink.shared.start(app)
            OutsideLink.shared.start(app, services: services)
        #endif
        #if os(macOS)
            MacDelegate.hasMenuBar = { [weak app] in app?.state.hasMenuBar == true }
        #endif
        // An upload that the end of the app interrupted leaves its copy.
        UploadBody.removeAll()
        TimelapseFile.removeAll()
        GCodeFile.removeAll()
        startIntrospection(app)
        app.send(.start)
    }

    var body: some Scene {
        #if os(macOS)
            Window(Product.name, id: "main") {
                RootView(app).frame(minWidth: 860, minHeight: 560)
                    .environment(\.screenEntity, ScreenEntity.identifier)
            }
            .defaultSize(width: 1180, height: 780)
            MenuBarScene(app: app)
        #else
            WindowGroup {
                RootView(app)
                    .environment(\.screenEntity, ScreenEntity.identifier)
                    .onChange(of: phase) { _, phase in
                        if phase == .background {
                            OutsideLink.shared.schedule()
                        }
                    }
            }
            .backgroundTask(.appRefresh(OutsideLink.refreshTask)) {
                await OutsideLink.shared.refresh()
            }
        #endif
    }
}
