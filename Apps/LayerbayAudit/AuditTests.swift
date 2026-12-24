import XCTest

/// Examines each section of the demo with the accessibility audit of Apple.
/// Each finding is a line with the word AUDIT in the log. A person decides about it.
@MainActor
final class AuditTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    private func audit(_ screen: String) throws {
        sleep(2)
        try app.performAccessibilityAudit { issue in
            let element = issue.element.map { "\($0.elementType.rawValue) \($0.label) \($0.frame)" } ?? "no element"
            print("AUDIT|\(screen)|\(issue.auditType.rawValue)|\(issue.compactDescription)|\(element)")
            return true
        }
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = screen
        picture.lifetime = .keepAlways
        add(picture)
        print("AUDIT-END|\(screen)")
    }

    private func tap(_ name: String) {
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(name)")
        button.tap()
    }

    /// Only the first start shows the tour.
    private func skipTour() {
        let skip = app.buttons["Skip"]
        if skip.waitForExistence(timeout: 5) {
            skip.tap()
        }
    }

    private func openDemo() {
        skipTour()
        tap("Try the demo")
    }

    /// The settings open the tour again, so this test does not depend on the first start.
    func testTour() throws {
        openDemo()
        tap("Settings")
        tap("Tour of the app")
        for page in ["welcome", "models", "queue", "printers", "filament", "history", "outside"] {
            try audit("tour-\(page)")
            tap(page == "welcome" ? "Show me" : page == "outside" ? "Done" : "Next")
        }
        XCTAssertTrue(app.tabBars.buttons["Queue"].waitForExistence(timeout: 10))
    }

    func testConnection() throws {
        skipTour()
        try audit("connection")
    }

    /// An activity from an earlier start gives its token during the start. The app must not stop at that moment.
    func testStarts() {
        openDemo()
        XCTAssertTrue(app.tabBars.buttons["Queue"].waitForExistence(timeout: 10))
        for number in 1 ... 12 {
            app.launch()
            openDemo()
            XCTAssertTrue(app.tabBars.buttons["Queue"].waitForExistence(timeout: 10), "start \(number)")
        }
    }

    func testSections() throws {
        openDemo()
        try audit("printers")
        for section in ["Queue", "Models", "History", "Filament"] {
            app.tabBars.buttons[section].tap()
            try audit(section)
        }
        app.buttons["New spool"].tap()
        try audit("spool")
        app.swipeUp()
        try audit("spool-end")
        app.swipeUp()
        tap("Cancel")
        app.tabBars.buttons["History"].tap()
        tap("Statistics")
        try audit("statistics")
    }

    func testPrinter() throws {
        openDemo()
        app.staticTexts["Studio"].firstMatch.tap()
        try audit("printer")
        app.swipeUp()
        try audit("printer-end")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maintenance'")).firstMatch.tap()
        try audit("maintenance")
    }

    func testSettings() throws {
        openDemo()
        tap("Settings")
        try audit("settings")
    }
}
