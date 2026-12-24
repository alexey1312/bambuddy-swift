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

    func testConnection() throws {
        try audit("connection")
    }

    /// An activity from an earlier start gives its token during the start. The app must not stop at that moment.
    func testStarts() {
        tap("Try the demo")
        XCTAssertTrue(app.tabBars.buttons["Queue"].waitForExistence(timeout: 10))
        for number in 1 ... 12 {
            app.launch()
            XCTAssertTrue(app.buttons["Try the demo"].waitForExistence(timeout: 10), "start \(number)")
            tap("Try the demo")
            XCTAssertTrue(app.tabBars.buttons["Queue"].waitForExistence(timeout: 10), "start \(number)")
        }
    }

    func testSections() throws {
        tap("Try the demo")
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
        tap("Try the demo")
        app.staticTexts["Studio"].firstMatch.tap()
        try audit("printer")
        app.swipeUp()
        try audit("printer-end")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maintenance'")).firstMatch.tap()
        try audit("maintenance")
    }

    func testSettings() throws {
        tap("Try the demo")
        tap("Settings")
        try audit("settings")
    }
}
