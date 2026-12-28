#if os(iOS)
    import ActivityKit
    import BackgroundTasks
    import BambuddyAPI
    import BambuddyCore
    import LayerbayUI
    import LayerbayWidget
    import UIKit
    import UserNotifications
    import WidgetKit

    /// Asks the system for the permission to show messages.
    struct SystemNotifier: PrintNotifier {
        func authorize() async -> Bool {
            await (try? UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        }

        func deviceToken() async -> String? {
            await PhoneToken.shared.value()
        }

        var isSandbox: Bool {
            #if DEBUG
                true
            #else
                false
            #endif
        }
    }

    /// The address of this phone at Apple. The system gives it to the delegate of the app.
    @MainActor
    final class PhoneToken {
        static let shared = PhoneToken()
        private var token: String?
        private var waiting: [CheckedContinuation<String?, Never>] = []

        func value() async -> String? {
            // The token can change, so ask the system at each start. It answers from its memory.
            if let token {
                return token
            }
            UIApplication.shared.registerForRemoteNotifications()
            return await withCheckedContinuation { continuation in
                waiting.append(continuation)
                guard waiting.count == 1 else { return }
                Task {
                    // Without a network, the system does not answer.
                    try? await Task.sleep(for: .seconds(15))
                    self.resolve(nil)
                }
            }
        }

        func resolve(_ data: Data?) {
            token = data?.hex ?? token
            for continuation in waiting {
                continuation.resume(returning: token)
            }
            waiting = []
        }
    }

    final class PhoneDelegate: NSObject, UIApplicationDelegate {
        func application(
            _: UIApplication, configurationForConnecting session: UISceneSession, options _: UIScene.ConnectionOptions,
        ) -> UISceneConfiguration {
            let scene = UISceneConfiguration(name: nil, sessionRole: session.role)
            scene.delegateClass = PhoneScene.self
            return scene
        }

        func application(_: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
            PhoneToken.shared.resolve(token)
        }

        func application(_: UIApplication, didFailToRegisterForRemoteNotificationsWithError _: any Error) {
            PhoneToken.shared.resolve(nil)
        }
    }

    private extension Data {
        var hex: String {
            map { String(format: "%02x", $0) }.joined()
        }
    }

    /// Shows the printers outside the app: activities, widgets and messages.
    @MainActor
    final class OutsideLink: NSObject {
        static let shared = OutsideLink()
        static let refreshTask = "dev.proteinunit.layerbay.refresh"
        private static let memoryKey = "printerMemory"
        private static let startedKey = "startedActivities"

        private weak var app: AppModel?
        private var services: AppServices?
        private var shown: [String: LivePrint] = [:]
        private var phases: [Int: String] = [:]
        private var startToken: String?
        private var sent: SentProfile?
        private var buttonLanguage: Language?

        /// The data that the push service has. The same data needs no second request.
        private struct SentProfile: Equatable {
            var printers: [Printer]
            var startToken: String?
            var language: Language
            var keys: PushKeys
            var quiet: QuietHours?
            var zone: String
        }

        func start(_ app: AppModel, services: AppServices) {
            self.app = app
            self.services = services
            app.onPrinters = { [weak self] in self?.show($0) }
            UNUserNotificationCenter.current().delegate = self
            NoticeCategory.register()
            followTokens()
        }

        /// The push service changes an activity with the tokens of this phone.
        ///
        /// These loops do not run on the main actor. ActivityKit takes a lock at the start of a loop and waits for its
        /// queue. A token that arrives at that moment holds the queue and waits for the lock.
        /// On the main actor, this stops the app.
        private func followTokens() {
            Task.detached { [weak self] in
                for await token in Activity<PrintAttributes>.pushToStartTokenUpdates {
                    await self?.setStartToken(token.hex)
                }
            }
            Task.detached { [weak self] in
                // An activity of the app and an activity of the push service both come here.
                for await activity in Activity<PrintAttributes>.activityUpdates {
                    let id = activity.id
                    Task.detached { await self?.followToken(id) }
                }
            }
        }

        private nonisolated func followToken(_ id: String) async {
            guard let activity = Activity<PrintAttributes>.activities.first(where: { $0.id == id }) else { return }
            let printer = activity.attributes.printerName
            for await token in activity.pushTokenUpdates {
                await instant?.setActivity(
                    printer: printer, token: token.hex, progress: activity.content.state.progress,
                )
            }
        }

        private func setStartToken(_ token: String) {
            startToken = token
            if let printers = sent?.printers {
                syncPush(printers)
            }
        }

        private var instant: InstantMessages? {
            services.flatMap(InstantMessages.init)
        }

        private func syncPush(_ printers: [Printer]) {
            guard let services, let keys = services.preferences.loadPush()?.keys else {
                sent = nil
                return
            }
            let profile = SentProfile(
                printers: printers, startToken: startToken, language: services.preferences.loadLanguage(), keys: keys,
                quiet: services.preferences.loadQuiet(), zone: TimeZone.current.identifier,
            )
            guard profile != sent else { return }
            sent = profile
            Task { await instant?.update(printers, startToken: startToken) }
        }

        // MARK: The app is open

        private func show(_ snapshots: [PrinterSnapshot]?) {
            let language = services?.preferences.loadLanguage()
            if language != buttonLanguage {
                buttonLanguage = language
                NoticeCategory.register()
            }
            showItems(snapshots)
            guard let snapshots else {
                endAll()
                WidgetCenter.shared.reloadAllTimelines()
                return
            }
            if services?.store.load()?.isDemo == false {
                syncPush(snapshots.map(\.printer).sorted { $0.id < $1.id })
            }
            // The user sees the change in the app, so there is no message.
            _ = remember(snapshots)
            Task { await updateActivities(snapshots, canStart: UIApplication.shared.applicationState == .active) }
            let new = Dictionary(uniqueKeysWithValues: snapshots.map {
                ($0.id, $0.status.phase.rawValue + ($0.status.jobName ?? ""))
            })
            if new != phases {
                phases = new
                WidgetCenter.shared.reloadAllTimelines()
            }
        }

        /// The menu of the icon and the search of the phone.
        private func showItems(_ snapshots: [PrinterSnapshot]?) {
            guard let services else { return }
            IconMenu.show(snapshots, services.preferences.loadLanguage())
            // A demo printer in the search helps nobody.
            let isReal = services.store.load()?.isDemo == false
            PhoneSearch.show(isReal ? snapshots : nil, services)
        }

        // MARK: The app is in the background

        func schedule() {
            let request = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
            request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
            try? BGTaskScheduler.shared.submit(request)
        }

        /// The system starts this from time to time.
        func refresh() async {
            schedule()
            guard let services, let session = services.store.load(), !session.isDemo,
                  case let .success(snapshots) = await PrinterReader.read(services),
                  // A person can sign out or open a different server during the request.
                  services.store.load() == session
            else { return }
            let events = remember(snapshots)
            showItems(snapshots)
            await updateActivities(snapshots, canStart: false)
            WidgetCenter.shared.reloadAllTimelines()
            // The push service already sent these messages.
            guard services.preferences.loadMessages(), services.preferences.loadPush() == nil else { return }
            // The system gives about 30 seconds. A slow camera must not hold the other messages.
            await withTaskGroup(of: Void.self) { group in
                for event in events {
                    group.addTask { await self.post(event) }
                }
            }
        }

        private func remember(_ snapshots: [PrinterSnapshot]) -> [PrintEvent] {
            let store = UserDefaults.standard
            var memory = store.data(forKey: Self.memoryKey)
                .flatMap { try? JSONDecoder().decode(PrinterMemory.self, from: $0) } ?? PrinterMemory()
            let old = memory
            let events = memory.update(snapshots)
            if memory != old {
                store.set(try? JSONEncoder().encode(memory), forKey: Self.memoryKey)
            }
            return events
        }

        private func post(_ event: PrintEvent) async {
            let content = UNMutableNotificationContent()
            content.title = event.title
            content.body = event.message
            if services?.preferences.loadQuiet()?.contains(Date()) == true {
                content.interruptionLevel = .passive
            } else {
                content.sound = .default
            }
            content.userInfo = ["printer": event.printerID]
            if let services {
                await content.add(PrintNotice.read(printer: event.printerID, services, patience: 10))
            }
            // A new message about the same printer replaces the old one.
            let request = UNNotificationRequest(
                identifier: "printer-\(event.printerID)",
                content: content,
                trigger: nil,
            )
            try? await UNUserNotificationCenter.current().add(request)
        }

        /// nil is a tap on the message. The system starts the app without a screen for a pause.
        private func answer(_ button: PrintNotice.Button?, printer: Int) async {
            guard let button else {
                app?.send(.openPrinter(printer))
                return
            }
            guard let command = button.command else {
                app?.send(.askStop(printer))
                return
            }
            guard let services, case let .failure(failure) = await PrinterRemote.perform(
                command, printer: printer, services,
            ) else { return }
            let content = UNMutableNotificationContent()
            content.title = button.failureTitle
            content.body = failure.message
            content.sound = .default
            content.userInfo = ["printer": printer]
            let request = UNNotificationRequest(identifier: "printer-\(printer)", content: content, trigger: nil)
            try? await UNUserNotificationCenter.current().add(request)
        }

        // MARK: Activities

        private func updateActivities(_ snapshots: [PrinterSnapshot], canStart: Bool) async {
            let now = Date()
            let prints = snapshots.compactMap { LivePrint($0, now: now) }
            let offline = Set(snapshots.filter { $0.status.phase == .offline || $0.status.phase == .unknown }.map(\.id))
            for activity in Activity<PrintAttributes>.activities where activity.activityState != .dismissed {
                let print = prints.first { $0.key == activity.attributes.key }
                if let print, print.isActive {
                    guard shown[print.key].map({ print.isNews(after: $0) }) ?? true else { continue }
                    shown[print.key] = print
                    await activity.update(content(print, now))
                } else if !offline.contains(activity.attributes.printerID), activity.activityState != .ended {
                    // A result stays for one hour. A stopped print has none.
                    await activity.end(
                        print.map { content($0, now) },
                        dismissalPolicy: print == nil
                            ? .immediate : .after(now.addingTimeInterval(3600)),
                    )
                }
            }
            let active = prints.filter(\.isActive)
            var started = Set(UserDefaults.standard.stringArray(forKey: Self.startedKey) ?? [])
            let old = started
            // An offline printer can still have its print.
            started = started.filter { key in
                active.contains { $0.key == key } || offline.contains { key.hasPrefix("\($0)/") }
            }
            if canStart, ActivityAuthorizationInfo().areActivitiesEnabled {
                let running = Set(Activity<PrintAttributes>.activities.map(\.attributes.key))
                // The push service can start an activity while the app is closed.
                started.formUnion(active.map(\.key).filter(running.contains))
                let hasPush = services?.preferences.loadPush() != nil
                for print in active where !started.contains(print.key) {
                    let attributes = PrintAttributes(
                        language: services?.preferences.loadLanguage() ?? .system, print: print,
                    )
                    // The system can refuse one more activity. Then the next read tries again.
                    guard (try? Activity.request(
                        attributes: attributes,
                        content: content(print, now),
                        pushType: hasPush ? .token : nil,
                    )) != nil
                    else { break }
                    started.insert(print.key)
                    shown[print.key] = print
                }
            }
            if started != old {
                UserDefaults.standard.set(Array(started), forKey: Self.startedKey)
            }
        }

        private func content(_ print: LivePrint, _ now: Date) -> ActivityContent<PrintAttributes.ContentState> {
            // After the end time, the activity says that its value is old.
            let stale = print.end?.addingTimeInterval(120) ?? now.addingTimeInterval(3600)
            return ActivityContent(state: .init(print: print, date: now), staleDate: stale)
        }

        private func endAll() {
            shown = [:]
            phases = [:]
            UserDefaults.standard.removeObject(forKey: Self.startedKey)
            UserDefaults.standard.removeObject(forKey: Self.memoryKey)
            // A button of an old message has only the number of a printer. The next server uses the same numbers.
            UNUserNotificationCenter.current().removeAllDeliveredNotifications()
            Task {
                for activity in Activity<PrintAttributes>.activities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }

    extension OutsideLink: UNUserNotificationCenterDelegate {
        /// Without this, the system hides each message while the app is open. The test message comes at that time.
        nonisolated func userNotificationCenter(
            _: UNUserNotificationCenter, willPresent _: UNNotification,
        ) async -> UNNotificationPresentationOptions {
            [.banner, .list, .sound]
        }

        nonisolated func userNotificationCenter(
            _: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        ) async {
            guard let id = response.notification.request.content.userInfo["printer"] as? Int else { return }
            await OutsideLink.shared.answer(PrintNotice.Button(rawValue: response.actionIdentifier), printer: id)
        }
    }
#endif
