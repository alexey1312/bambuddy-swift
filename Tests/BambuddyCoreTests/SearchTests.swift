@testable import BambuddyAPI
@testable import BambuddyCore
import Foundation
import Testing

@Suite("Search")
struct SearchTests {
    @Test("The rules understand a sentence in each language", arguments: [
        ("найди синие детали из петг не дольше двух часов", [
            .shorter(minutes: 120), .color(.blue), .material("PETG"),
        ]),
        ("blue PETG parts under 2 hours", [.shorter(minutes: 120), .color(.blue), .material("PETG")]),
        ("2 сағаттан аз көк PETG бөлшектер", [.shorter(minutes: 120), .color(.blue), .material("PETG")]),
        ("дольше 5ч", [.longer(minutes: 300)]),
        ("over an hour", [.longer(minutes: 60)]),
        ("half an hour", [.shorter(minutes: 30)]),
        ("меньше получаса", [.shorter(minutes: 30)]),
        ("за полтора часа", [.shorter(minutes: 90)]),
        ("от 1 до 3 часов", [.longer(minutes: 60), .shorter(minutes: 180)]),
        ("2-3 hours", [.longer(minutes: 120), .shorter(minutes: 180)]),
        ("неудачные за 2 недели", [.days(14), .result(.failed)]),
        ("удачные печати сегодня", [.days(1), .result(.completed)]),
        ("избранные чёрные", [.favorite, .color(.black)]),
        ("vase from last month", [.days(30), .word("vase")]),
    ] as [(String, [SearchCondition])])
    func rules(_ text: String, _ expected: [SearchCondition]) {
        #expect(SearchText.filter(text).conditions == expected)
    }

    @Test("A name of a model is no condition", arguments: [
        "белка", "сердце", "drive gear", "редуктор", "3dbenchy", "синтезатор", "mushroom lamp", "blackbird",
    ])
    func names(_ text: String) {
        #expect(!SearchText.filter(text).isUseful)
    }

    @Test("Each color of a filament has a family", arguments: [
        ("22B69E", ColorFamily.teal), ("4281DC", .blue), ("DD5057", .red), ("FF853D", .orange), ("F3CA45", .yellow),
        ("24282D", .black), ("FFFFFF", .white), ("FCFBF7", .white), ("9AA1A8", .gray), ("00AE42", .green),
        ("6E4B2A", .brown), ("8344B0", .purple), ("F55A9B", .pink),
    ])
    func colors(_ hex: String, _ family: ColorFamily) {
        #expect(ColorFamily(hex: hex) == family)
    }

    @Test("The rules win against the model")
    func merge() {
        let rules = SearchFilter([.material("PETG"), .word("цвета"), .word("моря")])
        let model = SearchFilter([.material("PLA"), .color(.blue)])
        #expect(rules.adding(model).conditions == [.material("PETG"), .color(.blue)])
        #expect(rules.adding(SearchFilter([.word("x")])) == rules)
    }
}

/// Answers like the language model of a device.
struct FixedReader: SearchReader {
    let filter: SearchFilter?

    func read(_: String) async -> SearchFilter? {
        filter
    }
}

extension BehaviorTests {
    @Suite("Search of the history")
    @MainActor
    struct HistorySearch {
        private func prints(_ app: Driver) -> [ArchivedPrint] {
            app.app.main?.archive.state.prints ?? []
        }

        @Test("A sentence finds the prints on all pages, and a removed part gives more")
        func sentence() async {
            let app = await Driver()
            app.open("history")
            await app.until("the prints are there") { !prints(app).isEmpty }
            app.perform("search", text: "неудачные из петг")
            await app.clock.advance(1)
            await app.until("only failed prints are there") {
                !prints(app).isEmpty && prints(app).allSatisfy { $0.result == .failed && $0.material == "PETG" }
            }
            #expect(await app.requests("archives/search").isEmpty)
            let failed = prints(app).count
            app.app.main?.archive.send(.removeCondition(.result(.failed)))
            await app.until("all PETG prints are there") { prints(app).count > failed }
            app.app.main?.archive.send(.removeCondition(.material("PETG")))
            #expect(app.state["query"] == .string(""))
            await app.until("the complete list is back") { app.state["hasMore"] == .bool(true) }
        }

        @Test("The model gets no sentence without a color")
        func inventedConditions() async {
            let app = await Driver(reader: FixedReader(filter: SearchFilter([.color(.red)])))
            app.open("history")
            await app.until("the prints are there") { !prints(app).isEmpty }
            app.perform("search", text: "ваза для мамы на праздник")
            await app.clock.advance(3)
            #expect(app.app.main?.archive.state.filter == nil)
        }

        @Test("The model helps with an unusual wording")
        func model() async {
            let app = await Driver(reader: FixedReader(filter: SearchFilter([.color(.blue)])))
            app.open("history")
            await app.until("the prints are there") { !prints(app).isEmpty }
            app.perform("search", text: "что то цвета моря")
            await app.clock.advance(2)
            await app.until("the blue prints are there") {
                !prints(app).isEmpty && prints(app).allSatisfy { ColorFamily(hex: $0.color ?? "") == .blue }
            }
        }
    }

    @Suite("Failure detection")
    @MainActor
    struct Watch {
        private func watch(_ app: Driver) -> WatchModel {
            app.app.main!.watch
        }

        @Test("The app shows the verdict of the server and never pauses by itself")
        func alarm() async {
            let app = await Driver()
            await app.until("the detection looks at the print") { watch(app).state.verdict(1) == .safe }
            #expect(watch(app).state.verdict(2) == nil)
            await app.server.setVerdict(.failure, printer: 1)
            await app.clock.advance(21)
            await app.until("the alarm is there") { watch(app).state.hasAlarm(1) }
            #expect(await app.requests("printers/1/print/pause").isEmpty)
            watch(app).send(.dismiss(1))
            #expect(!watch(app).state.hasAlarm(1))
            // A good picture between two alarms makes the second one new.
            await app.server.setVerdict(.safe, printer: 1)
            await app.clock.advance(21)
            await app.server.setVerdict(.warning, printer: 1)
            await app.clock.advance(21)
            await app.until("the second alarm is there") { watch(app).state.hasAlarm(1) }
        }

        @Test("A server without the detection gets one request")
        func missing() async {
            let app = await Driver()
            await app.until("the first answer is there") { watch(app).state.isEnabled }
            let other = await Driver(prepare: { await $0.setWatch(false) })
            await other.clock.advance(120)
            #expect(await other.requests("obico/printer-status").count == 1)
            #expect(watch(other).state.verdict(1) == nil)
        }

        @Test("An error of the detection is no good print")
        func lostSight() async {
            let app = await Driver()
            await app.server.setVerdict(.error, printer: 1)
            await app.clock.advance(21)
            await app.until("the error is there") { watch(app).state.verdict(1) == .error }
            await app.server.fail("obico/printer-status", status: 500)
            await app.clock.advance(21)
            await app.until("no old verdict stays") { watch(app).state.verdict(1) == nil }
        }

        @Test("The history has the moments of one printer")
        func events() async {
            let app = await Driver()
            watch(app).send(.loadEvents)
            await app.until("the events are there") { watch(app).state.events != nil }
            #expect(watch(app).state.events(of: 1).allSatisfy { $0.printerID == 1 })
            #expect(!watch(app).state.events(of: 1).isEmpty)
        }
    }
}
