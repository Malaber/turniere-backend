import MarketplaceKit
import StoreKit
import SwiftUI
import TurniereCore

@main
struct TurniereApp: App {
    @State private var allowTesting: Bool?
    @AppStorage("testBackendURL") private var savedAddress = ""
    @AppStorage("appearance") private var appearance = "system"

    var body: some Scene {
        WindowGroup {
            SwiftUI.Group {
                if let allowTesting {
                    let server = AppServer.selected(allowTesting: allowTesting, savedAddress: savedAddress)
                    ServerRoot(server: server, allowTesting: allowTesting)
                        .id(server)
                } else {
                    ProgressView().task { allowTesting = await Self.testingAvailable() }
                }
            }
            .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
        }
    }

    nonisolated private static func testingAvailable() async -> Bool {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--reset-demo") && args.contains("--demo") {
            UserDefaults.standard.removeObject(forKey: "testBackendURL")
        }
        return !args.contains("--simulate-store")
        #else
        if #available(iOS 17.4, *) {
            if case .testFlight = try? await AppDistributor.current { return true }
            return false
        }
        // iOS 17.0–17.3 predates AppDistributor. Only trust a verified sandbox transaction.
        if case .verified(let transaction) = try? await AppTransaction.shared {
            return transaction.environment == .sandbox
        }
        return false
        #endif
    }
}

struct ServerRoot: View {
    @State private var store: TournamentStore
    @State private var player: PlayerStore
    let allowTesting: Bool
    init(server: AppServer, allowTesting: Bool) {
        self.allowTesting = allowTesting
        _store = State(initialValue: TournamentStore(server: server))
        _player = State(initialValue: PlayerStore(server: server))
    }
    var body: some View { RootView(allowTesting: allowTesting).environment(store).environment(player) }
}

struct RootView: View {
    let allowTesting: Bool
    @Environment(PlayerStore.self) private var player
    @AppStorage("accountNudgeDismissed") private var accountNudgeDismissed = false
    @State private var account = false
    @Environment(TournamentStore.self) private var store
    @State private var path: [String] = []
    @State private var input = ""
    @State private var search = ""
    @State private var codeError: String?
    @State private var settings = false
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $path) {
                List {
                    if store.server != .production {
                        Label(store.server.label, systemImage: "testtube.2").foregroundStyle(.orange)
                    }
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(L10n.text("home.title"), systemImage: "trophy.fill")
                                .font(.title2.bold()).foregroundStyle(.tint)
                            Text(L10n.text("home.subtitle"))
                                .foregroundStyle(.secondary)
                        }.padding(.vertical, 10)
                        TextField(L10n.text("home.code"), text: $input)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .submitLabel(.go).onSubmit(openCode)
                            .accessibilityIdentifier("tournament-code")
                        Button(L10n.text("home.open"), systemImage: "arrow.right.circle.fill", action: openCode)
                            .accessibilityIdentifier("open-tournament")
                        if let codeError { Text(codeError).foregroundStyle(.red) }
                    }
                    if let error = store.storageError { Section { Notice(text: error) } }
                    Section(L10n.text("home.public")) {
                        if let error = store.listError {
                            Notice(text: error)
                            Button(L10n.text("action.reload")) { Task { await store.discover() } }
                        }
                        if store.loading.contains("index") && store.tournaments.isEmpty { ProgressView(L10n.text("home.loading")) }
                        ForEach(store.tournaments.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.code.contains(search.lowercased()) }) { tournament in
                            NavigationLink(value: tournament.code) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(tournament.name).font(.headline)
                                    if let location = tournament.location, !location.isEmpty {
                                        Label(location, systemImage: "mappin.and.ellipse").font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Text(tournament.code).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }.padding(.vertical, 5)
                            }
                        }
                        if store.tournaments.isEmpty && !store.loading.contains("index") && store.listError == nil {
                            Text(L10n.text("home.empty")).foregroundStyle(.secondary)
                        }
                    }
                }
                .navigationTitle("turnie.re")
                .searchable(text: $search, prompt: L10n.text("home.search"))
                .navigationDestination(for: String.self) { TournamentView(code: $0) }
                .toolbar { Button(L10n.text("settings.title"), systemImage: "gearshape") { settings = true } }
                .refreshable { await store.discover() }
                .task { await store.discover() }
            }.tabItem { Label(L10n.text("tab.discover"), systemImage: "trophy") }.tag(0)

            NavigationStack {
                List {
                    if !player.signedIn && !accountNudgeDismissed {
                        Section {
                            Text(L10n.text("account.nudge.title")).font(.headline)
                            Text(L10n.text("account.nudge.body")).foregroundStyle(.secondary)
                            Button(L10n.text("account.signIn")) { account = true }
                                .accessibilityIdentifier("saved-sign-in")
                            Button(L10n.text("account.nudge.dismiss")) { accountNudgeDismissed = true }
                                .accessibilityIdentifier("dismiss-account-nudge")
                        }
                    }
                    if store.library.entries.isEmpty {
                        ContentUnavailableView {
                            Label(L10n.text("saved.empty.title"), systemImage: "star")
                        } description: {
                            Text(L10n.text("saved.empty.body"))
                        } actions: {
                            Button(L10n.text("home.search"), systemImage: "magnifyingglass") {
                                path.removeAll()
                                tab = 0
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("find-tournament")
                        }
                    }
                    ForEach(store.library.entries) { entry in
                        NavigationLink { TournamentView(code: entry.id) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(entry.tournament.name).font(.headline)
                                if let team = entry.tournament.teams.first(where: { $0.id == entry.favoriteTeamID }) {
                                    Label(team.name, systemImage: "star.fill").foregroundStyle(.tint)
                                }
                                Text(L10n.format("updated", entry.fetchedAt.formatted(date: .abbreviated, time: .shortened)))
                                    .font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 5)
                        }.swipeActions { Button(L10n.text("action.remove"), role: .destructive) { store.remove(entry.id) } }
                    }
                }.navigationTitle(L10n.text("tab.saved"))
                    .toolbar { Button(L10n.text("settings.title"), systemImage: "gearshape") { settings = true } }
            }.tabItem { Label(L10n.text("tab.saved"), systemImage: "star") }.tag(1)
        }
        .sheet(isPresented: $settings) { SettingsView(allowTesting: allowTesting) }
        .sheet(isPresented: $account) { AccountView(server: store.server) }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--reset-demo") {
                accountNudgeDismissed = false
            }
            #endif
        }
    }
    private func openCode() {
        do {
            if input.contains("://"), let host = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines))?.host,
               host != store.server.webURL?.host { codeError = L10n.text("server.wrongLink"); return }
            let code = try TournamentCode.parse(input); codeError = nil; path.append(code)
        }
        catch { codeError = L10n.message(for: error) }
    }
}

struct Notice: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.subheadline).foregroundStyle(.secondary).accessibilityElement(children: .combine)
    }
}

struct SettingsView: View {
    let allowTesting: Bool
    @State private var editingServer = false
    @Environment(TournamentStore.self) private var store
    @State private var account = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "system"
    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.text("settings.appearance")) {
                    Picker(L10n.text("settings.theme"), selection: $appearance) {
                        Text(L10n.text("theme.system")).tag("system"); Text(L10n.text("theme.light")).tag("light"); Text(L10n.text("theme.dark")).tag("dark")
                    }
                }
                Section(L10n.text("account.title")) {
                    Button(L10n.text("account.title")) { account = true }
                    Text(store.server.label)
                        .font(.footnote).foregroundStyle(.secondary)
                        .accessibilityIdentifier("account-environment")
                }
                Section(L10n.text("settings.about")) {
                    Text(L10n.text("settings.local"))
                    Text(L10n.text("settings.refresh"))
                    Link(L10n.text("link.website"), destination: URL(string: "https://turnie.re")!)
                    Link(L10n.text("link.support"), destination: URL(string: "https://turnie.re/support")!)
                    Link(L10n.text("link.privacy"), destination: URL(string: "https://turnie.re/app-privacy")!)
                        .accessibilityIdentifier("privacy-link")
                    let version = Text(L10n.format("version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("app-version")
                    if allowTesting {
                        version.onTapGesture(count: 3) { editingServer = true }
                    } else {
                        version
                    }
                }
            }.sheet(isPresented: $account) { AccountView(server: store.server) }
                .sheet(isPresented: $editingServer) { BackendSettings(server: store.server) }
                .navigationTitle(L10n.text("settings.title"))
                .toolbar { Button(L10n.text("action.done")) { dismiss() } }
        }
    }
}
