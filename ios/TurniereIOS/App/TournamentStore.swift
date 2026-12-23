import Foundation
import Observation
import TurniereCore

@MainActor @Observable
final class TournamentStore {
    var library = TournamentLibrary()
    var tournaments: [TournamentSummary] = []
    var listError: String?
    var errors: [String: String] = [:]
    var loading = Set<String>()
    var storageError: String?
    let server: AppServer
    private let api: any TournamentServing
    private let storageURL: URL
    private var storageHealthy = true
    private var aliases: [String: String] = [:]

    init(server: AppServer = .production) {
        self.server = server
        var demo = false
        #if DEBUG
        demo = ProcessInfo.processInfo.arguments.contains("--demo")
        #endif
        api = demo ? DemoAPI(offline: ProcessInfo.processInfo.arguments.contains("--demo-offline")) : APIClient(baseURL: server.apiURL)
        let root = URL.applicationSupportDirectory.appendingPathComponent("re.turnie", isDirectory: true)
        storageURL = root.appendingPathComponent(demo ? "demo-library.json" : server == .beta ? "beta-library.json" : "library.json")
        #if DEBUG
        if demo && ProcessInfo.processInfo.arguments.contains("--reset-demo") {
            try? FileManager.default.removeItem(at: storageURL)
        }
        #endif
        do { library = try TournamentLibrary.load(from: storageURL) }
        catch {
            storageHealthy = false
            storageError = L10n.text("error.storage.read")
        }
    }
    func webURL(_ tournament: Tournament) -> URL { server.webURL.appendingPathComponent("t/\(tournament.id)") }
    func discover() async {
        guard !loading.contains("index") else { return }
        loading.insert("index")
        defer { loading.remove("index") }
        do {
            tournaments = try await api.tournaments().sorted { $0.id > $1.id }
            listError = nil
        } catch is CancellationError {} catch {
            listError = L10n.message(for: error)
        }
    }
    func refresh(_ code: String) async {
        guard !loading.contains(code) else { return }
        loading.insert(code)
        defer { loading.remove(code) }
        do {
            let tournament = try await api.tournament(code: code)
            try Task.checkCancellation()
            aliases[code] = tournament.code
            library.update(tournament)
            errors[code] = nil
            persist()
        } catch is CancellationError {} catch {
            if (error as? URLError)?.code != .cancelled { errors[code] = L10n.message(for: error) }
        }
    }
    func entry(_ code: String) -> SavedTournament? { library.entries.first { $0.id == (aliases[code] ?? code) || String($0.tournament.id) == code } }
    func favorite(_ id: Int?, in code: String) { library.favorite(id, in: entry(code)?.id ?? code); persist() }
    func remove(_ code: String) { library.remove(code); persist() }
    private func persist() {
        guard storageHealthy else { return }
        do { try library.save(to: storageURL); storageError = nil }
        catch { storageError = L10n.text("error.storage.write") }
    }
}

// Deterministic UI fixture; enabled only by a DEBUG launch argument, with no network calls.
struct DemoAPI: TournamentServing {
    let offline: Bool

    func tournaments() async throws -> [TournamentSummary] {
        if offline { throw URLError(.notConnectedToInternet) }
        guard let url = Bundle.main.url(forResource: "demo-index", withExtension: "json") else { throw APIError.invalidResponse }
        return try APIClient.decoder().decode([TournamentSummary].self, from: Data(contentsOf: url))
    }
    func tournament(code: String) async throws -> Tournament {
        if offline { throw URLError(.notConnectedToInternet) }
        guard code == "abc123" else { throw APIError.notFound }
        guard let url = Bundle.main.url(forResource: "demo-tournament", withExtension: "json") else { throw APIError.invalidResponse }
        let data = try Data(contentsOf: url)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--demo-bracket") {
            return try bracketFixture(data)
        }
        #endif
        return try APIClient.decoder().decode(Tournament.self, from: data)
    }

    #if DEBUG
    private func bracketFixture(_ data: Data) throws -> Tournament {
        guard var fixture = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var teams = fixture["teams"] as? [[String: Any]],
              var stages = fixture["stages"] as? [[String: Any]],
              var groups = stages.first?["groups"] as? [[String: Any]] else { throw APIError.invalidResponse }
        teams.append(["id": 4, "name": "Adler"])
        teams.append(["id": 5, "name": "Luchse"])
        fixture["teams"] = teams
        let standings: [[String: Any]] = (3...4).map { index in
            ["id": index + 1, "team": teams[index], "position": index - 2, "group_points": 0,
             "scored_points": 0, "received_points": 0, "difference_in_points": 0]
        }
        groups.append(["id": 2, "number": 2, "matches": [], "group_scores": standings])
        stages[0]["groups"] = groups
        func match(_ id: Int, _ position: Int, _ a: Int, _ b: Int) -> [String: Any] {
            let scores: [[String: Any]] = [
                ["id": id * 2, "team": teams[a], "points": 10],
                ["id": id * 2 + 1, "team": teams[b], "points": 8]
            ]
            return ["id": id, "position": position, "state": "finished", "decider": false,
                    "winner": teams[a], "match_scores": scores]
        }
        stages.append(["id": 2, "state": "finished", "level": 1, "groups": [],
                       "matches": [match(11, 0, 0, 4), match(12, 1, 3, 1)]])
        stages.append(["id": 3, "state": "finished", "level": 0, "groups": [],
                       "matches": [match(13, 0, 0, 3), match(14, 1, 4, 1)]])
        fixture["stages"] = stages
        return try APIClient.decoder().decode(Tournament.self, from: JSONSerialization.data(withJSONObject: fixture))
    }
    #endif
}
