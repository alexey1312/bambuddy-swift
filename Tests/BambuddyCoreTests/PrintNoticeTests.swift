import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("A message with a picture")
    struct PrintNoticeTests {
        private func services(
            _ server: DemoServer, clock: any AppClock = SystemClock(), isSignedIn: Bool = true,
        ) throws -> AppServices {
            let address = try #require(ServerAddress("bambuddy.local"))
            let session = SavedSession(address: address, credential: Credential.none)
            return AppServices(
                transport: server, store: MemorySessionStore(isSignedIn ? session : nil), clock: clock,
            )
        }

        @Test("The buttons follow the state of the printer", arguments: [
            (PrinterPhase.printing, [PrintNotice.Button.pause, .stop]), (.paused, [.resume, .stop]),
            (.finished, []), (.failed, []), (.offline, []), (.idle, []),
        ] as [(PrinterPhase, [PrintNotice.Button])])
        func buttons(_ phase: PrinterPhase, _ expected: [PrintNotice.Button]) {
            var status = PrinterStatus()
            status.phase = phase
            #expect(PrintNotice.buttons(for: status) == expected)
        }

        @Test("The phone reads the picture and the state from its server")
        func notice() async throws {
            let server = DemoServer()
            let notice = try #require(await PrintNotice.read(printer: 1, services(server)))
            #expect(notice.buttons == [.pause, .stop])
            #expect(notice.picture?.starts(with: [0xFF, 0xD8]) == true)
        }

        @Test("A message has only its text without an answer, a session or the printer")
        func textOnly() async throws {
            let server = DemoServer()
            #expect(try await PrintNotice.read(printer: 99, services(server)) == nil)
            #expect(try await PrintNotice.read(printer: 1, services(server, isSignedIn: false)) == nil)
            await server.setOffline(true)
            #expect(try await PrintNotice.read(printer: 1, services(server)) == nil)
        }

        @Test("A camera with an error does not remove the buttons")
        func noCamera() async throws {
            let server = DemoServer()
            await server.fail("printers/1/camera/snapshot", status: 503)
            let notice = try #require(await PrintNotice.read(printer: 1, services(server)))
            #expect(notice.picture == nil)
            #expect(notice.buttons == [.pause, .stop])
        }

        /// A camera that never gives its picture.
        private struct SlowCamera: BambuddyTransport {
            let server: DemoServer

            func send(_ request: HTTPRequest) async throws -> HTTPResponse {
                if request.url.path().hasSuffix("camera/snapshot") {
                    try await Task.sleep(for: .seconds(600))
                }
                return try await server.send(request)
            }

            func webSocket(_ url: URL) -> AsyncThrowingStream<String, any Error> {
                server.webSocket(url)
            }

            func imageStream(_ request: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
                server.imageStream(request)
            }
        }

        @Test("A slow camera does not hold the message", .timeLimit(.minutes(1)))
        func slowCamera() async throws {
            var services = try services(DemoServer())
            services.transport = SlowCamera(server: DemoServer())
            let notice = try #require(await PrintNotice.read(printer: 1, services, patience: 0.5))
            #expect(notice.picture == nil)
            #expect(notice.buttons == [.pause, .stop])
        }

        @Test("The button for a stop opens the printer with its question, and the print continues")
        func askStop() async {
            let app = await Driver()
            app.open("queue")
            app.perform("askStop", id: 1)
            await app.until("the question is open") {
                app.app.main?.printers.detail?.state.confirmsStop == true
            }
            #expect(app.app.main?.printers.state.opened == 1)
            #expect(await app.server.log.allSatisfy { !$0.path.hasSuffix("print/stop") })

            // This printer has no print, so there is no question.
            app.perform("askStop", id: 2)
            await app.until("the other printer is open") { app.app.main?.printers.detail?.state.snapshot.id == 2 }
            #expect(app.app.main?.printers.detail?.state.confirmsStop == false)
        }

        @Test("The question also comes when the button starts the app")
        func askStopEarly() async {
            let app = await Driver(signedIn: false)
            app.perform("askStop", id: 1)
            app.perform("startDemo")
            await app.until("the question is open") {
                app.app.main?.printers.detail?.state.confirmsStop == true
            }
        }
    }
}
