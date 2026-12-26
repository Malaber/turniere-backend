import SwiftUI
import TurniereCore

struct TournamentGroups: View {
    let groups: [TurniereCore.Group]
    let bracket: PlayoffBracket
    let favorite: Int?
    @Binding var selection: Int?
    let showTeam: (Int) -> Void
    let open: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @State private var choosing = false

    private var mine: TurniereCore.Group? {
        guard let favorite else { return nil }
        return groups.first { $0.contains(teamID: favorite) }
    }

    var body: some View {
        if let group = groups.first(where: { $0.id == selection }) ?? mine ?? groups.first,
           let index = groups.firstIndex(where: { $0.id == group.id }) {
            VStack(spacing: 0) {
                if groups.count > 1 {
                    HStack {
                        Button { move(index - 1) } label: {
                            Image(systemName: "chevron.backward").frame(width: 44, height: 44)
                        }.disabled(index == 0).accessibilityLabel(L10n.text("nav.previous")).accessibilityIdentifier("previous-group")
                        Spacer()
                        Button { choosing = true } label: {
                            Label(group.title, systemImage: "square.grid.2x2").font(.headline)
                                .frame(minHeight: 44)
                        }.accessibilityIdentifier("group-grid")
                        Spacer()
                        Button { move(index + 1) } label: {
                            Image(systemName: "chevron.forward").frame(width: 44, height: 44)
                        }.disabled(index + 1 == groups.count).accessibilityLabel(L10n.text("nav.next"))
                    }.padding(.horizontal)
                }
                GeometryReader { bounds in
                    contents(group)
                        .id(group.id)
                        .transition(reduceMotion ? .identity : .opacity)
                        .simultaneousGesture(DragGesture(minimumDistance: 28).onEnded { value in
                            // Leave the leading edge to NavigationStack's Back gesture.
                            let start = value.startLocation.x
                            let inset = direction == .leftToRight ? start : bounds.size.width - start
                            let x = value.translation.width
                            guard inset > 32, abs(x) > max(45, abs(value.translation.height) * 1.5) else { return }
                            move(index + ((x < 0) == (direction == .leftToRight) ? 1 : -1))
                        })
                }
            }
            .sheet(isPresented: $choosing) {
                GroupChooser(groups: groups, current: group.id, mine: mine?.id) { id in
                    if let index = groups.firstIndex(where: { $0.id == id }) { move(index) }
                    choosing = false
                }
                .presentationDetents([.medium, .large])
            }
        }
    }

    private func move(_ index: Int) {
        guard groups.indices.contains(index) else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
            selection = groups[index].id
        }
    }

    private func contents(_ group: TurniereCore.Group) -> some View {
        let regular = group.regularMatches
        let deciders = group.deciders
        let finished = regular.filter { $0.state == "finished" }.count
        let advancing = group.standings.filter { !bracket.path(for: $0.team.id).isEmpty }
        return List {
            Section {
                ForEach(group.standings) { row in
                    Button { showTeam(row.team.id) } label: {
                        StandingRow(row: row, favorite: favorite)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("standing-\(row.team.id)")
                }
            } header: {
                HStack {
                    Text(group.title)
                    Spacer()
                    Text(L10n.format("group.progress", finished, regular.count))
                }
            }
            if group.needsDecision || !deciders.isEmpty {
                Section(L10n.text("group.deciders")) {
                    if group.needsDecision && !deciders.contains(where: { $0.state != "finished" }) {
                        Label(L10n.text("group.needed"), systemImage: "equal.circle")
                    }
                    ForEach(deciders) { match in
                        MatchRow(match: match, favorite: favorite)
                            .accessibilityIdentifier("decider-\(match.id)")
                    }
                }
            }
            if !advancing.isEmpty {
                Section(L10n.text("group.next")) {
                    ForEach(advancing) { standing in
                        if let game = bracket.path(for: standing.team.id).first {
                            Button { open(game.id) } label: {
                                LabeledContent(standing.team.name, value: game.title)
                            }.accessibilityIdentifier("advance-\(standing.team.id)")
                        }
                    }
                }
            }
            if !regular.isEmpty {
                Section(L10n.text("group.games")) {
                    ForEach(regular) { match in MatchRow(match: match, favorite: favorite) }
                }
            }
        }
    }
}

private struct StandingRow: View {
    let row: Standing
    let favorite: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(row.position > 0 ? String(row.position) : "–")
                .monospacedDigit().foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if row.team.id == favorite {
                        Image(systemName: "star.fill").foregroundStyle(.tint)
                            .accessibilityLabel(L10n.text("favorite.label"))
                    }
                    Text(row.team.name).font(.headline)
                }
                Text(L10n.format("standings.score", row.scoredPoints, row.receivedPoints, row.differenceInPoints))
                    .font(.caption).foregroundStyle(.secondary)
                if let decision = row.rankingDecision {
                    if decision.needsDeciderMatch == true {
                        Text(decision.comparedWithTeamName.map { L10n.format("group.against", $0) }
                             ?? L10n.text("group.needed")).font(.caption).foregroundStyle(.tint)
                    } else if decision.resolvedBy == "hidden_points" {
                        Text(L10n.text("group.resolved")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
            Text(L10n.format("standings.points", row.groupPoints)).font(.headline.monospacedDigit())
        }.padding(.vertical, 4).contentShape(Rectangle())
    }
}

private struct GroupChooser: View {
    let groups: [TurniereCore.Group]
    let current: Int
    let mine: Int?
    let choose: (Int) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                if let mine {
                    Button(L10n.text("group.mine"), systemImage: "star.fill") { choose(mine) }
                        .buttonStyle(.bordered)
                }
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 50))], spacing: 10) {
                        ForEach(groups) { group in
                            Button { choose(group.id) } label: {
                                Text(String(group.number)).font(.headline.monospacedDigit())
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .foregroundStyle(current == group.id ? Color.white : Color.primary)
                                    .background(current == group.id ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground),
                                                in: RoundedRectangle(cornerRadius: 13))
                                    .overlay(alignment: .topTrailing) {
                                        if group.id == mine || group.needsDecision {
                                            Image(systemName: group.needsDecision ? "equal.circle.fill" : "star.fill")
                                                .font(.caption2).padding(3)
                                                .foregroundStyle(group.id == current ? Color.white : Color.accentColor)
                                        }
                                    }
                            }
                            .accessibilityLabel(group.title)
                            .accessibilityValue(group.needsDecision ? L10n.text("group.needed") : "")
                            .accessibilityIdentifier("group-\(group.id)")
                            .accessibilityAddTraits(current == group.id ? .isSelected : [])
                        }
                    }.padding()
                } else {
                    LazyVStack(alignment: .leading) {
                        ForEach(groups) { group in
                            let names = group.standings.map(\.team.name)
                            let hits = names.filter { $0.localizedStandardContains(query) }
                            let number = Int(query.trimmingCharacters(in: .whitespacesAndNewlines))
                            if number == group.number || (number == nil && group.title.localizedStandardContains(query)) || !hits.isEmpty {
                                Button { choose(group.id) } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(group.title).font(.headline)
                                        Text((hits.isEmpty ? names : hits).joined(separator: " · "))
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                                }
                            }
                        }
                    }.padding(.horizontal)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(L10n.text("group.choose")).navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: L10n.text("group.search"))
            .toolbar { Button(L10n.text("action.done")) { dismiss() } }
        }
    }
}
