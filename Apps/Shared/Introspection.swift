import BambuddyCore
import Foundation
import ReflexKit
import ReflexServer

/// Lets `reflex` read and drive a debug app: start the app with `REFLEX_PORT=9191`.
@MainActor
func startIntrospection(_ app: AppModel) {
    #if DEBUG
        guard let port = ProcessInfo.processInfo.environment["REFLEX_PORT"].flatMap(UInt16.init) else { return }
        let session = IntrospectionSession(app)
        do {
            try IntrospectionServer(endpoint: .tcp(port: port)) { await session.respond(toLine: $0) }.start()
        } catch {
            NSLog("The introspection did not start: \(error)")
        }
    #endif
}
