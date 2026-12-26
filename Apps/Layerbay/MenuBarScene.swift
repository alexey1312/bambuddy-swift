#if os(macOS)
    import AppKit
    import BambuddyCore
    import LayerbayUI
    import SwiftUI

    /// The printers in the menu bar. A person switches this on in the settings.
    struct MenuBarScene: Scene {
        let app: AppModel
        @Environment(\.openWindow) private var openWindow

        private var isInserted: Bool {
            Store.of(app).state.hasMenuBar
        }

        var body: some Scene {
            MenuBarExtra(isInserted: Binding(
                get: { isInserted },
                // A person can also pull the item out of the menu bar.
                set: { if $0 != isInserted { app.main?.settings.send(.setMenuBar($0)) } },
            )) {
                MenuBarPanel(app) {
                    openWindow(id: "main")
                    NSApplication.shared.activate()
                }
            } label: {
                MenuBarLabel(app).modifier(Awake(app: app))
            }
            .menuBarExtraStyle(.window)
        }
    }

    /// macOS slows an app without a window down. The number in the menu bar must stay correct while a print runs.
    private struct Awake: ViewModifier {
        let app: AppModel
        @State private var activity: (any NSObjectProtocol)?

        private var isPrinting: Bool {
            guard let main = app.main else { return false }
            return Store.of(main.menuBar).state.printers.contains(where: \.status.phase.hasPrint)
        }

        func body(content: Content) -> some View {
            content.onChange(of: isPrinting, initial: true) { _, isPrinting in
                if let activity {
                    ProcessInfo.processInfo.endActivity(activity)
                }
                activity = isPrinting ? ProcessInfo.processInfo.beginActivity(
                    options: .userInitiatedAllowingIdleSystemSleep, reason: "A print runs",
                ) : nil
            }
        }
    }

    final class MacDelegate: NSObject, NSApplicationDelegate {
        /// The scene decides: with the item in the menu bar, the app needs no window.
        @MainActor static var hasMenuBar: () -> Bool = { false }

        func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
            !Self.hasMenuBar()
        }
    }
#endif
