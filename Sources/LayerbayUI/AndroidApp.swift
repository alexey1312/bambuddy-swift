// swiftformat:disable docComments
#if os(Android)
    import BambuddyCore
    import Foundation
    import SkipFuse
    import SwiftUI

    /// The start of the Android app. `Android/app/src/main/kotlin/Main.kt` calls this file.
    @MainActor
    enum AndroidHost {
        static let app = AppModel(services: AppServices(store: PreferencesSessionStore()))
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
    }

    /// The private storage of the app. Other apps cannot read it, and the backup rules exclude it.
    struct PreferencesSessionStore: SessionStore {
        static let key = "session"

        func load() -> SavedSession? {
            UserDefaults.standard.string(forKey: Self.key)
                .flatMap { try? JSONDecoder().decode(SavedSession.self, from: Data($0.utf8)) }
        }

        func save(_ session: SavedSession?) {
            guard let session, let data = try? JSONEncoder().encode(session) else {
                UserDefaults.standard.removeObject(forKey: Self.key)
                return
            }
            UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
        }
    }
#endif
