#if os(macOS)
    @testable import BambuddyCore
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    extension ScreenTests {
        @Test func menuBar() async throws {
            let app = try await demo()
            let size = CGSize(width: MenuBarPanel.width, height: 300)
            try await draw("menu-bar", size, MenuBarPanel(app) {})
            // The menu bar uses only the shape.
            #expect(MenuBarIcon.plain.isTemplate)
            #expect(MenuBarIcon.marked.isTemplate)
            let icons = HStack(spacing: 24) {
                Image(nsImage: MenuBarIcon.plain).resizable().frame(width: 72, height: 72)
                Image(nsImage: MenuBarIcon.marked).resizable().frame(width: 72, height: 72)
                Image(nsImage: MenuBarIcon.plain)
                Image(nsImage: MenuBarIcon.marked)
                MenuBarLabel(app)
            }
            try await draw("menu-bar-icon", CGSize(width: 320, height: 100), icons)
        }
    }
#endif
