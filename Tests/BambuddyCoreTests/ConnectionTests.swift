import BambuddyAPI
import BambuddyCore
import Foundation
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Connection")
    struct ConnectionTests {
        @Test("A server without authentication opens the printers")
        func openServer() async {
            let app = await Driver(signedIn: false)
            #expect(app.screen == "connection")
            app.perform("setAddress", text: "192.168.1.20:8000")
            app.perform("connect")
            await app.until("the printers are open") { app.screen == "printers" }
            #expect(app.store.load()?.address.text == "http://192.168.1.20:8000")
        }

        @Test("The name of a server stays after a change and after a sign-out, and the screen stays open")
        func serverName() async {
            let app = await Driver(signedIn: false)
            app.perform("setAddress", text: "192.168.1.20:8000")
            app.perform("setName", text: " Home ")
            app.perform("connect")
            await app.until("the printers are open") { app.app.main != nil }
            #expect(app.app.main?.state.serverName == "Home")
            #expect(app.app.main?.state.heading == "Home")
            let main = app.app.main
            main?.settings.send(.setName("Garage "))
            await app.until("the new name is visible") { app.app.main?.state.serverName == "Garage" }
            #expect(app.app.main === main)
            #expect(main?.state.heading == "Garage")
            #expect(main?.settings.state.name == "Garage ")
            #expect(app.store.load()?.name == "Garage")
            main?.settings.send(.setName(""))
            await app.until("the address is the title") {
                app.app.main?.state.serverName == "192.168.1.20:8000"
            }
            // A number is a bad title: the screen keeps the word "Printers".
            #expect(main?.state.heading == nil)
            main?.settings.send(.setName("Garage"))
            await app.until("the name is saved") { app.store.load()?.name == "Garage" }
            main?.settings.send(.signOut)
            main?.settings.send(.confirmSignOut)
            await app.until("the address step is open") { app.app.connection != nil }
            #expect(app.app.connection?.state.name == "Garage")
        }

        @Test("A text that is not an address sends no request")
        func badAddress() async {
            let app = await Driver(signedIn: false)
            app.perform("setAddress", text: "not an address")
            app.perform("connect")
            #expect(app.state["error"]?["kind"] == .string("address"))
            #expect(await app.server.log.isEmpty)
        }

        @Test("A password sign-in, and no password in the storage or in the node")
        func password() async throws {
            let app = await Driver(signedIn: false)
            await app.server.setAccess(.password(username: "maker", password: "test-value", code: nil))
            await toCredentials(app)
            app.perform("setUsername", text: "maker")
            app.perform("setPassword", text: "wrong")
            app.perform("signIn")
            await app.until("the error is visible") { app.state["error"]?["kind"] == .string("unauthorized") }
            #expect(app.state["username"] == .string("maker"))
            #expect(app.state["hasPassword"] == .bool(false))
            app.perform("setPassword", text: "test-value")
            #expect(!String(describing: app.state).contains("test-value"))
            app.perform("signIn")
            await app.until("the printers are loaded") { app.state["hasLoaded"] == .bool(true) }
            let stored = try String(decoding: JSONEncoder().encode(app.store.load()), as: UTF8.self)
            #expect(!stored.contains("test-value"))
            #expect(stored.contains("session-"))
        }

        @Test("The second factor: a wrong code permits a new attempt")
        func secondFactor() async {
            let app = await Driver(signedIn: false)
            await app.server.setAccess(.password(username: "maker", password: "test-value", code: "123456"))
            await toCredentials(app)
            app.perform("setUsername", text: "maker")
            app.perform("setPassword", text: "test-value")
            app.perform("signIn")
            await app.until("the code is necessary") { app.state["step"] == .string("code") }
            app.perform("setCode", text: "000000")
            app.perform("verifyCode")
            await app.until("the error is visible") { app.state["error"]?["kind"] == .string("unauthorized") }
            app.perform("setCode", text: "123 456")
            app.perform("verifyCode")
            await app.until("the printers are open") { app.screen == "printers" }
            let last = await app.requests("auth/2fa/verify").last
            #expect(last?.headers["Cookie"] == "2fa_challenge=challenge")
        }

        @Test("An incorrect API key is not stored; a correct key goes in the header")
        func apiKey() async {
            let app = await Driver(signedIn: false)
            await app.server.setAccess(.apiKey("bb_right"))
            await toCredentials(app)
            app.perform("selectMethod", .object(["method": .string("apiKey")]))
            app.perform("setKey", text: "bb_wrong")
            app.perform("signIn")
            await app
                .until("the error is visible") { app.state["error"] != .null && app.state["isBusy"] == .bool(false) }
            #expect(app.store.load() == nil)
            app.perform("setKey", text: " bb_right ")
            app.perform("signIn")
            await app.until("the printers are open") { app.screen == "printers" }
            #expect(app.store.load()?.credential == .apiKey("bb_right"))
        }

        @Test("The next start needs no sign-in; the sign-out keeps only the address")
        func signOut() async {
            let app = await Driver()
            app.perform("openSettings")
            #expect(app.screen == "settings")
            app.perform("signOut")
            #expect(app.state["asksSignOut"] == .bool(true))
            app.perform("cancelSignOut")
            app.perform("confirmSignOut")
            #expect(app.screen == "settings")
            app.perform("signOut")
            app.perform("confirmSignOut")
            await app.until("the connection screen is open") { app.screen == "connection" }
            #expect(app.state["address"] == .string("http://bambuddy.local:8000"))
            #expect(app.store.load()?.credential == nil)
        }

        @Test("The answer 401 ends the session; the answer 403 does not")
        func endedSession() async {
            let app = await Driver(signedIn: false)
            await app.server.setAccess(.password(username: "maker", password: "test-value", code: nil))
            await toCredentials(app)
            app.perform("setUsername", text: "maker")
            app.perform("setPassword", text: "test-value")
            app.perform("signIn")
            await app.until("the printers are loaded") { app.state["hasLoaded"] == .bool(true) }

            await app.server.fail("printers/1/print/pause", status: 403)
            app.perform("openPrinter", id: 1)
            app.perform("pause")
            await app.until("the error is visible") { app.state["error"]?["kind"] == .string("forbidden") }
            #expect(app.screen == "printer")

            await app.server.endSessions()
            app.app.main?.send(.refresh)
            await app.until("the session ended") { app.screen == "connection" }
            #expect(app.state["sessionEnded"] == .bool(true))
            #expect(app.store.load()?.credential == nil)
        }

        @Test("The end of a camera token does not end the session")
        func cameraToken() async throws {
            let app = await Driver(signedIn: false)
            await app.server.setAccess(.password(username: "maker", password: "test-value", code: nil))
            await toCredentials(app)
            app.perform("setUsername", text: "maker")
            app.perform("setPassword", text: "test-value")
            app.perform("signIn")
            await app.until("the printers are loaded") { app.state["hasLoaded"] == .bool(true) }
            let camera = try #require(app.app.main?.camera(for: 1))
            camera.send(.show(stream: true))
            await app.until("an image is visible") { camera.state.image != nil }
            let first = camera.state.imageDate
            await app.server.endCameraTokens()
            await app.clock.advance(3)
            await app.until("a new image is visible") { camera.state.imageDate != first }
            #expect(app.screen == "printers")
        }

        @Test("The demo sends no network request and starts again after a new start")
        func demo() async {
            let app = await Driver(signedIn: false, forbidsNetwork: true)
            app.perform("startDemo")
            await app.until("the printers are loaded") { app.state["hasLoaded"] == .bool(true) }
            #expect(app.state(of: "main")["isDemo"] == .bool(true))
            #expect(app.store.load()?.isDemo == true)
            for section in ["queue", "models", "history", "filament"] {
                app.open(section)
                await app.until("\(section) is loaded") { app.state["hasLoaded"] == .bool(true) }
            }
            app.openSite()
            await app.until("the imports are loaded") { app.app.main?.importer.state.hasLoadedRecent == true }
            app.perform("openSettings")
            app.perform("signOut")
            await app.until("the demo ended") { app.screen == "connection" }
            #expect(app.store.load() == nil)
        }

        @Test("All requests go to the host of the server")
        func oneHost() async {
            let app = await Driver()
            for section in ["queue", "models", "history", "filament"] {
                app.open(section)
                await app.until("\(section) is loaded") { app.state["hasLoaded"] == .bool(true) }
            }
            app.openSite()
            await app.until("the imports are loaded") { app.app.main?.importer.state.hasLoadedRecent == true }
            let hosts = await Set(app.server.log.map(\.host))
            #expect(hosts == ["bambuddy.local"])
        }

        private func toCredentials(_ app: Driver) async {
            app.perform("setAddress", text: "bambuddy.local:8000")
            app.perform("connect")
            await app.until("the server is found") { app.state["step"] == .string("credentials") }
        }
    }
}
