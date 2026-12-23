#if canImport(Security) && !os(Android)
    import BambuddyCore
    import Foundation
    import Security

    /// Keeps the session in the keychain of this device.
    public struct KeychainSessionStore: SessionStore {
        private let service: String

        public init(service: String = "session") {
            self.service = service
        }

        private var query: [CFString: Any] {
            [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "server"]
        }

        public func load() -> SavedSession? {
            var query = query
            query[kSecReturnData] = true
            var item: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else {
                return nil
            }
            return try? JSONDecoder().decode(SavedSession.self, from: data)
        }

        public func save(_ session: SavedSession?) {
            SecItemDelete(query as CFDictionary)
            guard let session, let data = try? JSONEncoder().encode(session) else { return }
            var item = query
            item[kSecValueData] = data
            item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
    }
#endif
