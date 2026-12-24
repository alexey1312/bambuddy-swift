import BambuddyAPI
import BambuddyCore
import Foundation
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("First steps")
    struct FirstStepsTests {
        private func firstStart(notifier: (any PrintNotifier)? = nil) async -> Driver {
            await Driver(signedIn: false, preferences: MemoryPreferenceStore(hasSeenTour: false), notifier: notifier)
        }

        @Test("The first start shows the tour one time")
        func firstTour() async {
            let driver = await firstStart()
            #expect(driver.screen == "tour")
            driver.perform("close")
            await driver.until("the connection is open") { driver.screen == "connection" }
            #expect(driver.preferences.loadTour())
        }

        @Test("Each section has its page, and the end opens the connection")
        func allPages() async {
            let driver = await firstStart(notifier: FakeNotifier(isPermitted: true))
            var pages: [String] = []
            for _ in 0 ..< 8 {
                pages.append(driver.state["page"]?.stringValue ?? "")
                driver.perform("next")
            }
            #expect(pages == TourPage.allCases.map(\.rawValue))
            #expect(Set(TourPage.allCases.compactMap(\.section)) == Set(Section.allCases))
            await driver.until("the connection is open") { driver.screen == "connection" }
        }

        @Test("A platform without messages has no page about them")
        func noOutside() async {
            let driver = await firstStart()
            #expect(driver.state["pages"] == .array(
                TourPage.allCases.filter { $0 != .outside }.map { .string($0.rawValue) },
            ))
        }

        @Test("The pause button works on the page of the printer only")
        func pause() async {
            let driver = await firstStart()
            driver.perform("togglePause")
            #expect(driver.state["isPaused"]?.boolValue == false)
            for _ in 0 ..< 3 {
                driver.perform("next")
            }
            driver.perform("togglePause")
            #expect(driver.state["isPaused"]?.boolValue == true)
            driver.perform("next")
            #expect(driver.state["isPaused"]?.boolValue == false)
        }

        @Test("The tour starts the demo")
        func demo() async {
            let driver = await firstStart()
            driver.perform("startDemo")
            await driver.until("the demo is open") { driver.state["hasLoaded"]?.boolValue == true }
            #expect(driver.app.state.isTourOpen == false)
        }

        @Test("A saved address needs no tour")
        func knownServer() async throws {
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            let driver = await Driver(
                signedIn: false, saved: SavedSession(address: address, credential: nil),
                preferences: MemoryPreferenceStore(hasSeenTour: false),
            )
            #expect(driver.screen == "connection")
        }

        @Test("The settings open the tour again, and its end shows the app")
        func again() async {
            let driver = await Driver()
            driver.perform("openSettings")
            driver.perform("openTour")
            await driver.until("the tour is open") { driver.screen == "tour" }
            let pages = driver.state["pages"]
            #expect(pages ==
                .array(["welcome", "models", "queue", "printers", "filament", "history"].map { .string($0) }))
            driver.perform("close")
            await driver.until("the printers are open") { driver.screen == "printers" }
        }

        private static let start = Date(timeIntervalSince1970: 1_800_000_000)

        /// Each step is a day, and the printer shows this phase.
        private func questions(_ steps: [(Double, PrinterPhase)], other: PrinterPhase = .idle) -> [Double] {
            var memory = RatingMemory()
            return steps.compactMap { day, phase in
                func snapshot(_ id: Int, _ phase: PrinterPhase) -> PrinterSnapshot {
                    var status = PrinterStatus()
                    status.phase = phase
                    status.jobName = "Vase"
                    return PrinterSnapshot(printer: Printer(id: id, name: "Workshop"), status: status)
                }
                let asks = memory.update(
                    [snapshot(1, phase), snapshot(2, other)], now: Self.start.addingTimeInterval(day * 86400),
                )
                return asks ? day : nil
            }
        }

        private func prints(_ days: [Double]) -> [(Double, PrinterPhase)] {
            days.flatMap { [($0, .printing), ($0, .finished), ($0, .finished)] }
        }

        @Test("The app asks for a rating after some successful prints, and seldom")
        func rating() {
            #expect(questions(prints([0, 1, 2])) == [])
            #expect(questions(prints([0, 1, 4])) == [4])
            #expect(questions(prints([0, 9])) == [])
            #expect(questions(prints([0, 1, 4, 5, 90, 125])) == [4, 125])
            #expect(questions([(0, .finished), (5, .finished), (9, .finished)]) == [])
        }

        @Test("A problem of a printer is no moment for a rating", arguments: [PrinterPhase.paused, .failed])
        func noRating(other: PrinterPhase) {
            #expect(questions(prints([0, 1, 4]), other: other) == [])
        }
    }
}
