import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

extension BehaviorTests {
    /// The device gives a signal when one of these numbers grows.
    @MainActor
    @Suite("Signal for success")
    struct SuccessTests {
        @Test("A printer command counts after the printer confirms it, and a refused one does not")
        func command() async throws {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.perform("openPrinter", id: 2)
            let model = try #require(app.app.main?.printers.detail)
            #expect(model.state.successes == 0)
            model.send(.setFan(.part, 50))
            #expect(model.state.successes == 0)
            await app.until("the fan turns") { model.state.command == nil }
            #expect(model.state.successes == 1)
            model.send(.setFan(.part, 120))
            #expect(model.state.error?.kind == .limit)
            #expect(model.state.successes == 1)
        }

        @Test("A step of an axis gives no signal")
        func move() async throws {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.perform("openPrinter", id: 2)
            let model = try #require(app.app.main?.printers.detail)
            model.send(.openPanel(.movement))
            model.send(.move(.start))
            await app.until("the axes are at the start") { model.state.movement.isAtStart }
            #expect(model.state.successes == 0)
        }

        @Test("The queue counts a change that the server accepted, and not a refusal")
        func queue() async throws {
            let app = await Driver()
            app.perform("selectSection", .object(["section": .string("queue")]))
            let queue = try #require(app.app.main?.queue)
            await app.until("the queue is loaded") { queue.state.hasLoaded }
            await app.server.fail("queue/15", status: 403)
            queue.send(.requestRemoval(15))
            queue.send(.confirmRemoval)
            await app.until("the error is visible") { queue.state.error != nil }
            #expect(queue.state.successes == 0)
            await app.server.heal()
            await app.until("the queue is free") { queue.state.busyItem == nil }
            queue.send(.requestRemoval(15))
            queue.send(.confirmRemoval)
            await app.until("the server confirmed") { queue.state.successes == 1 }
        }

        @Test("A sign-in counts, and a start with a saved session does not")
        func signIn() async {
            let app = await Driver(signedIn: false)
            app.perform("setAddress", text: "192.168.1.20:8000")
            app.perform("connect")
            await app.until("the printers are open") { app.app.main != nil }
            #expect(app.app.state.successes == 1)
            let second = await Driver()
            #expect(second.app.state.successes == 0)
        }
    }
}
