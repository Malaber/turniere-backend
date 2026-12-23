import Foundation

public extension Tournament {
    var groups: [Group] {
        orderedStages.flatMap { $0.groups.sorted { $0.number < $1.number } }
    }
}

public extension Group {
    var title: String { L10n.format("group.number", number) }

    func contains(teamID: Int) -> Bool {
        groupScores.contains { $0.team.id == teamID } || matches.contains { $0.includes(teamID) }
    }

    var regularMatches: [Match] { orderedMatches.filter { !$0.decider } }
    var deciders: [Match] { orderedMatches.filter(\.decider) }
    private var orderedMatches: [Match] {
        matches.sorted { ($0.position, $0.id) < ($1.position, $1.id) }
    }

    // Equal points alone don't imply a decider. Rails checks direct comparisons
    // and whether the tie affects an advancing place.
    var needsDecision: Bool {
        groupScores.contains { $0.rankingDecision?.needsDeciderMatch == true }
            || deciders.contains { $0.state != "finished" }
    }
}

public extension Match {
    func includes(_ teamID: Int) -> Bool { matchScores.contains { $0.team?.id == teamID } }
}

public struct PlayoffGame: Identifiable, Sendable {
    public let stage: Stage
    public let match: Match
    public var id: Int { match.id }
    public var isThirdPlace: Bool { stage.level == 0 && match.position == 1 }
    public var title: String { isThirdPlace ? L10n.text("stage.third") : stage.title }
}

/// Positions are zero-based, including when the draw is shuffled or contains byes.
/// Use the same routing as PlayoffStageService.populate_match_below, even before
/// the participants in a later match are known.
public struct PlayoffBracket: Sendable {
    public let stages: [Stage]
    public let games: [PlayoffGame]

    public init(_ tournament: Tournament) {
        let rounds = tournament.orderedStages.filter { $0.level >= 0 && !$0.matches.isEmpty }
        stages = rounds
        games = rounds.flatMap { stage in
            stage.matches.sorted { $0.position < $1.position }.map { PlayoffGame(stage: stage, match: $0) }
        }
    }

    public var final: PlayoffGame? { games.first { $0.stage.level == 0 && $0.match.position == 0 } }
    public var thirdPlace: PlayoffGame? { games.first(where: \.isThirdPlace) }

    public func game(_ id: Int?) -> PlayoffGame? {
        games.first { $0.id == id }
    }

    public func path(for teamID: Int) -> [PlayoffGame] {
        games.filter { $0.match.includes(teamID) }
    }

    public func initialGame(favorite: Int?) -> PlayoffGame? {
        if let favorite {
            let path = path(for: favorite)
            if let game = path.first(where: { $0.match.state == "in_progress" }) ?? path.last { return game }
        }
        if let final, final.match.state == "finished" { return final }
        return games.first { $0.match.state == "in_progress" }
            ?? games.first { $0.match.state == "not_started" }
            ?? games.first
    }

    public func feeders(of game: PlayoffGame) -> [PlayoffGame] {
        guard let stage = stages.last(where: { $0.level > game.stage.level }) else { return [] }
        let position = game.isThirdPlace ? 0 : game.match.position
        return games.filter { $0.stage.id == stage.id && $0.match.position / 2 == position }
    }

    public func destinations(of game: PlayoffGame) -> [PlayoffGame] {
        guard let stage = stages.first(where: { $0.level < game.stage.level }) else { return [] }
        return games.filter {
            $0.stage.id == stage.id &&
                ($0.match.position == game.match.position / 2 || (game.stage.level == 1 && $0.isThirdPlace))
        }
    }
}
