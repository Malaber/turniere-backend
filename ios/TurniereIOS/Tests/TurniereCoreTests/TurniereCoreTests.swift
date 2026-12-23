import Foundation
import Testing
@testable import TurniereCore

private func fixture() throws -> Tournament {
    let url = Bundle.module.url(forResource: "tournament", withExtension: "json", subdirectory: "Fixtures")!
    return try APIClient.decoder().decode(Tournament.self, from: Data(contentsOf: url))
}

@Test func codeAndLinks() throws {
    #expect(try TournamentCode.parse(" ABC123 \n") == "abc123")
    #expect(try TournamentCode.parse("https://turnie.re/t/11") == "11")
    #expect(try TournamentCode.parse("https://turnie.re/t/abc123/fullscreen?ref=friend") == "abc123")
    for input in ["", "../users", "https://evil.example/t/abc123", "abc12", "https://turnie.re/t/abc12", "https://turnie.re.evil/t/abc123", "https://user:password@turnie.re/t/abc123"] {
        #expect(throws: APIError.invalidCode) { try TournamentCode.parse(input) }
    }
}

@Test func scoresAndFavoriteSchedule() throws {
    let tournament = try fixture()
    #expect(tournament.matches.count == 4)
    #expect(tournament.matches(for: 3).map(\.id) == [2, 3])
    #expect(tournament.nextMatch(for: 1)?.id == 1)
    #expect(tournament.nextMatch(for: 3)?.id == 2)
    let pending = tournament.matches[1]
    #expect(pending.points(for: pending.matchScores[0]) == "–")
    let decider = tournament.matches[3]
    #expect(decider.points(for: decider.matchScores[0]) == "2")
    #expect(tournament.stages[0].groups[0].standings.map(\.position) == [1,2,3])
    #expect(tournament.webURL.absoluteString == "https://turnie.re/t/1")
}

@Test func libraryPersistsFavoriteAndSnapshot() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("library.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    var library = TournamentLibrary()
    library.update(try fixture(), at: Date(timeIntervalSince1970: 42))
    library.favorite(2, in: "abc123")
    library.update(try fixture(), at: Date(timeIntervalSince1970: 43))
    try library.save(to: url)
    var restored = try TournamentLibrary.load(from: url)
    #expect(restored.entries.count == 1)
    #expect(restored.entries[0].favoriteTeamID == 2)
    #expect(restored.entries[0].fetchedAt == Date(timeIntervalSince1970: 43))
    restored.favorite(9999, in: "abc123")
    #expect(restored.entries[0].favoriteTeamID == 2)
    restored.favorite(nil, in: "abc123")
    #expect(restored.entries[0].favoriteTeamID == nil)
    restored.remove("abc123")
    #expect(restored.entries.isEmpty)
    try Data("broken".utf8).write(to: url)
    #expect(throws: (any Error).self) { try TournamentLibrary.load(from: url) }
    #expect(try String(contentsOf: url, encoding: .utf8) == "broken")
}

@Test func timestampsAcceptRailsPrecision() {
    #expect(APIDate.parse("2026-05-01T12:00:00Z") == APIDate.parse("2026-05-01T14:00:00.000+02:00"))
    #expect(APIDate.parse(nil) == nil)
    #expect(APIDate.parse("invalid") == nil)
}

final class ReadOnlyProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard request.httpMethod == "GET", request.httpBody == nil, request.value(forHTTPHeaderField: "Accept") == "application/json" else {
            client?.urlProtocol(self, didFailWithError: APIError.invalidResponse); return
        }
        let path = request.url!.path
        var status = 200
        var data = Data("[{\"id\":1,\"name\":\"Sommercup\",\"code\":\"abc123\"}]".utf8)
        if path.hasSuffix("/1") || path.hasSuffix("/2") {
            data = try! Data(contentsOf: Bundle.module.url(forResource: "tournament", withExtension: "json", subdirectory: "Fixtures")!)
        } else if path.hasSuffix("/404") { status = 404 }
        else if path.hasSuffix("/500") { status = 500 }
        else if path.hasSuffix("/501") { data = Data("not json".utf8) }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Test func clientUsesOnlyGETAndReportsFailures() async throws {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [ReadOnlyProtocol.self]
    let api = APIClient(session: URLSession(configuration: config))
    #expect(try await api.tournaments().count == 1)
    #expect(try await api.tournament(code: "abc123").teams.count == 3)
    await #expect(throws: APIError.invalidResponse) { try await api.tournament(code: "2") }
    await #expect(throws: APIError.notFound) { try await api.tournament(code: "404") }
    await #expect(throws: APIError.status(500)) { try await api.tournament(code: "500") }
    await #expect(throws: APIError.invalidResponse) { try await api.tournament(code: "501") }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TURNIERE_LIVE_READ_ONLY"] == "1"))
func productionReadOnlyContract() async throws {
    let api = APIClient()
    let summaries = try await api.tournaments()
    #expect(!summaries.isEmpty)
    for summary in summaries.prefix(3) {
        let tournament = try await api.tournament(code: summary.code)
        #expect(tournament.id == summary.id)
        #expect(tournament.code == summary.code)
        #expect(!tournament.name.isEmpty)
    }
}

@Test func fullDrawRoutesByPositionEvenBeforeTeamsAreKnown() throws {
    var stages: [[String: Any]] = []
    for level in 0...6 {
        let count = level == 0 ? 2 : 1 << level
        let matches: [[String: Any]] = (0..<count).reversed().map { position in
            ["id": level * 100 + position, "state": "not_ready", "position": position,
             "match_scores": [], "decider": false]
        }
        stages.append(["id": level, "state": "playoff_stage", "level": level, "groups": [], "matches": matches])
    }
    let payload: [String: Any] = ["id": 11, "name": "Cup", "code": "123456", "teams": [], "stages": stages]
    let tournament = try APIClient.decoder().decode(Tournament.self, from: JSONSerialization.data(withJSONObject: payload))
    let bracket = PlayoffBracket(tournament)
    #expect(bracket.games.count == 128)
    #expect(bracket.games.first?.match.position == 0)
    #expect(bracket.final?.id == 0)
    #expect(bracket.thirdPlace?.id == 1)
    #expect(bracket.stages.map(\.level) == [6, 5, 4, 3, 2, 1, 0])
    let last = try #require(bracket.game(663))
    #expect(bracket.destinations(of: last).map(\.id) == [531])
    let semi = try #require(bracket.game(101))
    #expect(bracket.destinations(of: semi).map(\.id) == [0, 1])
    for game in bracket.games {
        let sources = bracket.feeders(of: game)
        #expect(sources.count == (game.stage.level == 6 ? 0 : 2))
        for source in sources {
            #expect(bracket.destinations(of: source).contains { $0.id == game.id })
        }
    }
}

@Test func groupDecisionsKeepServerPositionsAndSeparateScores() throws {
    let tournament = try fixture()
    let group = try #require(tournament.groups.first)
    #expect(group.regularMatches.map(\.id) == [1, 2, 3])
    #expect(group.deciders.map(\.id) == [4])
    #expect(!group.needsDecision)
    let decider = try #require(group.deciders.first)
    let score = try #require(decider.matchScores.first)
    #expect(decider.points(for: score) == "2")
    #expect(score.points == 0)

    let payload = """
    {"id": 32, "number": 32, "matches": [], "group_scores": [
      {"id": 7, "position": 2, "group_points": 3, "scored_points": 7, "received_points": 7,
       "difference_in_points": 0, "team": {"id": 7, "name": "Red"},
       "ranking_decision": {"needs_decider_match": true, "compared_with_team_name": "Blue"}},
      {"id": 4, "position": 2, "group_points": 3, "scored_points": 7, "received_points": 7,
       "difference_in_points": 0, "team": {"id": 4, "name": "Blue"}}
    ]}
    """
    let pending = try APIClient.decoder().decode(Group.self, from: Data(payload.utf8))
    #expect(pending.needsDecision)
    #expect(pending.contains(teamID: 4))
    #expect(pending.standings.map(\.id) == [7, 4])
    #expect(pending.standings.first?.rankingDecision?.comparedWithTeamName == "Blue")
}

@Test func groupLookupAndKnockoutTitles() throws {
    let groups: [[String: Any]] = (1...32).reversed().map { number in
        let standings: [[String: Any]] = (1...4).map { place in
            let id = (number - 1) * 4 + place
            let team: [String: Any] = ["id": id, "name": "Team \(id)"]
            return ["id": id, "position": place, "team": team, "group_points": 0,
                    "scored_points": 0, "received_points": 0, "difference_in_points": 0]
        }
        return ["id": number + 500, "number": number, "matches": [], "group_scores": standings]
    }
    let stage: [String: Any] = ["id": 5, "level": -1, "state": "in_progress", "groups": groups, "matches": []]
    let data: [String: Any] = ["id": 11, "name": "Cup", "code": "123456", "teams": [], "stages": [stage]]
    let tournament = try APIClient.decoder().decode(Tournament.self, from: JSONSerialization.data(withJSONObject: data))
    #expect(tournament.groups.map(\.number) == Array(1...32))
    let favoriteGroup = tournament.groups.first { $0.contains(teamID: 128) }
    #expect(favoriteGroup?.id == 532)
    #expect(PlayoffBracket(tournament).games.isEmpty)

    let names = (4...6).map { Stage(id: $0, level: $0, state: "playoff_stage", matches: [], groups: []).title }
    if L10n.text("stage.final") == "Finale" {
        #expect(names == ["Sechzehntelfinale", "32tel Finale", "64tel Finale"])
    } else {
        #expect(names == ["Round of 32", "Round of 64", "Round of 128"])
    }
}
