import XCTest

/// The profiles of a printer can have long names. A menu shows the selected name with all its lines.
@MainActor
final class LongNameTests: XCTestCase {
    private var app = XCUIApplication()

    func testProfiles() {
        openSlice(textSize: "UICTContentSizeCategoryL")
        checkProfiles("large")
    }

    func testProfilesWithLargeText() {
        openSlice(textSize: "UICTContentSizeCategoryAccessibilityXL")
        checkProfiles("accessibility")
    }

    private func openSlice(textSize: String) {
        app.launchArguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-UIPreferredContentSizeCategoryName", textSize,
        ]
        app.launch()
        if app.buttons["Skip"].waitForExistence(timeout: 5) {
            app.buttons["Skip"].tap()
        }
        tap(app.buttons["Try the demo"])
        tap(app.tabBars.buttons["Models"])
        for name in ["Home", "Desk organizer"] {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "no \(name)")
            show(row)
            tap(row)
        }
        tap(app.buttons["Slice"])
        // The page of the file stays behind the sheet and has the same button.
        let slices = app.buttons.matching(identifier: "Slice")
        XCTAssertTrue(slices.element(boundBy: 1).waitForExistence(timeout: 10), "no slicer")
        sleep(1)
        slices.allElementsBoundByIndex.last { $0.isHittable }?.tap()
        tap(menu("Bambu Lab"))
        tap(app.buttons["Bambu Lab H3C 0.2 nozzle"])
    }

    private func checkProfiles(_ size: String) {
        for name in [
            "Bambu Lab H3C 0.2 nozzle", "0.10mm High Quality @BBL H3C 0.2 nozzle",
            "Bambu PLA Basic @BBL H3C 0.2 nozzle", "Bambu PETG HF @BBL H3C 0.2 nozzle",
        ] {
            let button = menu(name)
            XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(name)")
            show(button)
            let frame = button.frame
            let needed = height(of: name, width: frame.width)
            XCTAssertGreaterThanOrEqual(frame.height, needed, "\(name) has \(frame), and it needs \(needed)")
            let picture = XCTAttachment(screenshot: app.screenshot())
            picture.name = "\(size)-\(name)"
            picture.lifetime = .keepAlways
            add(picture)
        }
    }

    /// The height of the complete text in this width.
    private func height(of text: String, width: Double) -> Double {
        let size = app.launchArguments.last.map(UIContentSizeCategory.init(rawValue:)) ?? .large
        let font = UIFont.preferredFont(
            forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: size),
        )
        return (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
            attributes: [.font: font], context: nil,
        ).height.rounded(.down)
    }

    /// The button of a menu has the selected value in its value or in its label.
    private func menu(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", text, text)).firstMatch
    }

    private func show(_ element: XCUIElement) {
        for _ in 0 ..< 6 where element.frame.maxY > app.frame.height * 0.8 {
            app.swipeUp(velocity: .slow)
        }
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "no \(element)")
        element.tap()
    }
}
