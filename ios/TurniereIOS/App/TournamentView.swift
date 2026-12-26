import SwiftUI
import TurniereCore

struct TournamentView: View {
    let code: String
    @Environment(TournamentStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var section = "overview"
    @State private var groupID: Int?
    @State private var gameID: Int?
    @State private var sheet: DetailSheet?

    @State private var detailPath: [DetailSheet] = []

    private enum DetailSheet: Identifiable, Hashable {
        case choose, browse, schedule, team(Int), group(Int), game(Int)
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
                ZStack {
                    switch section {
                    case "groups" where !groups.isEmpty:
                        TournamentGroups(groups: groups, bracket: bracket, favorite: favorite,
                                         selection: $groupID, showTeam: { sheet = .team($0) }, open: { sheet = .game($0) })
                    case "playoffs" where !bracket.games.isEmpty:
                        PlayoffsView(bracket: bracket, groups: groups, favorite: favorite, selection: $gameID,
                                     showGroup: { sheet = .group($0) }, showTeam: { sheet = .team($0) })
                    default:
                        List { overview(tournament, bracket: bracket) }
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: section)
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
                    .accessibilityIdentifier("browse-teams")
                Button(L10n.text("favorite.choose"), systemImage: favorite == nil ? "star" : "star.fill") { sheet = .choose }
                    .accessibilityIdentifier("choose-team")
                if let link = store.webURL(tournament) { ShareLink(item: link) }
            }
        }
        .sheet(item: $sheet, onDismiss: { detailPath = [] }) { root in
            if let tournament = entry?.tournament {
                NavigationStack(path: $detailPath) {
                    detail(root, in: tournament)
                        .navigationDestination(for: DetailSheet.self) { detail($0, in: tournament) }
                }
                .presentationDragIndicator(.visible)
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

    // A sheet is one browsing session. Native Back preserves each previous list,
    // filter and group selection. Done closes the entire session.
    private func detail(_ page: DetailSheet, in tournament: Tournament) -> some View {
        SwiftUI.Group {
            switch page {
            case .choose, .browse:
                TeamPicker(tournament: tournament, selected: favorite, browsing: page == .browse) { id in
                    if page == .browse, let id { detailPath.append(.team(id)) }
                    else { follow(id) }
                }
            case .team(let id):
                teamPage(tournament, id: id)
                    .navigationTitle(L10n.text(id == favorite ? "section.team" : "team.matches"))
            case .schedule:
                List { matches(tournament) }
                    .navigationTitle(L10n.text("section.matches"))
            case .group(let id):
                RoundSelection(initialID: id) { selection in
                    TournamentGroups(groups: tournament.groups, bracket: PlayoffBracket(tournament),
                                     favorite: favorite, selection: selection,
                                     showTeam: { detailPath.append(.team($0)) },
                                     open: { detailPath.append(.game($0)) })
                }
                .navigationTitle(L10n.text("section.groups"))
            case .game(let id):
                RoundSelection(initialID: id) { selection in
                    PlayoffsView(bracket: PlayoffBracket(tournament), groups: tournament.groups,
                                 favorite: favorite, selection: selection,
                                 showGroup: { detailPath.append(.group($0)) },
                                 showTeam: { detailPath.append(.team($0)) })
                }
                .navigationTitle(L10n.text("section.playoffs"))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.text("action.done")) { sheet = nil }
            }
        }
    }

    private func follow(_ id: Int?) {
        store.favorite(id, in: code)
        groupID = nil
        gameID = nil
        section = "overview"
        sheet = nil
    }

    private func openGame(_ id: Int) {
        gameID = id
        section = "playoffs"
    }

    private func openGroup(_ id: Int) {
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
        Section {
            Button { sheet = .schedule } label: {
                LabeledContent {
                    Text(String(tournament.matches.count))
                } label: {
                    Label(L10n.text("section.matches"), systemImage: "calendar")
                }
            }.accessibilityIdentifier("open-schedule")
            Button { sheet = .browse } label: {
                LabeledContent {
                    Text(String(tournament.teams.count))
                } label: {
                    Label(L10n.text("team.browse"), systemImage: "person.2")
                }
            }.accessibilityIdentifier("open-teams")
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
        if !live.isEmpty {
            Section(L10n.text("matches.live")) {
                ForEach(live) { match in
                    if let group = tournament.groups.first(where: { $0.matches.contains(where: { $0.id == match.id }) }) {
                        matchLink(match, to: .group(group.id))
                    } else if bracket.game(match.id) != nil {
                        matchLink(match, to: .game(match.id))
                    } else {
                        MatchRow(match: match, favorite: favorite)
                    }
                }
            }
        }
        Section(L10n.text("tournament.info")) {
            if let location = tournament.location, !location.isEmpty { Label(location, systemImage: "mappin.and.ellipse") }
            if let entry {
                Text(L10n.format("updated", entry.fetchedAt.formatted(date: .abbreviated, time: .shortened)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let date = APIDate.parse(tournament.startsAt) { LabeledContent(L10n.text("tournament.start"), value: date.formatted(date: .abbreviated, time: .shortened)) }
            if let description = tournament.description, !description.isEmpty { Text(description) }
            if let link = store.webURL(tournament) { Link(L10n.text("link.browser"), destination: link) }
        }
    }

    private func matchLink(_ match: Match, to page: DetailSheet, third: Bool = false) -> some View {
        Button {
            if sheet == nil { sheet = page }
            else { detailPath.append(page) }
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    if third { Text(L10n.text("stage.third")).font(.headline) }
                    MatchRow(match: match, favorite: favorite)
                }
                Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.tertiary)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("match-\(match.id)")
    }

    @ViewBuilder private func matches(_ tournament: Tournament) -> some View {
        if tournament.matches.isEmpty { Text(L10n.text("matches.empty")).foregroundStyle(.secondary) }
        ForEach(tournament.orderedStages) { stage in
            if !stage.matches.isEmpty {
                Section(stage.title) {
                    ForEach(stage.matches.sorted { ($0.position, $0.id) < ($1.position, $1.id) }) { match in
                        if stage.level >= 0 {
                            matchLink(match, to: .game(match.id), third: stage.level == 0 && match.position == 1)
                        } else {
                            MatchRow(match: match, favorite: favorite)
                        }
                    }
                }
            }
            ForEach(stage.groups.sorted { $0.number < $1.number }) { group in
                Section(L10n.format("stage.group", stage.title, group.number)) {
                    ForEach(group.matches.sorted { ($0.position, $0.id) < ($1.position, $1.id) }) { match in
                        matchLink(match, to: .group(group.id))
                    }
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
                        Button(L10n.text("team.change")) { detailPath.append(.choose) }
                    } else {
                        Button(L10n.text("team.follow")) { follow(id) }
                    }
                }
                if !path.isEmpty {
                    Section(L10n.text("playoff.path")) {
                        ForEach(path) { game in
                            Button { detailPath.append(.game(game.id)) } label: {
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
                        Button(group.title) { detailPath.append(.group(group.id)) }
                            .accessibilityIdentifier("team-group-\(group.id)")
                        ForEach((group.regularMatches + group.deciders).filter { $0.includes(id) }) {
                            matchLink($0, to: .group(group.id))
                        }
                    }
                }
                if tournament.matches(for: id).isEmpty { Text(L10n.text("team.empty")) }
            }
        }
    }
}

// Every pushed round owns its selection, independent of the tournament tabs.
private struct RoundSelection<Content: View>: View {
    @State private var selection: Int?
    let content: (Binding<Int?>) -> Content

    init(initialID: Int, @ViewBuilder content: @escaping (Binding<Int?>) -> Content) {
        _selection = State(initialValue: initialID)
        self.content = content
    }

    var body: some View { content($selection) }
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
    @State private var search = ""
    var body: some View {
        List {
            if !browsing { Button(L10n.text("favorite.none")) { choose(nil) } }
            ForEach(tournament.teams.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { team in
                Button { choose(team.id) } label: {
                    HStack {
                        Text(team.name)
                        Spacer()
                        if team.id == selected {
                            Image(systemName: browsing ? "star.fill" : "checkmark")
                                .accessibilityLabel(L10n.text("favorite.label"))
                        }
                        if browsing { Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.tertiary) }
                    }
                }.accessibilityIdentifier("team-\(team.id)")
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: L10n.text("team.search"))
        .navigationTitle(L10n.text(browsing ? "team.browse" : "favorite.label"))
    }
}
