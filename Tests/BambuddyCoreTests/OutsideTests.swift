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
    }
}
