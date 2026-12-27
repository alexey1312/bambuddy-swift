// swiftformat:disable docComments
#if os(Android)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    import SkipFuse
    import SkipKeychain
    import SwiftUI

    /// The start of the Android app. `Android/app/src/main/kotlin/Main.kt` calls this file.
    @MainActor
    enum AndroidHost {
        static let services: AppServices = {
            var services = AppServices(
                store: AndroidSessionStore(), preferences: AndroidPreferenceStore(), notifier: AndroidNotifier(),
                open: open,
            )
            services.hasActivities = false
            if let library = AndroidTailnet() {
                AndroidProxy.prepare()
                let node = TailnetNode(library: library, folder: tailnetFolder)
                services.transport = TailnetTransport(node)
                services.tailnet = node
            }
            return services
        }()

        static let app: AppModel = {
            // An upload that the end of the app interrupted leaves its copy.
            UploadBody.removeAll()
            let app = AppModel(services: services)
            app.onPrinters = { AndroidMessages.show($0) }
            return app
        }()

        private static var tailnetFolder: URL {
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Tailnet")
        }

        /// Skip has only the async form of `open`.
        static func open(_ url: URL) {
            Task { await UIApplication.shared.open(url) }
        }
    }

    // SKIP @bridge
    public struct LayerbayUIRootView: View {
        // SKIP @bridge
        public init() {}

        public var body: some View {
            RootView(AndroidHost.app)
                .task { AndroidHost.app.send(.start) }
        }
    }

    // SKIP @bridge
    public final class LayerbayUIAppDelegate: Sendable {
        // SKIP @bridge
        public static let shared = LayerbayUIAppDelegate()

        private init() {}

        // SKIP @bridge
        public func onInit() {}
        // SKIP @bridge
        public func onLaunch() {}
        // SKIP @bridge
        public func onResume() {}
        // SKIP @bridge
        public func onPause() {}
        // SKIP @bridge
        public func onStop() {}
        // SKIP @bridge
        public func onDestroy() {}
        // SKIP @bridge
        public func onLowMemory() {}
        // A person shares a text with the app.
        // SKIP @bridge
        public func onShared(_ text: String) {
            Task { @MainActor in AndroidHost.app.send(.openShared(text)) }
        }

        // The user taps a message.
        // SKIP @bridge
        public func onOpenPrinter(_ id: Int) {
            Task { @MainActor in AndroidHost.app.send(.openPrinter(id)) }
        }

        // The button "Stop" of a message. The app asks before it stops the print.
        // SKIP @bridge
        public func onAskStop(_ id: Int) {
            Task { @MainActor in AndroidHost.app.send(.askStop(id)) }
        }

        // A button of a message. The answer has the text of a problem, or nothing.
        // SKIP @bridge
        public func onButton(_ button: String, _ printer: Int) async -> String {
            await AndroidMessages.press(button, printer: printer)
        }

        // The path of a new picture of the camera, or nothing.
        // SKIP @bridge
        public func onCamera(_ printer: Int) async -> String {
            await AndroidMessages.camera(printer)
        }

        // The texts of `Scan.kt`, one in each line.
        // SKIP @bridge
        public func scanWords() -> String {
            AndroidScan.words
        }

        // The camera read a code. The answer has the text of a problem, or nothing when the app shows the result.
        // SKIP @bridge
        public func onCode(_ text: String) -> String {
            AndroidScan.read(code: text)
        }

        // SKIP @bridge
        public func onTag(_ number: String) {
            Task { @MainActor in AndroidHost.app.main?.scan.send(.readTag(number)) }
        }

        // The person left the camera without a result.
        // SKIP @bridge
        public func onScanClosed() {
            Task { @MainActor in AndroidHost.app.main?.scan.send(.close) }
        }

        // The user leaves the app. The answer has the time of the next check.
        // SKIP @bridge
        public func onLeave() async -> String {
            await AndroidMessages.plan().text
        }

        // The system starts the app without a screen. A widget needs the printers also without messages.
        // SKIP @bridge
        public func onCheck(_ forWidget: Bool) async -> String {
            await AndroidMessages.check(forWidget: forWidget).text
        }
    }

    /// The encrypted storage of the app. Its key stays in the Android Keystore, and the backup rules exclude it.
    struct AndroidSessionStore: SessionStore {
        static let key = "session"

        func load() -> SavedSession? {
            guard let text = try? Keychain.shared.string(forKey: Self.key) else {
                return nil
            }
            return try? JSONDecoder().decode(SavedSession.self, from: Data(text.utf8))
        }

        func save(_ session: SavedSession?) {
            guard let session, let data = try? JSONEncoder().encode(session) else {
                try? Keychain.shared.removeValue(forKey: Self.key)
                return
            }
            try? Keychain.shared.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
        }

        func loadAccount() -> SavedAccount? {
            guard let text = try? Keychain.shared.string(forKey: "account") else { return nil }
            return try? JSONDecoder().decode(SavedAccount.self, from: Data(text.utf8))
        }

        func saveAccount(_ account: SavedAccount?) {
            guard let account, let data = try? JSONEncoder().encode(account) else {
                try? Keychain.shared.removeValue(forKey: "account")
                return
            }
            try? Keychain.shared.set(String(decoding: data, as: UTF8.self), forKey: "account")
        }

        func loadServers() -> [SavedServer] {
            guard let text = try? Keychain.shared.string(forKey: "servers") else { return [] }
            return (try? JSONDecoder().decode([SavedServer].self, from: Data(text.utf8))) ?? []
        }

        func saveServers(_ servers: [SavedServer]) {
            guard !servers.isEmpty, let data = try? JSONEncoder().encode(servers) else {
                try? Keychain.shared.removeValue(forKey: "servers")
                return
            }
            try? Keychain.shared.set(String(decoding: data, as: UTF8.self), forKey: "servers")
        }
    }

    struct AndroidPreferenceStore: PreferenceStore {
        static let key = "language"

        func loadLanguage() -> Language {
            (try? Keychain.shared.string(forKey: Self.key)).flatMap { Language(rawValue: $0) } ?? .system
        }

        func saveLanguage(_ language: Language) {
            try? Keychain.shared.set(language.rawValue, forKey: Self.key)
        }

        func loadTour() -> Bool {
            (try? Keychain.shared.string(forKey: "tour")) != nil
        }

        func saveTour() {
            try? Keychain.shared.set("seen", forKey: "tour")
        }

        func loadMessages() -> Bool {
            (try? Keychain.shared.string(forKey: "messages")) != nil
        }

        func saveMessages(_ isOn: Bool) {
            save(isOn ? true : nil, "messages")
        }

        func loadQuiet() -> QuietHours? {
            load("quiet")
        }

        func saveQuiet(_ quiet: QuietHours?) {
            save(quiet, "quiet")
        }

        func loadPrinterMemory() -> PrinterMemory {
            load("printers") ?? PrinterMemory()
        }

        func savePrinterMemory(_ memory: PrinterMemory) {
            save(memory, "printers")
        }

        private func load<Value: Decodable>(_ key: String) -> Value? {
            (try? Keychain.shared.string(forKey: key)).flatMap {
                try? JSONDecoder().decode(Value.self, from: Data($0.utf8))
            }
        }

        private func save(_ value: (some Encodable)?, _ key: String) {
            guard let value, let data = try? JSONEncoder().encode(value) else {
                try? Keychain.shared.removeValue(forKey: key)
                return
            }
            try? Keychain.shared.set(String(decoding: data, as: UTF8.self), forKey: key)
        }
    }

    /// The text size of the system. Skip does not give it to a view.
    @MainActor
    enum AndroidText {
        static var isLarge: Bool {
            let context = ProcessInfo.processInfo.dynamicAndroidContext()
            guard let resources: AnyDynamicObject = try? context.getResources(),
                  let configuration: AnyDynamicObject = try? resources.getConfiguration(),
                  let text: String = try? configuration.toString()
            else { return false }
            // The text of a configuration starts with the font scale: "{1.3 310mcc260mnc ...".
            let scale = Double(text.drop { $0 == "{" }.prefix { $0.isNumber || $0 == "." })
            return (scale ?? 1) >= 1.5
        }
    }
#endif
