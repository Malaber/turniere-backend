import XCTest

@MainActor
final class TurniereUITests: XCTestCase {
    private func openDemoTournament(_ app: XCUIApplication) {
        // Discovery loads asynchronously after launch. Resolve the row before
        // asking XCTest to synthesize a tap, including after sheet dismissal.
        let tournament = app.staticTexts["Sommercup"].firstMatch
        XCTAssertTrue(tournament.waitForExistence(timeout: 15))
        tournament.tap()
        XCTAssertTrue(app.buttons["choose-team"].waitForExistence(timeout: 10))
    }

    func testEnglishLightAndDarkAppearance() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-appearance", "light"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Your tournament. Your team."].waitForExistence(timeout: 10))
        app.buttons["Settings"].tap()
        let privacy = app.descendants(matching: .any)["privacy-link"].firstMatch
        XCTAssertTrue(privacy.waitForExistence(timeout: 5))
        XCTAssertEqual(privacy.label, "Privacy")
        app.buttons["Done"].tap()
        XCTAssertTrue(privacy.waitForNonExistence(timeout: 5))
        openDemoTournament(app)
        app.buttons["choose-team"].tap()
        app.buttons["team-1"].tap()
        XCTAssertTrue(app.buttons["All team matches"].waitForExistence(timeout: 5))
        app.buttons["All team matches"].tap()
        XCTAssertTrue(app.buttons["Change team"].waitForExistence(timeout: 5))
        capture(app, name: "en-team-light")
        app.buttons["Done"].tap()
        app.terminate()
        app.launchArguments = ["--demo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-appearance", "dark"]
        app.launch()
        openDemoTournament(app)
        app.segmentedControls.buttons["Groups"].tap()
        XCTAssertTrue(app.buttons["standing-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["standing-1"].label.contains("6 pts"))
        capture(app, name: "en-standings-dark")
    }

    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testFavoriteSurvivesRelaunchAndStandingsRender() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance", "light"]
        app.launch()
        openDemoTournament(app)
        app.buttons["choose-team"].tap()
        app.buttons["team-1"].tap()
        XCTAssertTrue(app.buttons["Alle Teamspiele"].waitForExistence(timeout: 5))
        app.buttons["Alle Teamspiele"].tap()
        XCTAssertTrue(app.buttons["Team wechseln"].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "favorite-team"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.buttons["Fertig"].tap()
        app.segmentedControls.buttons["Gruppen"].tap()
        XCTAssertTrue(app.buttons["standing-1"].waitForExistence(timeout: 5))
        capture(app, name: "de-standings-online")
        app.terminate()
        app.launchArguments = ["--demo", "--demo-offline", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance", "light"]
        app.launch()
        app.buttons["Meine Turniere"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Blau-Weiß"].firstMatch.waitForExistence(timeout: 5))
        openDemoTournament(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Gespeicherter Stand wird angezeigt")).firstMatch.waitForExistence(timeout: 10))
        app.segmentedControls.buttons["Gruppen"].tap()
        XCTAssertTrue(app.buttons["standing-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["standing-1"].label.contains("6 Pkt."))
        let table = XCTAttachment(screenshot: app.screenshot())
        table.name = "standings"
        table.lifetime = .keepAlways
        add(table)
    }

    func testPlayoffBracketAndGroupNavigation() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "--demo-bracket", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        openDemoTournament(app)
        XCTAssertTrue(app.buttons["winner"].waitForExistence(timeout: 5))
        app.buttons["winner"].tap()
        XCTAssertTrue(app.buttons["branch-11"].waitForExistence(timeout: 5))
        app.buttons["branch-11"].tap()
        XCTAssertTrue(app.staticTexts["focused-11"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["branch-13"].exists)
        app.buttons["branch-14"].tap()
        XCTAssertTrue(app.staticTexts["focused-14"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["Gruppen"].tap()
        app.buttons["group-grid"].tap()
        app.buttons["group-2"].tap()
        XCTAssertTrue(app.buttons["standing-4"].waitForExistence(timeout: 5))
        app.buttons["previous-group"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["decider-4"].firstMatch.waitForExistence(timeout: 5))
    }

    func testInvalidCodeAndMissingTournament() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "-AppleLanguages", "(de)"]
        app.launch()
        app.buttons["open-tournament"].tap()
        XCTAssertTrue(app.staticTexts["Bitte einen sechsstelligen Turniercode oder einen turnie.re-Turnierlink eingeben."].exists)
        app.textFields["tournament-code"].tap()
        app.textFields["tournament-code"].typeText("bad404")
        app.buttons["open-tournament"].tap()
        XCTAssertTrue(app.staticTexts["Turnier nicht geladen"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Erneut versuchen"].exists)
    }
}
