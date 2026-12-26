import XCTest

@MainActor
final class TurniereUITests: XCTestCase {
    private func openDemoTournament(_ app: XCUIApplication) {
        // A label can exist during a list transition before its row accepts taps.
        let row = app.cells.containing(.staticText, identifier: "Sommercup").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertTrue(row.wait(for: \.isHittable, toEqual: true, timeout: 10))
        row.tap()
        XCTAssertTrue(app.buttons["choose-team"].waitForExistence(timeout: 10))
    }

    private func launchJourney(bracket: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--reset-demo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if bracket { app.launchArguments.append("--demo-bracket") }
        app.launch()
        return app
    }

    private func back(in app: XCUIApplication, from title: String) {
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        // Back is the leading system button. Done would dismiss the whole sheet.
        bar.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
    }

    func testFindTournamentAndReturnToFilteredTeams() {
        let app = launchJourney()
        defer { app.terminate() }
        app.buttons["My tournaments"].firstMatch.tap()
        let find = app.buttons["find-tournament"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        if !find.isHittable { app.swipeUp() }
        find.tap()
        openDemoTournament(app)
        app.buttons["open-teams"].tap()
        let search = app.searchFields["Search teams"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Gold")
        XCTAssertTrue(app.buttons["team-1"].waitForNonExistence(timeout: 5))
        app.buttons["team-2"].tap()
        let group = app.buttons["team-group-1"]
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        group.tap()
        XCTAssertTrue(app.buttons["standing-2"].waitForExistence(timeout: 5))
        back(in: app, from: "Groups")
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        back(in: app, from: "Team matches")
        XCTAssertTrue(app.buttons["team-2"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["team-1"].exists)
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "Gold")
        // Compact widths restore active search on Back. Close ends search
        // before the navigation bar offers the sheet's Done action again.
        let done = app.buttons["Done"]
        if !done.exists {
            let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "Cancel"])).firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            close.tap()
            XCTAssertTrue(app.buttons["team-1"].waitForExistence(timeout: 5))
        }
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(app.buttons["team-2"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["open-teams"].isHittable)
        XCTAssertFalse(app.buttons["All team matches"].exists)
    }

    func testMatchReturnsThroughGroupToSchedule() {
        let app = launchJourney(bracket: true)
        defer { app.terminate() }
        openDemoTournament(app)
        let schedule = app.buttons["open-schedule"]
        XCTAssertTrue(schedule.waitForExistence(timeout: 5))
        if !schedule.isHittable { app.swipeUp() }
        schedule.tap()
        let first = app.buttons["match-1"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        XCTAssertTrue(app.buttons["standing-1"].waitForExistence(timeout: 5))
        app.buttons["group-grid"].tap()
        app.buttons["group-2"].tap()
        let advance = app.buttons["advance-5"]
        XCTAssertTrue(advance.waitForExistence(timeout: 5))
        if !advance.isHittable { app.swipeUp() }
        advance.tap()
        XCTAssertTrue(app.staticTexts["focused-11"].waitForExistence(timeout: 5))
        back(in: app, from: "Playoffs")
        XCTAssertTrue(app.buttons["standing-5"].waitForExistence(timeout: 5))
        back(in: app, from: "Groups")
        XCTAssertTrue(app.navigationBars["Matches"].waitForExistence(timeout: 5))
        XCTAssertTrue(first.isHittable)
        app.buttons["Done"].tap()
        XCTAssertTrue(schedule.waitForExistence(timeout: 5))
    }

    func testCancelSignInReturnsToProposalsAndOverview() {
        let app = launchJourney()
        defer { app.terminate() }
        openDemoTournament(app)
        app.buttons["open-proposals"].tap()
        app.buttons["Sign in"].tap()
        let email = app.textFields["account-email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(email.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sign in"].exists)
        back(in: app, from: "Score proposals")
        XCTAssertTrue(app.buttons["open-proposals"].waitForExistence(timeout: 5))
    }

    func testEnglishLightAndDarkAppearance() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-appearance", "light"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Your tournament. Your team."].waitForExistence(timeout: 10))
        app.buttons["Settings"].tap()
        let privacy = app.descendants(matching: .any)["privacy-link"].firstMatch
        for _ in 0..<5 {
            if privacy.exists && privacy.isHittable { break }
            app.swipeUp()
        }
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

    func testPlayerProposalsKeepOfficialScoreSeparate() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "-server", "production", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        openDemoTournament(app)
        app.buttons["open-proposals"].tap()
        app.buttons["Sign in"].tap()
        app.textFields["account-email"].tap()
        app.textFields["account-email"].typeText("player@example.test")
        app.secureTextFields["account-password"].tap()
        app.secureTextFields["account-password"].typeText("password")
        app.buttons["account-sign-in"].tap()
        let first = app.textFields["proposal-score-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["proposal-submit"].isEnabled)
        first.tap(); first.typeText("7")
        let second = app.textFields["proposal-score-2"]
        second.tap(); second.typeText("10")
        app.swipeUp()
        app.buttons["proposal-submit"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["proposal-locked"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["proposal-submit"].exists)
        app.swipeDown()
        let official = app.descendants(matching: .any)["proposal-official-1"].firstMatch
        XCTAssertTrue(official.waitForExistence(timeout: 5))
        XCTAssertEqual(official.value as? String, "0")
        capture(app, name: "en-player-agreement")
    }

    func testFavoriteHasCourtAndOwnStandings() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "-server", "production", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        openDemoTournament(app)
        app.buttons["choose-team"].tap()
        app.buttons["team-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["favorite-court"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["favorite-standings"].tap()
        XCTAssertTrue(app.buttons["standing-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["standing-1"].label.contains("6 pts"))
        capture(app, name: "en-favorite-table")
    }

    func testSavedSignInNudgeDismissalPersists() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-server", "beta"]
        app.launch()
        app.buttons["My tournaments"].firstMatch.tap()
        let signIn = app.buttons["saved-sign-in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        signIn.tap()
        XCTAssertTrue(app.textFields["account-email"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        app.buttons["dismiss-account-nudge"].tap()
        XCTAssertFalse(signIn.exists)
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-demo" }
        app.launch()
        app.buttons["My tournaments"].firstMatch.tap()
        XCTAssertFalse(app.buttons["saved-sign-in"].exists)
        app.buttons["Discover"].firstMatch.tap()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Player account"].waitForExistence(timeout: 5))
        // Old persisted/launch server preferences cannot redirect the public app.
        XCTAssertEqual(app.staticTexts["account-environment"].label, "turnie.re — Production")
    }

    private func settingsVersion(_ app: XCUIApplication) -> XCUIElement {
        let settings = app.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let version = app.descendants(matching: .any)["app-version"].firstMatch
        for _ in 0..<4 {
            if version.exists && version.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        return version
    }

    func testBackendSwitchRequiresThreeTapsAndIsIgnoredByStoreInstalls() {
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--demo", "--reset-demo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let version = settingsVersion(app)
        let url = app.textFields["backend-url"]
        version.doubleTap()
        XCTAssertFalse(url.waitForExistence(timeout: 1))
        version.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        XCTAssertTrue(url.waitForExistence(timeout: 5))
        XCTAssertEqual(url.value as? String, "https://beta.api.turnie.re")
        app.buttons["backend-apply"].tap()
        let beta = app.staticTexts["beta.turnie.re — Testing"].firstMatch
        XCTAssertTrue(beta.waitForExistence(timeout: 5))
        app.terminate()

        app.launchArguments.removeAll { $0 == "--reset-demo" }
        app.launchArguments.append("--simulate-store")
        app.launch()
        let storeVersion = settingsVersion(app)
        XCTAssertEqual(app.staticTexts["account-environment"].label, "turnie.re — Production")
        storeVersion.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        XCTAssertFalse(url.waitForExistence(timeout: 1))
        app.terminate()

        app.launchArguments.removeAll { $0 == "--simulate-store" }
        app.launch()
        XCTAssertTrue(beta.waitForExistence(timeout: 5))
        settingsVersion(app).tap(withNumberOfTaps: 3, numberOfTouches: 1)
        let restore = app.buttons["backend-restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        if !restore.isHittable { app.swipeUp() }
        restore.tap()
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        XCTAssertFalse(beta.exists)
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
