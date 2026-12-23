import SwiftUI
import TurniereCore

struct PlayoffsView: View {
    let bracket: PlayoffBracket
    let groups: [TurniereCore.Group]
    let favorite: Int?
    @Binding var selection: Int?
    let showGroup: (Int) -> Void
    let showTeam: (Int) -> Void

    @Namespace private var tree
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosing = false

    var body: some View {
        if let game = bracket.game(selection) ?? bracket.initialGame(favorite: favorite) {
            let peers = bracket.games.filter { $0.stage.id == game.stage.id }
            let index = peers.firstIndex { $0.id == game.id } ?? 0
            VStack(spacing: 0) {
                HStack {
                    Button { if index > 0 { focus(peers[index - 1]) } } label: {
                        Image(systemName: "chevron.backward").frame(width: 44, height: 44)
                    }.disabled(index == 0).accessibilityLabel(L10n.text("nav.previous"))
                    Spacer()
                    Button { choosing = true } label: {
                        VStack(spacing: 3) {
                            Label(game.title, systemImage: "list.bullet").font(.headline)
                            if game.stage.level > 0 {
                                Text(L10n.format("match.number", game.match.position + 1)).font(.caption)
                            }
                        }.frame(minHeight: 44)
                    }.accessibilityIdentifier("playoff-picker")
                    Spacer()
                    Button { if index + 1 < peers.count { focus(peers[index + 1]) } } label: {
                        Image(systemName: "chevron.forward").frame(width: 44, height: 44)
                    }.disabled(index + 1 >= peers.count).accessibilityLabel(L10n.text("nav.next"))
                }.padding(.horizontal)
                ScrollView {
                    VStack(spacing: 0) {
                        branch(game)
                        if let favorite, let last = bracket.path(for: favorite).last {
                            Button(L10n.text("playoff.path"), systemImage: "star.fill") { showTeam(favorite) }
                                .buttonStyle(.bordered).padding(.top)
                                .accessibilityValue(last.title)
                        }
                    }.frame(maxWidth: 650).padding().frame(maxWidth: .infinity)
                }
                .background(Color(uiColor: .systemGroupedBackground))
            }
            .sheet(isPresented: $choosing) {
                PlayoffPicker(bracket: bracket, current: game, favorite: favorite) { target in
                    selection = target.id
                    choosing = false
                }
            }
        }
    }

    private func focus(_ game: PlayoffGame) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.24, extraBounce: 0)) {
            selection = game.id
        }
    }

    @ViewBuilder private func branch(_ game: PlayoffGame) -> some View {
        let feeders = bracket.feeders(of: game)
        let next = bracket.destinations(of: game)
        if !feeders.isEmpty {
            links(feeders, source: true)
            connector(count: feeders.count)
        } else {
            ForEach(game.match.matchScores) { score in
                if let id = score.team?.id, let group = groups.first(where: { $0.contains(teamID: id) }) {
                    Button { showGroup(group.id) } label: {
                        LabeledContent(group.title, value: score.team?.name ?? "").frame(minHeight: 44)
                    }
                }
            }
        }
        VStack(alignment: .leading, spacing: 4) {
            Text(game.title).font(.headline).foregroundStyle(.tint)
                .accessibilityIdentifier("focused-\(game.id)")
            MatchRow(match: game.match, favorite: favorite, showTeam: showTeam)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
        .matchedGeometryEffect(id: game.id, in: tree)
        .id(game.id)
        .zIndex(1)

        if !next.isEmpty {
            connector(count: next.count).rotationEffect(.degrees(180))
            links(next, source: false)
        } else if let other = game.isThirdPlace ? bracket.final : bracket.thirdPlace {
            Button(other.title) { focus(other) }.padding(.top).frame(minHeight: 44)
        }
    }

    private func connector(count: Int) -> some View {
        BranchConnector(fork: count == 2 && !typeSize.isAccessibilitySize)
            .stroke(Color.secondary.opacity(0.55), lineWidth: 1)
            .frame(height: 22)
            .accessibilityHidden(true)
    }

    private func links(_ games: [PlayoffGame], source: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(games) { game in
                Button { focus(game) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        if !source && games.count == 2 {
                            Text(L10n.text(game.isThirdPlace ? "playoff.loss" : "playoff.win"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 3) {
                            Text(game.title)
                            Spacer(minLength: 0)
                            Image(systemName: source ? "arrow.up" : "arrow.down")
                        }.font(.caption.bold()).foregroundStyle(.tint)
                        ForEach(game.match.matchScores) { score in
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                if let id = score.team?.id, id == favorite {
                                    Image(systemName: "star.fill").font(.caption2).foregroundStyle(.tint)
                                }
                                Text(score.team?.name ?? L10n.text("team.pending"))
                                    .fontWeight(score.team?.id == game.match.winner?.id ? .semibold : .regular)
                                Spacer(minLength: 2)
                                Text(game.match.points(for: score)).monospacedDigit()
                            }
                        }
                        if game.match.matchScores.count < 2 {
                            Text(game.match.state == "single_team" ? L10n.text("match.bye") : L10n.text("match.opponentPending"))
                                .foregroundStyle(.secondary)
                        }
                        Text(L10n.format("match.number", game.match.position + 1) + " · " + game.match.status)
                            .foregroundStyle(.secondary).font(.caption2)
                    }
                    .font(.subheadline)
                    .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                    .matchedGeometryEffect(id: game.id, in: tree)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("branch-\(game.id)")
            }
        }
    }
}

private struct PlayoffPicker: View {
    let bracket: PlayoffBracket
    let current: PlayoffGame
    let favorite: Int?
    let choose: (PlayoffGame) -> Void
    @State private var roundID: Int?
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    Picker(L10n.text("section.playoffs"), selection: Binding(
                        get: { roundID ?? current.stage.id }, set: { roundID = $0 }
                    )) {
                        ForEach(bracket.stages) { stage in Text(stage.title).tag(stage.id) }
                    }
                }
                ForEach(bracket.games.filter { matches($0) }) { game in
                    Button { choose(game) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            if !query.isEmpty || game.stage.level == 0 {
                                Text(game.title).font(.headline).foregroundStyle(.tint)
                            }
                            MatchRow(match: game.match, favorite: favorite)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(current.id == game.id ? .isSelected : [])
                }
            }
            .searchable(text: $query, prompt: L10n.text("team.search"))
            .navigationTitle(L10n.text("playoff.choose")).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(L10n.text("action.done")) { dismiss() } }
        }
    }

    private func matches(_ game: PlayoffGame) -> Bool {
        if query.isEmpty { return game.stage.id == (roundID ?? current.stage.id) }
        return game.match.matchScores.contains { $0.team?.name.localizedStandardContains(query) == true }
    }
}

private struct BranchConnector: Shape {
    let fork: Bool

    func path(in rect: CGRect) -> Path {
        Path { path in
            if fork {
                let left = rect.width * 0.25
                let right = rect.width * 0.75
                path.move(to: CGPoint(x: left, y: 0))
                path.addLine(to: CGPoint(x: left, y: rect.midY))
                path.addLine(to: CGPoint(x: right, y: rect.midY))
                path.addLine(to: CGPoint(x: right, y: 0))
            }
            path.move(to: CGPoint(x: rect.midX, y: fork ? rect.midY : 0))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.height))
        }
    }
}
