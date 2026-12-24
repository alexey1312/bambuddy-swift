#if canImport(Security) && !os(Android)
    import BambuddyCore
    import Foundation
    import Security

    /// Keeps the session in the keychain of this device.
    public struct KeychainSessionStore: SessionStore {
        private let service: String
        /// The share extension reads the same item. nil when the app has no signature with this group.
        private let group: String?

        public init(service: String = "session") {
            self.service = service
            group = Bundle.main.object(forInfoDictionaryKey: "SessionKeychainGroup") as? String
        }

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

        public func load() -> SavedSession? {
            for var query in queries {
                query[kSecReturnData] = true
                var item: CFTypeRef?
                if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data {
                    return try? JSONDecoder().decode(SavedSession.self, from: data)
                }
            }
            return nil
        }

        public func save(_ session: SavedSession?) {
            for query in queries {
                SecItemDelete(query as CFDictionary)
            }
            guard let session, let data = try? JSONEncoder().encode(session) else { return }
            for var item in queries {
                item[kSecValueData] = data
                item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                if SecItemAdd(item as CFDictionary, nil) == errSecSuccess {
                    return
                }
            }
        }
    }
#endif
