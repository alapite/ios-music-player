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
        let current = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "player.track", "Open Road")
        ).firstMatch
        XCTAssertTrue(current.waitForExistence(timeout: 5))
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

    func testAlbumPlaysInDiscOrder() {
        let app = launchDemo()
        openCollection("Northbound", in: "Albums", app: app)
        let play = app.buttons["collection.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Disc 1"].exists)
        XCTAssertTrue(app.staticTexts["Disc 2"].exists)
        capture("Multi-disc album")
        play.tap()
        app.tabBars.buttons["Queue"].tap()
        XCTAssertTrue(app.staticTexts["Night Drive"].firstMatch.waitForExistence(timeout: 5))
        let next = app.buttons["Next Track"].firstMatch
        next.tap()
        XCTAssertTrue(app.staticTexts["Open Road"].firstMatch.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.staticTexts["Morning Light"].firstMatch.waitForExistence(timeout: 5))
    }

    func testSecondCopyPlaysSuffix() {
        let app = launchDemo()
        openCollection("Evening Drive", in: "Playlists", app: app)
        let second = app.buttons["song.playlist:evening-drive:2"]
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        let more = app.buttons["song.more.playlist:evening-drive:2"]
        XCTAssertTrue(more.exists)
        more.tap()
        let album = app.buttons["Go to Album"]
        XCTAssertTrue(album.waitForExistence(timeout: 5))
        album.tap()
        let albumBar = app.navigationBars["Northbound"]
        XCTAssertTrue(albumBar.waitForExistence(timeout: 5))
        albumBar.buttons.firstMatch.tap()
        XCTAssertFalse(app.buttons["Next Track"].exists)
        second.tap()

        app.tabBars.buttons["Queue"].tap()
        XCTAssertEqual(app.staticTexts["queue.submission"].label, "Last play order")
        XCTAssertTrue(app.staticTexts["2 songs"].exists)
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Coast Road")).firstMatch.exists)
        app.buttons["Next Track"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Harbour Lights"].firstMatch.waitForExistence(timeout: 5))
    }

    func testScopedShufflePreservesPlaylist() {
        let app = launchDemo()
        openCollection("Evening Drive", in: "Playlists", app: app)
        let first = app.buttons["song.playlist:evening-drive:0"]
        let second = app.buttons["song.playlist:evening-drive:2"]
        let shuffle = app.buttons["collection.shuffle"]
        XCTAssertTrue(shuffle.waitForExistence(timeout: 5))
        XCTAssertTrue(first.exists)
        XCTAssertTrue(second.exists)
        capture("Evening Drive playlist")
        shuffle.tap()
        app.tabBars.buttons["Queue"].tap()
        XCTAssertEqual(app.staticTexts["queue.submission"].label, "Last shuffle")
        XCTAssertTrue(app.staticTexts["4 songs"].exists)
        XCTAssertTrue(app.staticTexts["Harbour Lights"].firstMatch.waitForExistence(timeout: 5))
        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(second.exists)
        XCTAssertLessThan(first.frame.minY, second.frame.minY)
    }

    func testUnavailableRowCannotSubmit() {
        let app = launchDemo()
        openCollection("Evening Drive", in: "Playlists", app: app)
        let unavailable = app.buttons["song.playlist:evening-drive:3"]
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        XCTAssertFalse(unavailable.isEnabled)
        XCTAssertTrue(app.staticTexts["1 unavailable"].exists)
        app.tabBars.buttons["Queue"].tap()
        XCTAssertTrue(app.staticTexts["No order submitted yet"].exists)
    }

    func testEmptyPlaylistAndSameNamedArtists() {
        let app = launchDemo()
        openCollection("Empty Playlist", in: "Playlists", app: app)
        XCTAssertTrue(app.staticTexts["Empty Collection"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["collection.play"].isEnabled)
        app.navigationBars["Empty Playlist"].buttons.firstMatch.tap()
        app.navigationBars["Playlists"].buttons.firstMatch.tap()
        app.buttons["Artists"].tap()
        let artists = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Mira"))
        XCTAssertTrue(artists.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(artists.count, 2)
    }

    private func openCollection(_ name: String, in kind: String, app: XCUIApplication) {
        let category = app.buttons[kind]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        let collection = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(collection.waitForExistence(timeout: 5))
        collection.tap()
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
