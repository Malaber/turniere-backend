import SwiftUI
import TurniereCore

struct TournamentView: View {
    let code: String
    @Environment(TournamentStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var section = "overview"
    @State private var groupID: Int?
    @State private var gameID: Int?
    @State private var sheet: DetailSheet?

    private enum DetailSheet: Identifiable, Hashable {
        case choose, browse, schedule, team(Int)
        var id: Self { self }
    }

    private var entry: SavedTournament? { store.entry(code) }
    private var favorite: Int? { entry?.favoriteTeamID }

    var body: some View {
        VStack(spacing: 0) {
            if let entry {
                let tournament = entry.tournament
                let bracket = PlayoffBracket(tournament)
                let groups = tournament.groups
                let sections = ["overview"] + (groups.isEmpty ? [] : ["groups"])
                    + (bracket.games.isEmpty ? [] : ["playoffs"])
                if sections.count > 1 {
                    Picker(L10n.text("view.label"), selection: $section) {
                        ForEach(sections, id: \.self) { Text(L10n.text("section.\($0)")).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal).padding(.vertical, 8)
                    .accessibilityIdentifier("detail-section")
                }
                if let error = store.errors[code] { Notice(text: L10n.format("offline", error)).padding(.horizontal) }
                if let error = store.storageError { Notice(text: error).padding(.horizontal) }
                SwiftUI.Group {
                    switch section {
                    case "groups" where !groups.isEmpty:
                        TournamentGroups(groups: groups, bracket: bracket, favorite: favorite,
                                         selection: $groupID, showTeam: { sheet = .team($0) }, open: openGame)
                    case "playoffs" where !bracket.games.isEmpty:
                        PlayoffsView(bracket: bracket, groups: groups, favorite: favorite, selection: $gameID,
                                     showGroup: openGroup, showTeam: { sheet = .team($0) })
                    default:
                        List { overview(tournament, bracket: bracket) }
                    }
                }
                .refreshable { await store.refresh(code) }
                .onChange(of: sections) { _, available in
                    if !available.contains(section) { section = "overview" }
                }
            } else if let error = store.errors[code] {
                ContentUnavailableView(L10n.text("tournament.error"), systemImage: "wifi.exclamationmark", description: Text(error))
                Button(L10n.text("action.retry")) { Task { await store.refresh(code) } }
            } else { ProgressView(L10n.text("tournament.loading")) }
        }
        .navigationTitle(entry?.tournament.name ?? L10n.text("tournament.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let tournament = entry?.tournament {
                Button(L10n.text("team.search"), systemImage: "magnifyingglass") { sheet = .browse }
                Button(L10n.text("favorite.choose"), systemImage: favorite == nil ? "star" : "star.fill") { sheet = .choose }
                    .accessibilityIdentifier("choose-team")
                if let link = store.webURL(tournament) { ShareLink(item: link) }
            }
        }
        .sheet(item: $sheet) { destination in
            if let tournament = entry?.tournament {
                switch destination {
                case .choose, .browse:
                    TeamPicker(tournament: tournament, selected: favorite, browsing: destination == .browse) { id in
                        if destination == .browse, let id { sheet = .team(id) }
                        else { follow(id) }
                    }
                case .team(let id):
                    NavigationStack {
                        teamPage(tournament, id: id)
                            .navigationTitle(L10n.text(id == favorite ? "section.team" : "team.matches"))
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar { Button(L10n.text("action.done")) { sheet = nil } }
                    }
                case .schedule:
                    NavigationStack {
                        List { matches(tournament) }
                            .navigationTitle(L10n.text("section.matches"))
                            .toolbar { Button(L10n.text("action.done")) { sheet = nil } }
                    }
                }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            repeat {
                await store.refresh(code)
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
            } while !Task.isCancelled
        }
    }

    private func follow(_ id: Int?) {
        store.favorite(id, in: code)
        groupID = nil
        gameID = nil
        sheet = nil
    }

    private func openGame(_ id: Int) {
        sheet = nil
        gameID = id
        section = "playoffs"
    }

    private func openGroup(_ id: Int) {
        sheet = nil
        groupID = id
        section = "groups"
    }

    @ViewBuilder private func overview(_ tournament: Tournament, bracket: PlayoffBracket) -> some View {
        if let final = bracket.final, final.match.state == "finished", let winner = final.match.winner {
            Section {
                Button { openGame(final.id) } label: {
                    WinnerCard(winner: winner, final: final.match, favorite: favorite)
                }.buttonStyle(.plain).accessibilityIdentifier("winner")
            }
        }
        if tournament.playerScoreProposalsEnabled == true {
            Section {
                NavigationLink {
                    PlayerProposalsView(tournamentID: tournament.id, server: store.server)
                } label: { Label(L10n.text("proposal.title"), systemImage: "square.and.pencil") }
                .accessibilityIdentifier("open-proposals")
            }
        }
        Section(L10n.text("favorite.title")) {
            if let team = tournament.teams.first(where: { $0.id == favorite }) {
                Label(team.name, systemImage: "star.fill").font(.headline).foregroundStyle(.tint)
                let group = tournament.groups.first { $0.contains(teamID: team.id) }
                if let match = tournament.nextMatch(for: team.id) {
                    Text(match.state == "in_progress" ? L10n.text("match.now") : L10n.text("match.next"))
                        .font(.subheadline).foregroundStyle(.secondary)
                    let court = match.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    LabeledContent(L10n.text("team.court"), value: court.isEmpty ? L10n.text("team.courtPending") : court)
                        .font(.headline).foregroundStyle(.tint).accessibilityIdentifier("favorite-court")
                    MatchRow(match: match, favorite: favorite, showLocation: false)
                } else if let standing = group?.standings.first(where: { $0.team.id == team.id }),
                          standing.rankingDecision?.needsDeciderMatch == true {
                    Label(L10n.text("group.needed"), systemImage: "equal.circle")
                } else if let last = bracket.path(for: team.id).last {
                    Button(last.title) { openGame(last.id) }
                } else { Text(L10n.text("match.noNext")).foregroundStyle(.secondary) }
                ForEach(tournament.groups(for: team.id)) { group in
                    Button { openGroup(group.id) } label: {
                        LabeledContent(L10n.text("team.standings"), value: group.title)
                    }
                    .accessibilityIdentifier("favorite-standings")
                }
                Button(L10n.text("team.allMatches")) { sheet = .team(team.id) }
            } else {
                Button(L10n.text("favorite.choose"), systemImage: "star") { sheet = .choose }
                Text(L10n.text("favorite.hint")).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        if let third = bracket.thirdPlace, third.match.state != "not_ready", third.match.state != "in_progress" {
            Section(third.title) {
                Button { openGame(third.id) } label: { MatchRow(match: third.match, favorite: favorite) }
                    .buttonStyle(.plain)
            }
        }
        if let end = APIDate.parse(tournament.timestamp) {
            Section(L10n.text("timer.title")) {
                if let reason = tournament.timerReasonText, !reason.isEmpty { Text(reason) }
                if tournament.timerMode == "countup" {
                    Text(end, style: .timer).font(.title.monospacedDigit())
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(end > context.date ? Duration.seconds(end.timeIntervalSince(context.date)).formatted(.time(pattern: .minuteSecond)) : "00:00")
                            .font(.title.monospacedDigit())
                    }
                }
            }
        }
        let live = tournament.matches.filter { $0.state == "in_progress" }
        if !live.isEmpty { Section(L10n.text("matches.live")) { ForEach(live) { MatchRow(match: $0, favorite: favorite) } } }
        Section(L10n.text("tournament.info")) {
            if let location = tournament.location, !location.isEmpty { Label(location, systemImage: "mappin.and.ellipse") }
            if let entry {
                Text(L10n.format("updated", entry.fetchedAt.formatted(date: .abbreviated, time: .shortened)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            LabeledContent(L10n.text("tournament.teams"), value: String(tournament.teams.count))
            Button { sheet = .schedule } label: {
                HStack {
                    Label(L10n.text("section.matches"), systemImage: "list.bullet")
                    Spacer()
                    Text(String(tournament.matches.count))
                    Image(systemName: "chevron.forward").font(.caption)
                }
            }
            if let date = APIDate.parse(tournament.startsAt) { LabeledContent(L10n.text("tournament.start"), value: date.formatted(date: .abbreviated, time: .shortened)) }
            if let description = tournament.description, !description.isEmpty { Text(description) }
            if let link = store.webURL(tournament) { Link(L10n.text("link.browser"), destination: link) }
        }
    }
    @ViewBuilder private func matches(_ tournament: Tournament) -> some View {
        if tournament.matches.isEmpty { Text(L10n.text("matches.empty")).foregroundStyle(.secondary) }
        ForEach(tournament.orderedStages) { stage in
            if !stage.matches.isEmpty {
                Section(stage.title) {
                    ForEach(stage.matches.sorted { ($0.position, $0.id) < ($1.position, $1.id) }) { match in
                        Button { openGame(match.id) } label: {
                            VStack(alignment: .leading) {
                                if stage.level == 0 && match.position == 1 { Text(L10n.text("stage.third")).font(.headline) }
                                MatchRow(match: match, favorite: favorite)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
            ForEach(stage.groups.sorted { $0.number < $1.number }) { group in
                Section(L10n.format("stage.group", stage.title, group.number)) {
                    ForEach(group.matches.sorted { ($0.position, $0.id) < ($1.position, $1.id) }) { MatchRow(match: $0, favorite: favorite) }
                }
            }
        }
    }

    private func teamPage(_ tournament: Tournament, id: Int) -> some View {
        let path = PlayoffBracket(tournament).path(for: id)
        return List {
            if let team = tournament.teams.first(where: { $0.id == id }) {
                Section {
                    Label(team.name, systemImage: id == favorite ? "star.fill" : "person.2").font(.title2.bold())
                    if id == favorite {
                        Button(L10n.text("team.change")) { sheet = .choose }
                    } else {
                        Button(L10n.text("team.follow")) { follow(id) }
                    }
                }
                if !path.isEmpty {
                    Section(L10n.text("playoff.path")) {
                        ForEach(path) { game in
                            Button { openGame(game.id) } label: {
                                VStack(alignment: .leading) {
                                    Label(game.title, systemImage: "trophy")
                                        .foregroundStyle(.tint).font(.subheadline)
                                    MatchRow(match: game.match, favorite: favorite)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
                ForEach(tournament.groups.filter { $0.contains(teamID: id) }) { group in
                    Section {
                        Button(group.title) { openGroup(group.id) }
                        ForEach((group.regularMatches + group.deciders).filter { $0.includes(id) }) {
                            MatchRow(match: $0, favorite: favorite)
                        }
                    }
                }
                if tournament.matches(for: id).isEmpty { Text(L10n.text("team.empty")) }
            }
        }
    }
}

struct MatchRow: View {
    let match: Match
    let favorite: Int?
    var showTeam: ((Int) -> Void)? = nil
    var showLocation = true
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(match.status, systemImage: match.state == "in_progress" ? "dot.radiowaves.left.and.right" : "sportscourt")
                    .foregroundStyle(match.state == "in_progress" ? Color.accentColor : .secondary)
                Spacer()
                Text(match.decider ? L10n.text("match.decider") : L10n.format("match.number", match.position + 1))
            }.font(.caption)
            ForEach(match.matchScores) { score in
                HStack(alignment: .firstTextBaseline) {
                    if let id = score.team?.id, id == favorite { Image(systemName: "star.fill").foregroundStyle(.tint).accessibilityLabel(L10n.text("favorite.label")) }
                    if let team = score.team, let showTeam {
                        Button { showTeam(team.id) } label: {
                            HStack(spacing: 5) {
                                Text(team.name).fontWeight(team.id == match.winner?.id ? .bold : .regular)
                                Image(systemName: "chevron.forward").font(.caption2).foregroundStyle(.secondary)
                            }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                    } else {
                        Text(score.team?.name ?? L10n.text("team.pending"))
                            .fontWeight(score.team?.id == match.winner?.id ? .bold : .regular)
                    }
                    Spacer(minLength: 12)
                    Text(match.points(for: score)).font(.title3.bold().monospacedDigit())
                }
            }
            if match.matchScores.count < 2 { Text(match.state == "single_team" ? L10n.text("match.bye") : L10n.text("match.opponentPending")).foregroundStyle(.secondary) }
            if showLocation, let location = match.location, !location.isEmpty { Label(location, systemImage: "mappin").font(.caption) }
            if let date = APIDate.parse(match.startTime) { Label(date.formatted(date: .abbreviated, time: .shortened), systemImage: "clock").font(.caption) }
            if let notes = match.notes, !notes.isEmpty { Text(notes).font(.caption).foregroundStyle(.secondary) }
        }.padding(.vertical, 6).accessibilityElement(children: showTeam == nil ? .combine : .contain)
    }
}

struct TeamPicker: View {
    let tournament: Tournament
    let selected: Int?
    let browsing: Bool
    let choose: (Int?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    var body: some View {
        NavigationStack {
            List {
                if !browsing { Button(L10n.text("favorite.none")) { choose(nil) } }
                ForEach(tournament.teams.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { team in
                    Button { choose(team.id) } label: {
                        HStack { Text(team.name); Spacer(); if team.id == selected { Image(systemName: "checkmark") } }
                    }.accessibilityIdentifier("team-\(team.id)")
                }
            }.searchable(text: $search, prompt: L10n.text("team.search"))
                .navigationTitle(L10n.text(browsing ? "team.browse" : "favorite.label"))
                .toolbar { Button(L10n.text("action.done")) { dismiss() } }
        }
    }
}
