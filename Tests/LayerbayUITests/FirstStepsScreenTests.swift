#if os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        @Test func tour() async throws {
            let app = AppModel(services: AppServices(
                store: MemorySessionStore(), preferences: MemoryPreferenceStore(hasSeenTour: false),
                notifier: NoNotifier(),
            ))
            app.send(.start)
            let tour = try #require(app.tour)
            for page in TourPage.allCases {
                #expect(tour.state.page == page)
                try await draw("tour-\(page.rawValue)", Self.phone, TourView(store: Store.of(tour)))
                tour.send(.next)
            }
        }

        @Test func messages() async throws {
            let app = AppModel(services: AppServices(
                store: MemorySessionStore(), notifier: NoNotifier(isPermitted: true),
            ))
            app.send(.start)
            app.connection?.send(.startDemo)
            for _ in 0 ..< 200 where app.main == nil {
                try await Task.sleep(for: .milliseconds(20))
            }
            let settings = try #require(app.main?.settings)
            settings.send(.setMessages(true))
            settings.send(.setQuiet(QuietHours()))
            try await draw(
                "settings-messages", CGSize(width: 393, height: 1100), SettingsView(store: Store.of(settings)) {},
            )
            #expect(settings.state.quiet == QuietHours())
            app.close()
        }

        struct NoNotifier: PrintNotifier {
            var isPermitted = false
            let isSandbox = true

            func authorize() async -> Bool {
                isPermitted
            }

            func deviceToken() async -> String? {
                nil
            }
        }

        /// Prices with a currency, and the answers of Siri.
        @Test func words() async throws {
            let before = Texts.language
            defer { Texts.select(before) }
            Texts.select(.russian)
            #expect(Words.money(3.5, "EUR") == "3,50\u{00A0}€")
            #expect(Words.money(12, "KZT") == "12\u{00A0}₸")
            #expect(Words.money(12345.6, "XYZ") == "12346\u{00A0}XYZ")
            #expect(Words.money(0.05, nil) == "0,05")
            let app = try await demo()
            let printers = try #require(app.main?.printers.state.printers)
            let report = Speech.report(printers)
            #expect(report.contains("Spiral vase, принтер Workshop: 46 %, закончит в"))
            #expect(report.contains("Parts box, принтер Office: на паузе"))
            #expect(Speech.report([]) == "Сейчас ничего не печатается.")
            #expect(Speech.refusal(PrinterRemote.Failure.notPossible(printer: "Studio")).hasPrefix("Studio"))
            let spools = [
                Spool(id: 1, material: "PETG", usedGrams: 200),
                Spool(id: 2, material: "PETG", usedGrams: 600),
            ]
            #expect(Speech.stock(.init(spools: spools)) == "Осталось филамента: 1,2 кг. Катушек: 2.")
            #expect(Speech.found(.init(prints: [], isPartial: true)) == "Среди последних печатей такой нет.")
            app.close()
        }
    }
#endif
