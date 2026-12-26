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

    /// What `Messages.kt`, `Progress.kt` and `PrintersWidget.kt` show, and when they ask again.
    struct MessagePlan: Encodable {
        struct Message: Encodable {
            var printer: Int
            var title: String
            var text: String
        }

        /// `Messages.kt` gives the name back after a tap.
        struct Button: Encodable {
            var name: String
            var title: String
        }

        /// A printer in the widget. One with a print also has a notification.
        struct Place: Encodable {
            var printer: Int
            var name: String
            /// The state or the time of the end.
            var text: String
            /// The name of the print. Empty without a print.
            var job = ""
            /// The closed notification shows only its title, so the title has the printer and its problem.
            var noticeTitle = ""
            var noticeText = ""
            /// From 0 to 100. -1 without a print.
            var progress = -1
            var isActive = false
            /// true without a pause.
            var isPrinting = false
            var needsUser = false
            /// Seconds since 1970. 0 without an end.
            var end = 0.0
            var color: String?
            /// The picture of the print, as a file of the cache.
            var cover: String?
            /// The buttons of each message about this printer.
            var buttons: [Button] = []
        }

        /// false stops all checks for messages.
        var isOn = false
        var isQuiet = false
        /// The names of the groups in the settings of Android.
        var channel = ""
        var progressChannel = ""
        var messages: [Message] = []
        /// Seconds since 1970. 0 when no print has an end.
        var next = 0.0
        /// nil when the server did not answer.
        var printers: [Place]?
        /// The widget shows this text when it has no printers.
        var note: String?
        /// The widget shows this in place of the end when the answer is old.
        var time = ""
        /// Seconds since 1970.
        var readAt = 0.0

        var text: String {
            (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        }
    }

    @MainActor
    enum AndroidMessages {
        private static var last: [PrinterSnapshot] = []
        /// The prints without a picture, and the time of the last question. The server can also be silent.
        private static var withoutCover: [String: Date] = [:]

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

        static func plan() async -> MessagePlan {
            let services = AndroidHost.services
            guard let session = services.store.load(), !session.isDemo else { return empty() }
            return await plan(BackgroundCheck.Answer(
                next: BackgroundCheck.next(last, now: Date()),
                printers: last.isEmpty ? nil : last.sorted(by: PrinterSnapshot.comesBefore),
            ), loadsCovers: false)
        }

        static func check(forWidget: Bool) async -> MessagePlan {
            let services = AndroidHost.services
            guard let session = services.store.load(), !session.isDemo else { return empty() }
            guard let answer = await BackgroundCheck.run(services, forWidget: forWidget) else { return MessagePlan() }
            return await plan(answer, loadsCovers: true)
        }

        /// The app has no server of the person.
        private static func empty() -> MessagePlan {
            Texts.select(AndroidHost.services.preferences.loadLanguage())
            return MessagePlan(note: L("Open Layerbay and connect to your server first."))
        }

        /// Android gives an app some seconds after the person leaves it. There is no time for a picture then.
        private static func plan(_ answer: BackgroundCheck.Answer, loadsCovers: Bool) async -> MessagePlan {
            let services = AndroidHost.services
            let isOn = services.preferences.loadMessages()
            Texts.select(services.preferences.loadLanguage())
            var plan = MessagePlan(
                isOn: isOn, isQuiet: answer.isQuiet,
                channel: answer.isQuiet ? L("Quiet hours") : L("Messages about prints"),
                progressChannel: L("Progress of a print"),
                messages: answer.events.map { .init(printer: $0.printerID, title: $0.title, text: $0.message) },
                next: answer.next?.timeIntervalSince1970 ?? 0,
            )
            guard let printers = answer.printers else {
                plan.note = L("The server does not answer.")
                return plan
            }
            var places: [MessagePlan.Place] = []
            for snapshot in printers {
                await places.append(place(snapshot, loadsCover: loadsCovers))
            }
            plan.printers = places
            plan.note = places.isEmpty ? L("No printers") : nil
            plan.time = L("It was at %1", Words.time(Date()))
            plan.readAt = Date().timeIntervalSince1970
            return plan
        }

        private static func place(_ snapshot: PrinterSnapshot, loadsCover: Bool) async -> MessagePlan.Place {
            let status = snapshot.status
            let text = status.endText() ?? status.word
            let buttons = PrintNotice.buttons(for: status).map { MessagePlan.Button(name: $0.rawValue, title: $0.word) }
            guard let print = LivePrint(snapshot, now: Date()) else {
                return .init(
                    printer: snapshot.id, name: snapshot.printer.name, text: text, needsUser: status.needsUser,
                )
            }
            let isPrinting = print.phase == .printing
            let percent = "\(print.progress)%"
            let problem = status.mainProblem?.message
            return await .init(
                printer: snapshot.id, name: print.printerName, text: text, job: print.job,
                noticeTitle: Words.list(print.printerName, problem ?? (isPrinting ? percent : text)),
                noticeText: Words.list(problem == nil && !isPrinting ? percent : text, print.job),
                progress: print.progress, isActive: print.isActive, isPrinting: isPrinting,
                needsUser: status.needsUser,
                end: print.end?.timeIntervalSince1970 ?? 0, color: print.color,
                cover: cover(print, loads: loadsCover), buttons: buttons,
            )
        }

        /// The empty text says that the printer did the command.
        static func press(_ name: String, printer: Int) async -> String {
            let services = AndroidHost.services
            Texts.select(services.preferences.loadLanguage())
            guard let button = PrintNotice.Button(rawValue: name), let command = button.command else { return "" }
            switch await PrinterRemote.perform(command, printer: printer, services) {
            case .success: return ""
            case let .failure(failure): return button.failureTitle + "\n" + failure.message
            }
        }

        /// Only the last picture of each printer stays on the phone.
        static func camera(_ printer: Int) async -> String {
            guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
                  let picture = await PrintNotice.picture(of: printer, AndroidHost.services)
            else { return "" }
            let file = caches.appendingPathComponent("camera-\(printer).jpg")
            return (try? picture.write(to: file)) == nil ? "" : file.path
        }

        /// One file for each printer. Its name has the print, so a new print gets a new picture.
        private static func cover(_ print: LivePrint, loads: Bool) async -> String? {
            let files = FileManager.default
            guard let caches = files.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
            let folder = caches.appendingPathComponent("covers")
            let own = "\(print.printerID)-"
            // A hash of Swift has a new value after each start.
            let number = print.key.utf8.reduce(5381) { ($0 &* 33) &+ Int($1) }
            let file = folder.appendingPathComponent(own + String(UInt(bitPattern: number)))
            if files.fileExists(atPath: file.path) {
                return file.path
            }
            guard loads else { return nil }
            if let asked = withoutCover[print.key], Date().timeIntervalSince(asked) < 600 {
                return nil
            }
            guard let data = await PrinterReader.cover(of: print.printerID, AndroidHost.services) else {
                withoutCover[print.key] = Date()
                return nil
            }
            try? files.createDirectory(at: folder, withIntermediateDirectories: true)
            for old in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where old.hasPrefix(own) {
                try? files.removeItem(at: folder.appendingPathComponent(old))
            }
            guard (try? data.write(to: file)) != nil else { return nil }
            return file.path
        }
    }
#endif
