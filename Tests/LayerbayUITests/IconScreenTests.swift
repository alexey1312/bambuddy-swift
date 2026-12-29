#if os(macOS)
    import AppKit
    @testable import BambuddyCore
    import LayerbayDesign
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    private struct TestIcons: IconSwitch {
        struct Refusal: Error {}

        func current() -> AppIcon {
            .newYearTree
        }

        func set(_: AppIcon) async throws {
            throw Refusal()
        }
    }

    extension ScreenTests {
        /// The pictures are in the app, and this test runs without the app.
        nonisolated static let icons = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../Apps/Layerbay/Assets.xcassets").standardizedFileURL

        nonisolated static let iconPicture: @Sendable (AppIcon) -> Image = { icon in
            let file = icons.appending(path: "Icon-\(icon.rawValue).imageset/light.png")
            return NSImage(contentsOf: file).map(Image.init(nsImage:)) ?? Image(systemName: "questionmark")
        }

        @Test func iconPage() async throws {
            for icon in AppIcon.allCases {
                let folder = Self.icons.appending(path: "Icon-\(icon.rawValue).imageset")
                for name in ["light.png", "dark.png"] {
                    #expect(NSImage(contentsOf: folder.appending(path: name)) != nil, "\(icon) has no \(name)")
                }
            }
            var services = AppServices(store: MemorySessionStore())
            services.icons = TestIcons()
            let app = AppModel(services: services)
            app.send(.start)
            app.connection?.send(.startDemo)
            for _ in 0 ..< 200 where app.main == nil {
                try await Task.sleep(for: .milliseconds(20))
            }
            let main = try #require(app.main)
            let icon = try #require(main.settings.icon)
            icon.receive(.appeared)
            let store = IconStore.of(icon)
            try await draw(
                "settings-icon", Self.phone,
                SettingsView(store: Store.of(main.settings), icon: icon) {}.environment(
                    \.iconPicture,
                    Self.iconPicture,
                ),
            )
            let page = IconPage(store: store).environment(\.iconPicture, Self.iconPicture)
            try await draw("icons", CGSize(width: 393, height: 1000), page)
            try await draw("icons-wide", CGSize(width: 740, height: 800), page)
            icon.send(.select(.easter))
            for _ in 0 ..< 200 where icon.state.refused == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(icon.state.refused == .easter)
            try await draw("icons-refused", Self.phone, page)
            try await draw(
                "icons-large", CGSize(width: 393, height: 1500), page.environment(\.dynamicTypeSize, .accessibility2),
            )
            app.close()
        }
    }
#endif
