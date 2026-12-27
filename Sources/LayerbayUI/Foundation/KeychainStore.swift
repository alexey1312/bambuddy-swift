#if canImport(Security) && !os(Android)
    import BambuddyCore
    import Foundation
    import Security

    /// One item in the keychain of this device.
    struct KeychainItem: Sendable {
        let service: String
        /// The share extension reads the same item. nil when the app has no signature with this group.
        let group = Bundle.main.object(forInfoDictionaryKey: "SessionKeychainGroup") as? String

        /// The shared item first, then the item of this app alone.
        private var queries: [[CFString: Any]] {
            let own: [CFString: Any] = [
                kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "server",
            ]
            guard let group else { return [own] }
            var shared = own
            shared[kSecAttrAccessGroup] = group
            shared[kSecUseDataProtectionKeychain] = true
            return [shared, own]
        }

        func load<Value: Decodable>(_: Value.Type) -> Value? {
            for var query in queries {
                query[kSecReturnData] = true
                var item: CFTypeRef?
                if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data {
                    return try? JSONDecoder().decode(Value.self, from: data)
                }
            }
            return nil
        }

        func save(_ value: (some Encodable)?) {
            for query in queries {
                SecItemDelete(query as CFDictionary)
            }
            guard let value, let data = try? JSONEncoder().encode(value) else { return }
            for var item in queries {
                item[kSecValueData] = data
                item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                if SecItemAdd(item as CFDictionary, nil) == errSecSuccess {
                    return
                }
            }
        }
    }

    /// Keeps the session in the keychain of this device.
    public struct KeychainSessionStore: SessionStore {
        private let item: KeychainItem
        private let account: KeychainItem
        private let servers: KeychainItem

        public init(service: String = "session") {
            item = KeychainItem(service: service)
            account = KeychainItem(service: service + "-account")
            servers = KeychainItem(service: service + "-servers")
        }

        public func load() -> SavedSession? {
            item.load(SavedSession.self)
        }

        public func save(_ session: SavedSession?) {
            item.save(session)
        }

        public func loadAccount() -> SavedAccount? {
            account.load(SavedAccount.self)
        }

        public func saveAccount(_ account: SavedAccount?) {
            self.account.save(account)
        }

        public func loadServers() -> [SavedServer] {
            servers.load([SavedServer].self) ?? []
        }

        public func saveServers(_ servers: [SavedServer]) {
            self.servers.save(servers.isEmpty ? nil : servers)
        }
    }

    /// Keeps the language next to the session, so the share extension uses it too.
    public struct KeychainPreferenceStore: PreferenceStore {
        private let item = KeychainItem(service: "language")

        public init() {}

        public func loadLanguage() -> Language {
            item.load([Language].self)?.first ?? .system
        }

        public func saveLanguage(_ language: Language) {
            item.save(language == .system ? nil : [language])
        }

        private let messages = KeychainItem(service: "messages")

        public func loadMessages() -> Bool {
            messages.load([Bool].self)?.first ?? false
        }

        public func saveMessages(_ isOn: Bool) {
            messages.save(isOn ? [true] : nil)
        }

        private let tour = KeychainItem(service: "tour")

        public func loadTour() -> Bool {
            tour.load([Bool].self)?.first ?? false
        }

        public func saveTour() {
            tour.save([true])
        }

        private let rating = KeychainItem(service: "rating")

        public func loadRating() -> RatingMemory {
            rating.load(RatingMemory.self) ?? RatingMemory()
        }

        public func saveRating(_ memory: RatingMemory) {
            rating.save(memory)
        }

        private let quiet = KeychainItem(service: "quiet")

        public func loadQuiet() -> QuietHours? {
            quiet.load(QuietHours.self)
        }

        public func saveQuiet(_ hours: QuietHours?) {
            quiet.save(hours)
        }

        private let menuBar = KeychainItem(service: "menu-bar")

        public func loadMenuBar() -> Bool {
            menuBar.load([Bool].self)?.first ?? false
        }

        public func saveMenuBar(_ isOn: Bool) {
            menuBar.save(isOn ? [true] : nil)
        }

        private let push = KeychainItem(service: "push")

        public func loadPush() -> PushRegistration? {
            push.load(PushRegistration.self)
        }

        public func savePush(_ registration: PushRegistration?) {
            push.save(registration)
        }
    }
#endif
