#if os(macOS)
    import AppKit
    import BambuddyAPI
    import BambuddyCore
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    /// Opens the menu of the cards with the right button of a mouse, as a person on a Mac does.
    @MainActor
    @Suite(.serialized)
    struct FileMenuTests {
        private func menus(_ host: NSView, _ window: NSWindow) throws -> Set<[String]> {
            var found: Set<[String]> = []
            for x in stride(from: 40.0, to: host.bounds.width, by: 60) {
                for y in stride(from: 20.0, to: host.bounds.height, by: 40) {
                    let point = NSPoint(x: x, y: y)
                    let event = try #require(NSEvent.mouseEvent(
                        with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1,
                    ))
                    guard let menu = host.menu(for: event) ?? host.hitTest(point)?.menu(for: event) else { continue }
                    menu.delegate?.menuNeedsUpdate?(menu); menu.delegate?.menuWillOpen?(menu); menu.update()
                    found.insert(menu.items.map(\.title))
                }
            }
            return found
        }

        @Test("A card has the menu for its file")
        func cards() async throws {
            let app = try await ScreenTests().demo()
            let main = try #require(app.main)
            main.send(.selectSection(.models))
            for _ in 0 ..< 200 where !main.library.state.hasLoaded {
                try await Task.sleep(for: .milliseconds(20))
            }
            let size = ScreenTests.phone
            let host = NSHostingView(
                rootView: ModelsView(main: main, isWide: false).frame(width: size.width, height: size.height),
            )
            let window = NSWindow(
                contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered,
                defer: false,
            )
            window.isReleasedWhenClosed = false
            window.contentView = host
            try await Task.sleep(for: .seconds(1))
            let found = try menus(host, window)
            #expect(found.contains(["Print", "Rename", "Move to the trash"]), "\(found)")
            #expect(found.contains(["Slice", "Rename", "Move to the trash"]), "\(found)")
            window.contentView = nil
            app.close()
        }
    }
#endif
