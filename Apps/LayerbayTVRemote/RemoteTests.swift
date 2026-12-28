import XCTest

/// Goes through the Apple TV app with the buttons of the remote and checks the place of the focus.
@MainActor
final class RemoteTests: XCTestCase {
    private var app = XCUIApplication()
    private let remote = XCUIRemote.shared

    override func setUp() async throws {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    private func press(_ button: XCUIRemote.Button) {
        remote.press(button)
        usleep(900_000)
    }

    private func expectFocus(_ text: String, _ step: String, line: UInt = #line) {
        let focused = app.descendants(matching: .any).matching(
            NSPredicate(format: "hasFocus == true AND label CONTAINS %@", text),
        ).firstMatch
        let isFocused = focused.waitForExistence(timeout: 6)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = step
        picture.lifetime = .keepAlways
        add(picture)
        let current = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true"))
            .allElementsBoundByIndex.map(\.label)
        print("REMOTE|\(step)|\(isFocused ? "ok" : "WRONG")|\(current)")
        XCTAssertTrue(isFocused, "\(step): the focus is on \(current)", line: line)
    }

    func testConnection() {
        expectFocus("Try the demo", "connection")
        press(.right)
        expectFocus("Enter the address", "connection-right")
        press(.select)
        expectFocus("Server address", "form")
        press(.menu)
        expectFocus("Enter the address", "form-closed")
    }

    func testWallAndPrinter() {
        expectFocus("Try the demo", "start")
        press(.select)
        expectFocus("Office", "wall")
        press(.up)
        expectFocus("Settings", "wall-up")
        press(.down)
        press(.left)
        expectFocus("Office", "wall-down")
        press(.right)
        expectFocus("Workshop", "wall-right")
        press(.down)
        expectFocus("Studio", "wall-right-down")
        press(.up)
        press(.select)
        expectFocus("Camera", "printer")
        press(.down)
        expectFocus("Pause", "printer-down")
        press(.right)
        expectFocus("Stop", "printer-right")
        press(.select)
        XCTAssertTrue(app.buttons["Continue printing"].waitForExistence(timeout: 5), "a stop has a question")
        expectFocus("Continue printing", "stop")
        press(.menu)
        press(.up)
        expectFocus("Camera", "printer-up")
        press(.select)
        sleep(1)
        expectFocus("Workshop", "camera-large")
        let camera = app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch
        let screen = app.windows.firstMatch.frame
        // The frame also has the parts of the picture that the screen cuts off.
        XCTAssertTrue(camera.frame.contains(screen), "the camera fills the screen: \(camera.frame) in \(screen)")
        press(.menu)
        expectFocus("Camera", "camera-closed")
        press(.menu)
        expectFocus("Workshop", "wall-again")
    }

    func testSettings() {
        expectFocus("Try the demo", "settings-start")
        press(.select)
        expectFocus("Office", "settings-wall")
        press(.up)
        press(.select)
        expectFocus("Language of the system", "settings")
        for _ in 0 ..< 4 {
            press(.down)
        }
        expectFocus("End the demo", "settings-end")
        press(.menu)
        expectFocus("Settings", "settings-closed")
    }
}
