import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

struct FakeNotifier: PrintNotifier {
    let isPermitted: Bool

    func authorize() async -> Bool {
        isPermitted
    }

    func deviceToken() async -> String? {
        String(repeating: "a", count: 64)
    }

    var isSandbox: Bool {
        true
    }
}

/// The push service in the memory of the test.
actor FakePush: BambuddyTransport {
    private(set) var requests: [HTTPRequest] = []
    private var status = 200
    private var phones = 0

    func setStatus(_ status: Int) {
        self.status = status
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)
        guard request.method == "POST" else { return HTTPResponse(status: status == 200 ? 204 : status) }
        phones += 1
        // A phone can always register again.
        return HTTPResponse(status: 201, body: Data(#"{"hook":"h\#(phones)","manage":"m\#(phones)"}"#.utf8))
    }

    nonisolated func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    nonisolated func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
        nil
    }

    func lines() -> [String] {
        requests.map { "\($0.method) \($0.url.path())" }
    }
}

extension BehaviorTests {
    @MainActor
    @Suite("Outside the app")
    struct OutsideTests {
        private func snapshot(
            _ phase: PrinterPhase, job: String? = "Vase", progress: Double = 40, minutes: Int? = 60,
        ) -> PrinterSnapshot {
            var status = PrinterStatus()
            status.phase = phase
            status.jobName = job
            status.progress = progress
            status.remainingMinutes = minutes
            return PrinterSnapshot(printer: Printer(id: 1, name: "Workshop"), status: status)
        }

        private func kinds(_ phases: [PrinterPhase]) -> [PrintEvent.Kind] {
            var memory = PrinterMemory()
            return phases.flatMap { memory.update([snapshot($0)]) }.map(\.kind)
        }

        @Test("Each change makes one message, and the first read makes none", arguments: [
            ([PrinterPhase.finished], []), ([.printing, .printing, .finished, .finished], [.finished]),
            ([.printing, .paused, .paused, .printing, .failed], [.paused, .failed]),
            ([.printing, .offline, .printing], []), ([.printing, .offline, .finished], [.finished]),
            ([.printing, .idle], []),
        ] as [([PrinterPhase], [PrintEvent.Kind])])
        func messages(phases: [PrinterPhase], expected: [PrintEvent.Kind]) {
            #expect(kinds(phases) == expected)
        }

        @Test("A complete print between two reads makes a message")
        func missedPrint() {
            var memory = PrinterMemory()
            _ = memory.update([snapshot(.finished, job: "Vase")])
            let events = memory.update([snapshot(.finished, job: "Gear")])
            #expect(events.map(\.job) == ["Gear"])
            #expect(events.first?.printerName == "Workshop")
        }

        @Test("The memory stays after a new start of the app")
        func storedMemory() throws {
            var memory = PrinterMemory()
            _ = memory.update([snapshot(.printing)])
            var stored = try JSONDecoder().decode(PrinterMemory.self, from: JSONEncoder().encode(memory))
            #expect(stored.update([snapshot(.finished)]).map(\.kind) == [.finished])
        }

        @Test("Only a visible change updates the activity")
        func news() throws {
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            let old = try #require(LivePrint(snapshot(.printing, progress: 40.2, minutes: 60), now: now))
            func isNews(_ snapshot: PrinterSnapshot, after seconds: Double = 0) throws -> Bool {
                try #require(LivePrint(snapshot, now: now + seconds)).isNews(after: old)
            }
            #expect(try !isNews(snapshot(.printing, progress: 40.9, minutes: 59), after: 30))
            #expect(try isNews(snapshot(.printing, progress: 41, minutes: 60)))
            #expect(try isNews(snapshot(.printing, progress: 40.2, minutes: 70)))
            #expect(try isNews(snapshot(.paused, progress: 40.2)))
            #expect(LivePrint(snapshot(.idle), now: now) == nil)
        }

        @Test("A widget reads the server with the session of the app")
        func reader() async throws {
            let address = try #require(ServerAddress("bambuddy.local"))
            let session = SavedSession(address: address, credential: Credential.none)
            let server = DemoServer()
            let services = AppServices(transport: server, store: MemorySessionStore(session))
            let printers = try await PrinterReader.read(services).get()
            #expect(printers.map(\.printer.name) == ["Office", "Workshop", "Studio"])
            #expect(await PrinterReader.cover(of: 1, services) != nil)
            await server.setOffline(true)
            #expect(await PrinterReader.read(services) == .failure(.noAnswer))
            let empty = AppServices(transport: server, store: MemorySessionStore())
            #expect(await PrinterReader.read(empty) == .failure(.noSession))
        }

        private func closedApp(isDemo: Bool = false) throws -> (AppServices, DemoServer) {
            let address = try #require(ServerAddress("bambuddy.local"))
            let server = DemoServer()
            let session = SavedSession(address: address, credential: Credential.none, isDemo: isDemo)
            let preferences = MemoryPreferenceStore()
            preferences.saveMessages(true)
            let services = AppServices(
                transport: server, store: MemorySessionStore(session), preferences: preferences,
            )
            return (services, server)
        }

        @Test("A check without the app gives one message for the end of a print")
        func check() async throws {
            let (services, server) = try closedApp()
            #expect(await BackgroundCheck.run(services)?.events == [])
            await server.setOffline(true)
            #expect(await BackgroundCheck.run(services) == BackgroundCheck.Answer())
            await server.setOffline(false)
            await server.change(printer: 2) { $0.activity = .finished }
            #expect(await BackgroundCheck.run(services)?.events.map(\.kind) == [.finished])
            #expect(await BackgroundCheck.run(services)?.events == [])
        }

        @Test("A check with the messages off, or in the demo, does nothing")
        func noCheck() async throws {
            let (services, _) = try closedApp()
            services.preferences.saveMessages(false)
            #expect(await BackgroundCheck.run(services) == nil)
            let (demo, _) = try closedApp(isDemo: true)
            #expect(await BackgroundCheck.run(demo) == nil)
        }

        @Test("A widget gets the printers without messages, and a server without an answer gives none")
        func widgetCheck() async throws {
            let (services, server) = try closedApp()
            services.preferences.saveMessages(false)
            #expect(await BackgroundCheck.run(services, forWidget: true)?.printers?.count == 3)
            await server.change(printer: 2) { $0.activity = .finished }
            let answer = try #require(await BackgroundCheck.run(services, forWidget: true))
            #expect(answer.events.isEmpty)
            #expect(answer.printers?.contains { $0.status.phase == .finished } == true)
            await server.setOffline(true)
            #expect(try #require(await BackgroundCheck.run(services, forWidget: true)).printers == nil)
        }

        @Test("The next check follows the print that ends first")
        func nextCheck() {
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            func minutes(_ snapshots: PrinterSnapshot...) -> Double? {
                BackgroundCheck.next(snapshots, now: now).map { $0.timeIntervalSince(now) / 60 }
            }
            #expect(minutes(snapshot(.printing, minutes: 60), snapshot(.printing, minutes: 30)) == 31)
            #expect(minutes(snapshot(.printing, minutes: 0)) == 5)
            #expect(minutes(snapshot(.paused, minutes: 30), snapshot(.finished)) == nil)
        }

        @Test("A link opens its printer, also before the printers are loaded")
        func link() async throws {
            let app = await Driver()
            app.open("queue")
            app.perform("openLink", id: 2)
            await app.until("the printer is open") { app.app.main?.printers.state.opened == 2 }
            #expect(app.state(of: "main")["section"] == .string("printers"))

            let early = await Driver(signedIn: false)
            early.perform("openLink", id: 3)
            early.perform("startDemo")
            await early.until("the printer is open") { early.app.main?.printers.state.opened == 3 }
            #expect(try PrinterLink.printer(in: #require(PrinterLink.url(7))) == 7)
            #expect(try PrinterLink.printer(in: #require(URL(string: "https://printer/7"))) == nil)
        }

        @Test("The host gets the printers, and nothing after a sign-out")
        func host() async {
            let app = await Driver()
            var last: [PrinterSnapshot]?
            app.app.onPrinters = { last = $0 }
            await app.server.change(printer: 2) { $0.speed = 3 }
            await app.until("the host has the printers") { last?.count == 3 }
            app.perform("openSettings")
            app.perform("signOut")
            app.perform("confirmSignOut")
            await app.until("the host has nothing") { last == nil }
        }

        @Test("The switch for messages follows the permission of the system", arguments: [true, false])
        func permission(isPermitted: Bool) async {
            let app = await Driver(notifier: FakeNotifier(isPermitted: isPermitted))
            app.perform("openSettings")
            #expect(app.state["hasMessages"] == .bool(false))
            app.perform("setMessages", .object(["isOn": .bool(true)]))
            if isPermitted {
                try? await Task.sleep(for: .milliseconds(50))
                #expect(app.state["hasMessages"] == .bool(true))
            } else {
                await app.until("the reason is visible") { app.state["isRefused"] == .bool(true) }
                #expect(app.state["hasMessages"] == .bool(false))
            }
            #expect(app.preferences.loadMessages() == isPermitted)
        }

        @Test("A platform without messages has no switch")
        func noMessages() async {
            let app = await Driver()
            app.perform("openSettings")
            app.perform("setMessages", .object(["isOn": .bool(true)]))
            #expect(app.state["hasMessages"] == nil)
            #expect(!app.preferences.loadMessages())
        }

        // MARK: Without a delay

        private func instantDriver(_ push: FakePush) async throws -> Driver {
            let url = try #require(URL(string: "https://push.test"))
            let app = await Driver(
                notifier: FakeNotifier(isPermitted: true), push: PushService(address: url, transport: push),
            )
            app.perform("openSettings")
            app.perform("setInstant", .object(["isOn": .bool(true)]))
            #expect(app.state["isInstantBusy"] == .bool(false))
            app.perform("setMessages", .object(["isOn": .bool(true)]))
            app.perform("setInstant", .object(["isOn": .bool(true)]))
            await app.until("the setup ended") { app.state["isInstantBusy"] == .bool(false) }
            return app
        }

        @Test("The switch adds the phone to the service and the service to Bambuddy, and removes both")
        func instant() async throws {
            let push = FakePush()
            let app = try await instantDriver(push)
            #expect(app.state["isInstant"] == .bool(true))
            let registration = try #require(app.preferences.loadPush())
            #expect(registration.keys == PushKeys(hook: "h1", manage: "m1"))
            let phone = try #require(await push.requests.first?.body)
            let profile = try JSONDecoder().decode(PushProfile.self, from: phone)
            #expect(profile.printers.map(\.name).sorted() == ["Office", "Studio", "Workshop"])
            #expect(profile.isSandbox)
            let hook = try #require(await app.requests("notifications/").first?.body)
            let fields = try JSONDecoder().decode(JSONValue.self, from: hook)
            #expect(fields["config"]?["webhook_url"] == .string("https://push.test/v1/hook/h1"))
            #expect(fields["on_print_paused"] == .bool(true))
            #expect(fields["on_app_message"] == .bool(true))
            #expect(fields["on_queue_job_failed"] == .bool(false))
            #expect(await app.requests("notifications/1/test").count == 1)

            app.perform("setInstant", .object(["isOn": .bool(false)]))
            await app.until("the messages are off") { app.state["isInstant"] == .bool(false) }
            #expect(app.preferences.loadPush() == nil)
            #expect(await app.requests("notifications/1").map(\.method) == ["DELETE"])
            #expect(await push.lines() == ["POST /v1/devices", "DELETE /v1/device"])
        }

        @Test("A user without the permission on the server keeps no phone on the service")
        func instantRefused() async throws {
            let push = FakePush()
            let url = try #require(URL(string: "https://push.test"))
            let app = await Driver(
                notifier: FakeNotifier(isPermitted: true), push: PushService(address: url, transport: push),
            )
            await app.server.fail("notifications/", status: 403)
            app.perform("openSettings")
            app.perform("setMessages", .object(["isOn": .bool(true)]))
            app.perform("setInstant", .object(["isOn": .bool(true)]))
            await app.until("the reason is visible") { app.state["instantError"]?["kind"] == .string("forbidden") }
            #expect(app.state["isInstant"] == .bool(false))
            #expect(app.preferences.loadPush() == nil)
            #expect(await push.lines() == ["POST /v1/devices", "DELETE /v1/device"])
        }

        @Test("A failed test message shows its reason and leaves nothing behind")
        func instantTestFails() async throws {
            let push = FakePush()
            let url = try #require(URL(string: "https://push.test"))
            let app = await Driver(
                notifier: FakeNotifier(isPermitted: true), push: PushService(address: url, transport: push),
            )
            await app.server.fail("notifications/1/test", status: 200, body: #"{"success":false,"message":"HTTP 502"}"#)
            app.perform("openSettings")
            app.perform("setMessages", .object(["isOn": .bool(true)]))
            app.perform("setInstant", .object(["isOn": .bool(true)]))
            await app.until("the reason is visible") { app.state["instantError"]?["reason"] == .string("HTTP 502") }
            #expect(app.preferences.loadPush() == nil)
            #expect(await app.requests("notifications/1").map(\.method) == ["DELETE"])
            #expect(await push.lines() == ["POST /v1/devices", "DELETE /v1/device"])
        }

        @Test("Messages off, and a sign-out, end the messages without a delay", arguments: ["setMessages", "signOut"])
        func instantEnds(action: String) async throws {
            let push = FakePush()
            let app = try await instantDriver(push)
            if action == "signOut" {
                app.perform("signOut")
                app.perform("confirmSignOut")
            } else {
                app.perform("setMessages", .object(["isOn": .bool(false)]))
            }
            await app.until("the phone is removed") { await push.lines().last == "DELETE /v1/device" }
            #expect(await app.requests("notifications/1").map(\.method) == ["DELETE"])
            #expect(app.preferences.loadPush() == nil)
        }

        @Test("The messages move to the server that a person opens, without a test message")
        func instantMoves() async throws {
            let push = FakePush()
            let app = try await instantDriver(push)
            app.perform("addServer")
            await app.until("the connection screen is open") { app.screen == "connection" }
            app.perform("setAddress", text: "work.local:8000")
            app.perform("connect")
            await app.until("the new server has the messages") {
                app.preferences.loadPush()?.server.contains("work.local") == true
            }
            #expect(await push.lines() == ["POST /v1/devices", "DELETE /v1/device", "POST /v1/devices"])
            #expect(await app.requests("notifications/1").map(\.method) == ["DELETE"])
            #expect(await app.requests("notifications/1/test").count == 1)
            #expect(await app.requests("notifications/2/test").isEmpty)
            await app.until("the settings know it") { app.app.main?.settings.state.isInstant == true }
        }

        @Test("The app gives new printers to the service, and it starts again when the service forgot the phone")
        func instantUpdate() async throws {
            let push = FakePush()
            let app = try await instantDriver(push)
            let services = try AppServices(
                transport: app.server, store: app.store, preferences: app.preferences,
                notifier: FakeNotifier(isPermitted: true),
                push: PushService(address: #require(URL(string: "https://push.test")), transport: push),
            )
            let messages = try #require(InstantMessages(services))
            await messages.update([Printer(id: 5, name: "New")], startToken: "bb")
            let body = try #require(await push.requests.last?.body)
            let profile = try JSONDecoder().decode(PushProfile.self, from: body)
            #expect(profile.printers == [.init(id: 5, name: "New")])
            #expect(profile.startToken == "bb")
            #expect(await app.requests("notifications/1").map(\.method) == ["PATCH"])
            await messages.setActivity(printer: "New", token: nil, progress: 4)
            #expect(await push.lines().last == "PUT /v1/device/activity")

            await push.setStatus(401)
            await messages.update([Printer(id: 5, name: "New")], startToken: nil)
            #expect(app.preferences.loadPush()?.keys.hook == "h2")
            #expect(app.preferences.loadPush()?.webhook == 2)

            // A different server has different printers.
            try app.store.save(SavedSession(
                address: #require(ServerAddress("other.local")), credential: Credential.none,
            ))
            await messages.update([], startToken: nil)
            #expect(app.preferences.loadPush() == nil)
        }

        @Test("A print has the same key in the status and in an event", arguments: [
            "Spiral_vase.gcode.3mf", "Spiral vase", "spiral vase.3mf",
        ])
        func key(name: String) {
            #expect(LivePrint.key(printer: 1, job: name) == "1/spiral vase")
        }
    }
}
