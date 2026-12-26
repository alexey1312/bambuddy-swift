import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

@MainActor
private final class TestLock: DeviceLock {
    var isAvailable = true
    var answer = true
    var questions = 0

    func confirm() async -> Bool {
        questions += 1
        return answer
    }
}

extension BehaviorTests {
    @MainActor
    @Suite("New printer")
    struct SetupTests {
        private static let key = "test-key"
        private static let code = "87654321"
        private static let serial = "00M00A000000099"

        private func openServer(_ prepare: (DemoServer) async -> Void = { _ in
        }) async throws -> (Driver, PrinterSetupModel) {
            let app = await Driver(prepare: prepare)
            let setup = try #require(app.app.main?.setup)
            app.perform("addPrinter")
            return (app, setup)
        }

        /// The app has an API key, and the server also has an account.
        private func openWithKey(
            account: SavedAccount? = nil, lock: TestLock? = nil, prepare: (DemoServer) async -> Void = { _ in },
        ) async throws -> (Driver, PrinterSetupModel) {
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            let app = await Driver(
                saved: SavedSession(address: address, credential: .apiKey(Self.key)), account: account, lock: lock,
            ) { server in
                await server.setAccess(.apiKey(Self.key))
                await prepare(server)
            }
            let setup = try #require(app.app.main?.setup)
            app.perform("addPrinter")
            return (app, setup)
        }

        private func signIn(_ app: Driver, _ setup: PrinterSetupModel) async {
            await app.until("the sign-in is open") { setup.state.step == .signIn }
            app.perform("setUsername", text: "admin ")
            app.perform("setPassword", text: "demo-password")
            app.perform("signIn")
        }

        private func openForm(_ app: Driver, _ setup: PrinterSetupModel, serial: String = serial) async {
            await app.until("the search is open") { setup.state.step == .search }
            app.perform("enterByHand")
            app.perform("setName", text: "New one")
            app.perform("setAddress", text: "192.168.1.77")
            app.perform("setSerial", text: serial)
            app.perform("setCode", text: Self.code)
        }

        private func created(_ app: Driver) async -> [DemoServer.Entry] {
            await app.requests("printers/").filter { $0.method == "POST" }
        }

        // MARK: Rights

        @Test("A server without a sign-in opens the search at once")
        func open() async throws {
            let (app, setup) = try await openServer()
            await app.until("the search runs") { setup.state.isSearching }
            #expect(await app.requests("auth/me").isEmpty)
            #expect(app.screen == "setup")
        }

        @Test("An API key asks for an account and sends no request for a printer before")
        func key() async throws {
            let (app, setup) = try await openWithKey()
            await app.until("the sign-in is open") { setup.state.step == .signIn }
            #expect(app.screen == "account")
            #expect(await app.server.log.allSatisfy { !$0.path.hasPrefix("discovery/") })
            app.perform("openServerPage")
            await app.until("the page is open") {
                app.opened.urls.map(\.absoluteString) == ["http://bambuddy.local:8000"]
            }
        }

        @Test("The app remembers the account, and all other requests use the key")
        func remember() async throws {
            let (app, setup) = try await openWithKey()
            await signIn(app, setup)
            await app.until("the search is open") { setup.state.step == .search }
            let saved = try #require(app.store.loadAccount())
            #expect(saved.username == "admin" && saved.token != nil)
            let stored = try String(decoding: JSONEncoder().encode(saved), as: UTF8.self)
            #expect(!stored.contains("demo-password"))
            #expect(app.store.load()?.credential == .apiKey(Self.key))
            app.perform("closeSetup")
            app.perform("refresh")
            await app.until("the list is new") {
                await app.requests("printers/").last?.headers["X-API-Key"] == Self.key
            }
            app.perform("addPrinter")
            await app.until("the search is open again") { setup.state.step == .search }
            #expect(await app.requests("auth/login").count == 1)
        }

        @Test("The account stays after a restart of the app")
        func restart() async throws {
            let (first, setup) = try await openWithKey()
            await signIn(first, setup)
            await first.until("the search is open") { setup.state.step == .search }
            let saved = first.store.loadAccount()
            let token = try #require(saved?.token)
            let (app, next) = try await openWithKey(account: saved) { await $0.adopt(token: token) }
            await app.until("the search is open") { next.state.step == .search }
            #expect(await app.requests("auth/login").isEmpty)
        }

        @Test("An authenticator code")
        func secondFactor() async throws {
            let (app, setup) = try await openWithKey { await $0.setAccount { $0.code = "123456" } }
            await signIn(app, setup)
            await app.until("the code is necessary") { setup.account.state.step == .code }
            app.perform("setAuthenticatorCode", text: "123456")
            app.perform("verify")
            await app.until("the search is open") { setup.state.step == .search }
        }

        @Test("An account without the right is not remembered, and its session ends")
        func noRight() async throws {
            let (app, setup) = try await openWithKey { await $0.setAccount { $0.isAdministrator = false } }
            await signIn(app, setup)
            await app.until("the page is visible") { setup.state.step == .noRight }
            #expect(app.store.loadAccount() == nil)
            await app.until("the session ends") { await app.requests("auth/logout").count == 1 }
        }

        @Test("A connection with an account without the right shows no second sign-in")
        func accountWithoutRight() async throws {
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            let app = await Driver(saved: SavedSession(address: address, credential: .token("own"))) {
                await $0.setAccess(.password(username: "maker", password: "test-value", code: nil))
                await $0.setAccount { $0.isAdministrator = false }
                await $0.adopt(token: "own")
            }
            let setup = try #require(app.app.main?.setup)
            app.perform("addPrinter")
            await app.until("the page is visible") { setup.state.step == .noRight }
            // The administrator gives the right, and the function works without a new sign-in.
            await app.server.setAccount { $0.isAdministrator = true }
            app.perform("retry")
            await app.until("the search is open") { setup.state.step == .search }
        }

        @Test("A cancel stores no account and keeps the connection")
        func cancel() async throws {
            let (app, setup) = try await openWithKey()
            await app.until("the sign-in is open") { setup.state.step == .signIn }
            app.perform("setUsername", text: "admin")
            app.perform("cancel")
            await app.until("the screen is closed") { !setup.state.isOpen }
            #expect(app.store.loadAccount() == nil)
            #expect(app.screen == "printers")
        }

        @Test("The end of the account session asks for the password, and the key stays")
        func expired() async throws {
            let (app, setup) = try await openWithKey()
            await signIn(app, setup)
            await openForm(app, setup)
            await app.server.endAccountSessions()
            app.perform("submit")
            await app.until("the sign-in is open") { setup.state.step == .signIn }
            #expect(setup.account.state.isExpired)
            #expect(setup.account.state.username == "admin")
            #expect(app.store.loadAccount()?.token == nil)
            #expect(app.store.load()?.credential == .apiKey(Self.key))
            app.perform("setPassword", text: "demo-password")
            app.perform("signIn")
            await app.until("the form is open") { setup.state.step == .form }
            #expect(setup.state.address == "192.168.1.77")
        }

        @Test("A disconnect removes the account and ends its session")
        func disconnect() async throws {
            let (app, setup) = try await openWithKey()
            await signIn(app, setup)
            await app.until("the search is open") { setup.state.step == .search }
            app.app.main?.settings.send(.signOut)
            app.app.main?.settings.send(.confirmSignOut)
            await app.until("the session ends") { await app.requests("auth/logout").count == 1 }
            #expect(app.store.loadAccount() == nil)
        }

        @Test("Forget removes the account and keeps the connection")
        func forget() async throws {
            let (app, setup) = try await openWithKey()
            await signIn(app, setup)
            await app.until("the search is open") { setup.state.step == .search }
            app.perform("closeSetup")
            app.perform("forgetAccount")
            #expect(app.store.loadAccount() == nil)
            #expect(setup.account.state.account == nil)
            await app.until("the session ends") { await app.requests("auth/logout").count == 1 }
            #expect(app.screen == "printers")
        }

        @Test("With the lock, the app asks before it uses the account, and a refusal sends nothing")
        func lock() async throws {
            let lock = TestLock()
            let (app, setup) = try await openWithKey(lock: lock)
            await signIn(app, setup)
            await app.until("the search is open") { setup.state.step == .search }
            app.perform("closeSetup")
            #expect(lock.questions == 0)
            app.perform("setAccountLock", .object(["isOn": .bool(true)]))
            await app.until("the lock is on") { setup.account.state.isLocked }
            #expect(app.store.loadAccount()?.isLocked == true)
            lock.answer = false
            let count = await app.server.log.count { $0.headers["Authorization"] != nil }
            app.perform("addPrinter")
            await app.until("the screen is closed") { lock.questions == 2 && !setup.state.isOpen }
            #expect(await app.server.log.count { $0.headers["Authorization"] != nil } == count)
            // A refusal also keeps the switch.
            app.perform("setAccountLock", .object(["isOn": .bool(false)]))
            await app.until("the question came") { lock.questions == 3 }
            #expect(setup.account.state.isLocked)
            lock.answer = true
            app.perform("addPrinter")
            await app.until("the search is open") { setup.state.step == .search }
        }

        // MARK: Search

        @Test("A server without a container listens, marks its printers and hides an unknown number")
        func listen() async throws {
            let (app, setup) = try await openServer()
            await app.until("the search runs") { setup.state.isSearching }
            await app.clock.advance(12)
            await app.until("the search is complete") { setup.state.hasSearched }
            #expect(setup.state.seconds == PrinterSetupModel.listeningSeconds)
            #expect(await app.requests("discovery/scan").isEmpty)
            #expect(setup.state.found.map(\.name) == ["Garage", "Printer at 192.168.1.58", "Workshop"])
            #expect(setup.state.found.map(\.isAdded) == [false, false, true])
            app.perform("select", text: "192.168.1.31")
            #expect(setup.state.step == .search)
            app.perform("select", text: "192.168.1.58")
            #expect(setup.state.serial.isEmpty && setup.state.name.isEmpty && setup.state.showsDetails)
            app.perform("back")
            app.perform("select", text: "192.168.1.40")
            #expect(setup.state.name == "Garage")
            #expect(setup.state.model == "H2S")
            #expect(setup.state.serial == "00M00A000000040")
            #expect(!setup.state.showsDetails)
            app.perform("editDetails")
            #expect(setup.state.showsDetails)
        }

        @Test("A server in a container scans the subnet that the person sees, also when the scan starts late")
        func scan() async throws {
            let (app, setup) = try await openServer { await $0.setNetwork { $0.isContainer = true } }
            await app.until("the search is open") { setup.state.step == .search }
            #expect(!setup.state.isSearching)
            #expect(setup.state.subnet == "192.168.1.0/24")
            for text in ["192.168.1", "10.0.0.0/8", "home/24"] {
                app.perform("setSubnet", text: text)
                app.perform("search")
                #expect(setup.state.isSubnetWrong)
            }
            #expect(await app.requests("discovery/scan").isEmpty)
            app.perform("setSubnet", text: "192.168.1.0/24")
            app.perform("search")
            await app.until("the scan is requested") { await app.requests("discovery/scan").count == 1 }
            await app.clock.advance(8)
            await app.until("the scan is complete") { setup.state.hasSearched }
            #expect(setup.state.progress?.scanned == 254)
            #expect(setup.state.found.count == 3)
            #expect(await app.requests("discovery/start").isEmpty)
        }

        @Test("The end of the screen stops the search on the server")
        func stop() async throws {
            let (app, setup) = try await openServer()
            await app.until("the server searches") { await app.requests("discovery/start").count == 1 }
            app.perform("closeSetup")
            #expect(!setup.state.isOpen)
            await app.until("the server stops") { await app.requests("discovery/stop").count == 1 }
        }

        // MARK: Creation

        @Test("A correct form adds the printer, sends capital letters and forgets the code")
        func add() async throws {
            let (app, setup) = try await openServer()
            await openForm(app, setup, serial: " 00m00a000000099 ")
            app.perform("submit")
            await app.until("the printer is added") { setup.state.step == .added }
            #expect(setup.state.code.isEmpty)
            let body = await created(app).first?.body.map { String(decoding: $0, as: UTF8.self) }
            #expect(body?.contains(#""00M00A000000099""#) == true)
            await app.until("the list has the printer") { app.app.main?.printers.state.printers.count == 4 }
            app.perform("finish")
            await app
                .until("the printer is open") { app.app.main?.printers.detail?.state.snapshot.printer.name == "New one"
                }
        }

        @Test("A problem of the connection creates no printer and keeps the form", arguments: [
            (DemoNetwork.Answer.closed, PrinterSetupProblem.noAnswer), (.wrongCode, .wrongCode), (.unclear, .unclear),
        ])
        func problems(answer: DemoNetwork.Answer, problem: PrinterSetupProblem) async throws {
            let (app, setup) = try await openServer { await $0.setNetwork { $0.answer = answer } }
            await openForm(app, setup)
            app.perform("submit")
            await app.until("the problem is visible") { setup.state.problem == problem }
            #expect(setup.state.name == "New one")
            #expect(await created(app).isEmpty)
            // Only a rejected code goes away. Each other problem has a page with a new check.
            #expect(setup.state.code.isEmpty == (problem == .wrongCode))
            #expect(setup.state.page == (problem == .wrongCode ? .form : .problem))
            if problem == .wrongCode {
                app.perform("setCode", text: "")
                #expect(setup.state.problem == .wrongCode)
            }
            app.perform("setCode", text: "11111111")
            #expect(setup.state.problem == nil)
        }

        @Test("A closed port for files is only a warning")
        func warning() async throws {
            let (app, setup) = try await openServer { await $0.setNetwork { $0.answer = .noFiles } }
            await openForm(app, setup)
            app.perform("submit")
            await app.until("the printer is added") { setup.state.step == .added }
            #expect(setup.state.warnings == [.files])
        }

        @Test("The same number creates no second printer")
        func same() async throws {
            let (app, setup) = try await openServer()
            await openForm(app, setup, serial: "00M00A000000001")
            app.perform("submit")
            await app.until("the problem is visible") { setup.state.problem == .sameSerial }
            #expect(await created(app).isEmpty)
            app.perform("finish")
            await app.until("the printer is open") { app.app.main?.printers.detail != nil }
            #expect(!setup.state.isOpen)
        }

        @Test("A stop ends the check and keeps the form. The creation has no stop")
        func stopCheck() async throws {
            let (app, setup) = try await openServer()
            await openForm(app, setup)
            app.perform("submit")
            #expect(setup.state.page == .checking)
            app.perform("stopCheck")
            #expect(setup.state.page == .form && setup.state.canSubmit)
            await app.clock.advance(3)
            #expect(await created(app).isEmpty)
            #expect(setup.state.seconds == 0)
            app.perform("submit")
            setup.receive(.creating)
            app.perform("stopCheck")
            #expect(setup.state.page == .checking)
            await app.until("the printer is added") { setup.state.step == .added }
            #expect(await created(app).count == 1)
        }

        @Test("The page of a problem goes back to the form, and also when the app forgets the code")
        func problemPage() async throws {
            let (app, setup) = try await openServer { await $0.setNetwork { $0.answer = .closed } }
            await openForm(app, setup)
            app.perform("submit")
            await app.until("the problem is visible") { setup.state.page == .problem }
            app.perform("back")
            #expect(setup.state.page == .form && setup.state.address == "192.168.1.77")
            app.perform("submit")
            await app.until("the problem is visible again") { setup.state.page == .problem }
            setup.receive(.forgetCode)
            #expect(setup.state.page == .form && setup.state.code.isEmpty)
        }

        @Test("A text that is not an address sends nothing", arguments: ["192.168.1", "http://a", "a b", "1.2.3.999"])
        func address(text: String) async throws {
            let (app, setup) = try await openServer()
            await openForm(app, setup)
            app.perform("setAddress", text: text)
            app.perform("submit")
            #expect(setup.state.problem == .address)
            #expect(await app.requests("printers/diagnostic").isEmpty)
        }

        @Test("After a lost answer, the app finds the printer and creates no second one")
        func lost() async throws {
            let (app, setup) = try await openServer { await $0.setNetwork { $0.losesAnswer = true } }
            await openForm(app, setup)
            app.perform("submit")
            await app.until("the printer is added") { setup.state.step == .added }
            #expect(await created(app).count == 1)
        }

        // MARK: Code

        @Test("The code is in no node, no description, no store and no error")
        func secret() async throws {
            let (app, setup) = try await openServer()
            await openForm(app, setup)
            await app.server.fail(
                "printers/", status: 422, body: #"{"detail":[{"msg":"Bad value 87654321","input":"87654321"}]}"#,
            )
            app.perform("submit")
            await app.until("the refusal is visible") { setup.state.problem == .refused }
            var dumped = ""
            dump(setup.state, to: &dumped)
            let printer = NewPrinter(name: "a", address: "b", serial: "c", code: Secret(Self.code))
            for text in [
                "\(app.state)", "\(setup.state)", dumped, "\(printer)", "\(String(describing: app.store.load()))",
            ] {
                #expect(!text.contains(Self.code))
            }
        }

        @Test("The code is gone after the form closes and after five minutes in the background")
        func forgetsCode() async throws {
            let (app, setup) = try await openServer()
            await openForm(app, setup)
            app.app.send(.enterBackground)
            await app.clock.advance(100)
            app.app.send(.enterForeground)
            #expect(!setup.state.code.isEmpty)
            app.app.send(.enterBackground)
            await app.clock.advance(301)
            #expect(setup.state.code.isEmpty)
            #expect(setup.state.name == "New one")
            app.app.send(.enterForeground)
            app.perform("setCode", text: Self.code)
            app.perform("closeSetup")
            app.perform("addPrinter")
            await app.until("the search is open") { setup.state.step == .search }
            app.perform("enterByHand")
            #expect(setup.state.code.isEmpty)
        }

        @Test("The app ignores the codes in the list of printers")
        func ignoresCodes() async {
            let app = await Driver()
            let shown = String(describing: app.app.main?.printers.state)
            #expect(shown.contains("Workshop"))
            #expect(!shown.contains("demo-secret"))
        }
    }
}
