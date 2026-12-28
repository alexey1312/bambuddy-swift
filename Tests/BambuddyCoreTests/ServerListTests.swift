import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Several servers")
    struct ServerListTests {
        private let work = "work.local:8000"

        private func signIn(_ app: Driver, _ address: String) async {
            app.perform("addServer")
            await app.until("the connection screen is open") { app.screen == "connection" }
            app.perform("setAddress", text: address)
            app.perform("connect")
            await app.until("the server is open") { app.app.main?.state.address.contains(address) == true }
        }

        private func isOpen(_ app: Driver, _ address: String) -> Bool {
            app.app.main?.state.address.contains(address) == true
        }

        @Test("A server from an earlier version is in the list")
        func migration() async {
            let app = await Driver()
            #expect(app.app.state.servers.map(\.hasSession) == [true])
            #expect(app.app.main?.state.hasServerMenu == false)
            #expect(app.store.loadServers().count == 1)
        }

        @Test("A second server opens after its sign-in, and the first one needs no new sign-in")
        func add() async throws {
            let app = await Driver()
            let home = try #require(app.app.main?.state.address)
            await signIn(app, work)
            #expect(app.app.state.servers.count == 2)
            #expect(app.app.main?.state.hasServerMenu == true)
            #expect(app.store.load()?.address.text.contains(work) == true)
            app.perform("openServer", .object(["address": .string(home)]))
            await app.until("the first server is open") { isOpen(app, home) }
            #expect(app.store.load()?.address.text == home)
            #expect(app.app.state.servers.count == 2)
        }

        @Test("The widgets and the watch keep the open server while a person adds one")
        func cancel() async throws {
            let app = await Driver()
            var sessions: [SavedSession?] = []
            app.app.onSession = { sessions.append($0) }
            let home = try #require(app.app.main?.state.address)
            app.perform("addServer")
            await app.until("the connection screen is open") { app.screen == "connection" }
            #expect(app.app.connection?.state.servers.map(\.id) == [home])
            #expect(sessions.isEmpty)
            #expect(app.store.load()?.address.text == home)
            app.perform("openServer", .object(["address": .string(home)]))
            await app.until("the first server is open again") { isOpen(app, home) }
        }

        @Test("A change removes the messages of the old server")
        func messages() async throws {
            let app = await Driver()
            let home = try #require(app.app.main?.state.address)
            await signIn(app, work)
            var ends = 0
            app.app.onPrinters = { ends += $0 == nil ? 1 : 0 }
            app.perform("openServer", .object(["address": .string(home)]))
            await app.until("the first server is open") { isOpen(app, home) }
            #expect(ends == 1)
        }

        @Test("One more server ends the printers of the old one, and a return to the old one does not")
        func addingEndsPrinters() async throws {
            let app = await Driver()
            let home = try #require(app.app.main?.state.address)
            var ends = 0
            app.app.onPrinters = { ends += $0 == nil ? 1 : 0 }
            app.app.send(.addServer)
            await app.until("the connection screen is open") { app.screen == "connection" }
            app.app.send(.openServer(home))
            await app.until("the old server is open") { isOpen(app, home) }
            #expect(ends == 0)
            await signIn(app, work)
            #expect(ends == 1)
        }

        @Test("A person removes a server that is not open, after a question")
        func remove() async throws {
            let app = await Driver()
            let home = try #require(app.app.state.servers.first)
            await signIn(app, work)
            let main = try #require(app.app.main)
            let open = try #require(main.state.servers.first { $0.id != home.id })
            main.send(.requestServerRemoval(open))
            #expect(main.state.removing == nil)
            main.send(.requestServerRemoval(home))
            #expect(main.state.removing == home)
            app.perform("cancelServerRemoval")
            #expect(app.app.state.servers.count == 2)
            main.send(.requestServerRemoval(home))
            app.perform("confirmServerRemoval")
            await app.until("the server is gone") { app.app.state.servers == [open] }
            #expect(app.store.loadServers().count == 1)
        }

        @Test("After a disconnect, the app forgets the server and offers the other ones")
        func disconnect() async throws {
            let app = await Driver()
            let home = try #require(app.app.main?.state.address)
            await signIn(app, work)
            app.perform("openSettings")
            app.perform("signOut")
            app.perform("confirmSignOut")
            await app.until("the connection screen is open") { app.screen == "connection" }
            #expect(app.app.connection?.state.servers.map(\.id) == [home])
        }

        @Test("A server with an ended session asks for a sign-in, and a person can go back")
        func ended() async throws {
            let home = try SavedSession(
                address: #require(ServerAddress("bambuddy.local:8000")),
                credential: Credential.none,
            )
            let old = try SavedSession(address: #require(ServerAddress(work)), credential: nil, name: "Work")
            let app = await Driver(saved: home)
            app.store.saveServers([SavedServer(session: home), SavedServer(session: old)])
            app.app.send(.openServer(old.address.text))
            await app.until("the app asks for the sign-in") { app.screen == "connection" }
            #expect(app.app.connection?.state.sessionEnded == true)
            #expect(app.app.connection?.state.servers.map(\.id) == [home.address.text])
            #expect(app.store.load() == home)
        }

        @Test("The demo is not in the list")
        func demo() async {
            let app = await Driver()
            app.perform("addServer")
            await app.until("the connection screen is open") { app.screen == "connection" }
            app.perform("startDemo")
            await app.until("the demo is open") { app.app.main?.state.isDemo == true }
            #expect(app.app.state.servers.count == 1)
            // A person can go back from the demo.
            #expect(app.app.main?.state.hasServerMenu == true)
        }

        @Test("The account next to an API key stays with its server")
        func account() async throws {
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            let account = SavedAccount(address: address, username: "ada", token: "secret")
            let app = await Driver(account: account)
            await signIn(app, work)
            #expect(app.store.loadAccount() == nil)
            app.perform("openServer", .object(["address": .string(address.text)]))
            await app.until("the first server is open") { isOpen(app, address.text) }
            #expect(app.store.loadAccount() == account)
        }
    }
}
