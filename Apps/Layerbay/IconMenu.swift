#if os(iOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayUI
    import UIKit

    /// The menu that a long press on the icon shows. Each item only opens a screen.
    @MainActor
    enum IconMenu {
        private static let printerKey = "printer"
        private static var shown: [IconMenuItem]?
        private static var language: Language?

        /// nil after a sign-out: the menu then has only the items of the system.
        static func show(_ printers: [PrinterSnapshot]?, _ selected: Language) {
            let items = printers.map { IconMenuItem.items($0, hasIcons: true) } ?? []
            // The printers change each second, and the menu does not.
            guard items != shown || selected != language else { return }
            shown = items
            language = selected
            Speech.use(selected)
            let shortcuts = items.map { item in
                UIApplicationShortcutItem(
                    type: item.kind.rawValue, localizedTitle: item.title, localizedSubtitle: item.job,
                    icon: UIApplicationShortcutIcon(systemImageName: item.symbol),
                    userInfo: item.printer.map { [printerKey: $0 as NSNumber] },
                )
            }
            // A start without a sign-in comes here before the system makes the application, and the menu would stay.
            Task { UIApplication.shared.shortcutItems = shortcuts }
        }

        static func open(_ shortcut: UIApplicationShortcutItem) -> Bool {
            guard let kind = IconMenuItem.Kind(rawValue: shortcut.type) else { return false }
            let printer = (shortcut.userInfo?[printerKey] as? NSNumber)?.intValue
            guard let action = IconMenuItem(kind: kind, printer: printer).action else { return false }
            AppDoor.send(action)
            return true
        }
    }

    /// The system gives the selected item to the scene: at the start of the app, or while the app runs.
    final class PhoneScene: NSObject, UIWindowSceneDelegate {
        func scene(_: UIScene, willConnectTo _: UISceneSession, options: UIScene.ConnectionOptions) {
            if let item = options.shortcutItem {
                _ = IconMenu.open(item)
            }
        }

        func windowScene(
            _: UIWindowScene, performActionFor item: UIApplicationShortcutItem,
        ) async -> Bool {
            IconMenu.open(item)
        }
    }
#endif
