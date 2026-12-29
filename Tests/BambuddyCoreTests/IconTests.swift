@testable import BambuddyCore
import Testing

/// The icons of a phone. The system can refuse a change.
@MainActor
private final class PhoneIcons: IconSwitch {
    struct Refusal: Error {}

    var icon = AppIcon.paper
    var refuses = false
    private(set) var changes: [AppIcon] = []

    func current() -> AppIcon {
        icon
    }

    func set(_ icon: AppIcon) async throws {
        changes.append(icon)
        await Task.yield()
        if refuses {
            throw Refusal()
        }
        self.icon = icon
    }
}

extension BehaviorTests {
    @MainActor
    @Suite("Icon of the app")
    struct IconTests {
        private func phone() async throws -> (Driver, AppModel, PhoneIcons, IconModel) {
            let app = await Driver()
            let icons = PhoneIcons()
            var services = AppServices(transport: app.server, store: app.store, preferences: app.preferences)
            services.icons = icons
            let phone = AppModel(services: services)
            phone.send(.start)
            return try (app, phone, icons, #require(phone.main?.settings.icon))
        }

        @Test("Each icon is in one group")
        func groups() {
            #expect(Set(AppIcon.everyday + AppIcon.holidays) == Set(AppIcon.allCases))
            #expect(AppIcon.everyday.count + AppIcon.holidays.count == AppIcon.allCases.count)
        }

        @Test("The settings show the icon that the system has")
        func current() async throws {
            let (app, phone, _, icon) = try await phone()
            phone.main?.send(.openSettings)
            await app.until("the icon is known") { icon.state.selected == .paper }
            #expect(!icon.state.isOpen)
            phone.close()
        }

        @Test("A selection changes the icon one time")
        func select() async throws {
            let (app, phone, icons, icon) = try await phone()
            icon.send(.open)
            icon.send(.select(.paper))
            #expect(icon.state.pending == nil)
            icon.send(.select(.newYearTree))
            icon.send(.select(.easter))
            #expect(icon.state.pending == .newYearTree)
            await app.until("the icon is new") { icon.state.selected == .newYearTree }
            #expect(icon.state.pending == nil && icon.state.refused == nil)
            #expect(icons.changes == [.newYearTree])
            phone.close()
        }

        @Test("A refused change keeps the icon, and a second attempt can pass")
        func refusal() async throws {
            let (app, phone, icons, icon) = try await phone()
            icons.refuses = true
            icon.send(.open)
            icon.send(.select(.carbon))
            await app.until("the refusal is there") { icon.state.refused == .carbon }
            #expect(icon.state.selected == .paper && icon.state.pending == nil)
            icon.send(.closeError)
            #expect(icon.state.refused == nil)
            icon.send(.retry)
            #expect(icon.state.pending == nil)
            icon.send(.select(.carbon))
            await app.until("the refusal is there again") { icon.state.refused == .carbon }
            icons.refuses = false
            icon.send(.retry)
            #expect(icon.state.refused == nil && icon.state.pending == .carbon)
            await app.until("the icon is new") { icon.state.selected == .carbon }
            phone.close()
        }

        @Test("The menu of the icon opens the page over the settings")
        func place() async throws {
            let (app, phone, _, icon) = try await phone()
            let section = phone.main?.state.section
            phone.send(.openPlace(.icon))
            await app.until("the page is open") { phone.main?.state.isSettingsOpen == true && icon.state.isOpen }
            #expect(phone.main?.state.section == section)
            phone.send(.openPlace(.queue))
            await app.until("the queue is open") { phone.main?.state.section == .queue }
            #expect(phone.main?.state.isSettingsOpen == false && !icon.state.isOpen)
            phone.close()
        }

        @Test("A platform with one icon has no page")
        func none() async {
            let app = await Driver()
            #expect(app.app.main?.settings.icon == nil)
            app.app.send(.openPlace(.icon))
            #expect(app.app.main?.state.isSettingsOpen == false)
        }
    }
}
