#if os(Android)
    import BambuddyCore
    import Foundation
    import SkipFuse
    import SwiftUI

    /// Asks Android for the permission to show messages.
    struct AndroidNotifier: PrintNotifier {
        func authorize() async -> Bool {
            let center = UNUserNotificationCenter.current()
            guard await (try? center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
            // Before Android 13 there is no question, but the user can switch the messages off in the settings.
            return await isEnabled()
        }

        /// A call of Java through a dynamic object stops the app on a thread of Swift. The main thread permits it.
        @MainActor
        private func isEnabled() -> Bool {
            let context = ProcessInfo.processInfo.dynamicAndroidContext()
            guard let manager: AnyDynamicObject = try? context.getSystemService("notification"),
                  let isEnabled: Bool = try? manager.areNotificationsEnabled()
            else { return true }
            return isEnabled
        }

        func deviceToken() async -> String? {
            nil
        }

        var isSandbox: Bool {
            false
        }
    }

    /// What `Messages.kt` shows and when it asks again.
    struct MessagePlan: Encodable {
        struct Message: Encodable {
            var printer: Int
            var title: String
            var text: String
        }

        /// false stops all checks.
        var isOn = false
        var isQuiet = false
        /// The name of the group in the settings of Android.
        var channel = ""
        var messages: [Message] = []
        /// Seconds since 1970. 0 when no print has an end.
        var next = 0.0

        var text: String {
            (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        }
    }

    @MainActor
    enum AndroidMessages {
        private static var last: [PrinterSnapshot] = []

        /// The app is open, so the user sees each change.
        static func show(_ snapshots: [PrinterSnapshot]?) {
            last = snapshots ?? []
            if let snapshots {
                BackgroundCheck.remember(snapshots, AndroidHost.services.preferences)
            } else {
                // The next server has different printers.
                AndroidHost.services.preferences.savePrinterMemory(PrinterMemory())
            }
        }

        static func plan() -> MessagePlan {
            let services = AndroidHost.services
            guard services.preferences.loadMessages(), let session = services.store.load(), !session.isDemo else {
                return MessagePlan()
            }
            return MessagePlan(
                isOn: true, next: BackgroundCheck.next(last, now: Date())?.timeIntervalSince1970 ?? 0,
            )
        }

        static func check() async -> MessagePlan {
            let services = AndroidHost.services
            guard let answer = await BackgroundCheck.run(services) else { return MessagePlan() }
            Texts.select(services.preferences.loadLanguage())
            return MessagePlan(
                isOn: true, isQuiet: answer.isQuiet,
                channel: answer.isQuiet ? L("Quiet hours") : L("Messages about prints"),
                messages: answer.events.map { .init(printer: $0.printerID, title: $0.title, text: $0.message) },
                next: answer.next?.timeIntervalSince1970 ?? 0,
            )
        }
    }
#endif
