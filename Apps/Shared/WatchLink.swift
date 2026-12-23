#if os(iOS) || os(watchOS)
    import BambuddyCore
    import Foundation
    import WatchConnectivity

    /// Sends the session of the iPhone to the watch. The two apps of one user exchange it directly.
    /// WatchConnectivity calls the delegate on its own queue. All stored values are on the main actor.
    final class WatchLink: NSObject, WCSessionDelegate, @unchecked Sendable {
        @MainActor static let shared = WatchLink()
        private static let key = "session"

        @MainActor private weak var app: AppModel?
        #if os(iOS)
            @MainActor private var latest: SavedSession?
        #endif

        @MainActor
        func start(_ app: AppModel) {
            guard WCSession.isSupported() else { return }
            self.app = app
            #if os(iOS)
                app.onSession = { [weak self] session in
                    self?.latest = session
                    self?.sendLatest()
                }
            #endif
            WCSession.default.delegate = self
            WCSession.default.activate()
        }

        #if os(iOS)
            @MainActor
            private func sendLatest() {
                let session = WCSession.default
                guard session.activationState == .activated, session.isWatchAppInstalled,
                      let latest, !latest.isDemo, let data = try? JSONEncoder().encode(latest)
                else { return }
                try? session.updateApplicationContext([Self.key: data])
            }

            func session(_: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: (any Error)?) {
                Task { @MainActor in self.sendLatest() }
            }

            func sessionWatchStateDidChange(_: WCSession) {
                Task { @MainActor in self.sendLatest() }
            }

            func sessionDidBecomeInactive(_: WCSession) {}

            func sessionDidDeactivate(_ session: WCSession) {
                session.activate()
            }
        #else
            func session(
                _ session: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: (any Error)?,
            ) {
                adopt(session.receivedApplicationContext)
            }

            func session(_: WCSession, didReceiveApplicationContext context: [String: Any]) {
                adopt(context)
            }

            private func adopt(_ context: [String: Any]) {
                guard let data = context[Self.key] as? Data,
                      let session = try? JSONDecoder().decode(SavedSession.self, from: data)
                else { return }
                Task { @MainActor in self.app?.send(.adopt(session)) }
            }
        #endif
    }
#endif
