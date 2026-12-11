import XCTest

@MainActor
final class MusicPlayerUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testDemoLaunchesWithoutPrompt() {
        let app = launchDemo()
        XCTAssertTrue(app.buttons["library.shuffle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        capture("Library")
    }

    func launchDemo(_ modifiers: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demoLibrary", "-demoReverseOrder"] + modifiers
        app.launch()
        return app
    }

    func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
