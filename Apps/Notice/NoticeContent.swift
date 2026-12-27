#if os(iOS)
    import BambuddyCore
    import Foundation
    import LayerbayUI
    import UserNotifications

    // The app and the extension both compile this file. A message of the app and a message of Apple then look the same.

    extension UNMutableNotificationContent {
        /// Adds the picture and the buttons that the printer permits now. A nil notice leaves only the text.
        func add(_ notice: PrintNotice?) {
            guard let notice else { return }
            categoryIdentifier = NoticeCategory(notice.buttons)?.rawValue ?? ""
            guard let picture = notice.picture else { return }
            let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".jpg")
            // The system moves the file to its own folder.
            guard (try? picture.write(to: file)) != nil,
                  let attachment = try? UNNotificationAttachment(identifier: "camera", url: file)
            else { return }
            attachments = [attachment]
        }
    }

    /// iOS knows the buttons of a message only by the name of a category.
    enum NoticeCategory: String, CaseIterable {
        case running, paused

        init?(_ buttons: [PrintNotice.Button]) {
            guard let match = Self.allCases.first(where: { $0.buttons == buttons }) else { return nil }
            self = match
        }

        var buttons: [PrintNotice.Button] {
            switch self {
            case .running: [.pause, .stop]
            case .paused: [.resume, .stop]
            }
        }

        /// The titles have the language of the app, so call this again after a change.
        static func register() {
            UNUserNotificationCenter.current().setNotificationCategories(Set(allCases.map { category in
                UNNotificationCategory(
                    identifier: category.rawValue,
                    actions: category.buttons.map { button in
                        UNNotificationAction(
                            identifier: button.rawValue, title: button.word,
                            // A stop cannot be undone. The app opens and asks.
                            options: button == .stop ? [.destructive, .foreground] : [],
                        )
                    },
                    intentIdentifiers: [],
                )
            }))
        }
    }
#endif
