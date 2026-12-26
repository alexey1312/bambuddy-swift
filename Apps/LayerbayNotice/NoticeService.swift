import BambuddyCore
import LayerbayUI
import UserNotifications

/// iOS starts this before it shows a message of the push service.
/// The picture goes from the server of the person to this phone, and to no other service.
final class NoticeService: UNNotificationServiceExtension {
    private let answer = Answer()

    override func didReceive(
        _ request: UNNotificationRequest, withContentHandler handler: @escaping (UNNotificationContent) -> Void,
    ) {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent,
              let printer = content.userInfo["printer"] as? Int
        else {
            handler(request.content)
            return
        }
        answer.start(content, handler)
        Task { [answer] in
            let services = AppServices(store: KeychainSessionStore(), preferences: KeychainPreferenceStore())
            let notice = await PrintNotice.read(printer: printer, services)
            await answer.finish(notice)
        }
    }

    /// The system does not wait any more. The text is more important than the picture.
    override func serviceExtensionTimeWillExpire() {
        answer.finishNow()
    }
}

/// The system permits only one answer for each message.
private final class Answer: @unchecked Sendable {
    private let lock = NSLock()
    private var content: UNMutableNotificationContent?
    private var handler: ((UNNotificationContent) -> Void)?

    func start(_ content: UNMutableNotificationContent, _ handler: @escaping (UNNotificationContent) -> Void) {
        lock.withLock {
            self.content = content
            self.handler = handler
        }
    }

    func finish(_ notice: PrintNotice?) async {
        end { $0.add(notice) }
    }

    func finishNow() {
        end { _ in }
    }

    private func end(_ change: (UNMutableNotificationContent) -> Void) {
        lock.withLock {
            guard let content, let handler else { return }
            self.content = nil
            self.handler = nil
            change(content)
            handler(content)
        }
    }
}
