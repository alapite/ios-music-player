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

    func testShuffleKeepsSearchAndScroll() {
        let app = launchDemo(["-demoLarge"])
        let songs = app.buttons["library.songs"]
        XCTAssertTrue(songs.waitForExistence(timeout: 5))
        songs.tap()

        let field = app.textFields["songs.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Studio Track")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "song.demo-"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        let list = app.scrollViews["songs.list"]
        XCTAssertTrue(list.exists)
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.48))
        let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24))
        for _ in 0..<2 { start.press(forDuration: 0.05, thenDragTo: end) }
        let visible = rows.allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertFalse(visible.isEmpty)
        let anchor = visible[visible.count / 2].identifier

        app.navigationBars["Songs"].buttons.firstMatch.tap()
        app.buttons["library.shuffle"].tap()
        songs.tap()

        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Studio Track")
        let restored = app.buttons[anchor]
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: restored)
        XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: 5), .completed)
        capture("Songs browse position")
    }

    func testSearchPlaysOnlyVisibleSongs() {
        let app = launchDemo()
        let search = app.tabBars.buttons["Search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Road")

        let coast = app.buttons["song.coast-road"]
        XCTAssertTrue(coast.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["song.open-road"].exists)
        XCTAssertFalse(app.buttons["song.morning-light"].exists)
        capture("Grouped search results")
        coast.tap()

        let close = app.buttons["Close"].firstMatch
        if close.isHittable { close.tap() }
        let next = app.buttons["Next Track"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.staticTexts["Open Road"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Morning Light"].exists)
    }

    func testLastShuffleIsNotLabelledUpNext() {
        let app = launchDemo()
        let shuffle = app.buttons["library.shuffle"]
        XCTAssertTrue(shuffle.waitForExistence(timeout: 5))
        shuffle.tap()
        app.tabBars.buttons["Queue"].tap()

        let submission = app.staticTexts["queue.submission"]
        XCTAssertTrue(submission.waitForExistence(timeout: 5))
        XCTAssertEqual(submission.label, "Last shuffle")
        XCTAssertTrue(app.staticTexts["Now Playing"].exists)
        XCTAssertTrue(app.staticTexts["This is the order sent to Music. Changes made later aren’t shown."].exists)
        XCTAssertFalse(app.staticTexts["Up Next"].exists)
        capture("Queue and last submission")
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
