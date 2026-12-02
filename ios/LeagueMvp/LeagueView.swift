import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/LeagueView.tsx.
struct LeagueView: View {
    enum Tab: String, CaseIterable {
        case standings, matches, brackets, players, seasons
    }

    let leagueId: UUID
    let userId: UUID
    let onBack: () -> Void

    @State private var league: League?
    @State private var seasons: [Season] = []
    @State private var players: [Player] = []
    @State private var teams: [Team] = []
    @State private var matches: [MatchWithDetails] = []
    @State private var tab: Tab = .standings
    @State private var selectedPlayer: Player?
    @State private var loading = true
    @State private var error = ""
    @State private var confirmDelete = false
    @State private var confirmRegenerate = false

    private let client = SupabaseEnv.client
    private var sport: SportDef { Sports.sportById(league?.sport) }
    private var isOwner: Bool { league?.owner_id == userId }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading

                if !error.isEmpty {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundColor(.danger)
                        .padding(.vertical, 12)
                }

                if loading {
                    Text("Loading…")
                        .font(.system(size: 14))
                        .foregroundColor(.paperDim)
                        .padding(.vertical, 38)
                } else if league == nil {
                    FormCard {
                        Text("League not found or you do not have access to it.")
                            .font(.system(size: 13))
                            .foregroundColor(.danger)
                        LPLink(title: "← Back to leagues") { onBack() }
                    }
                    .padding(.top, 20)
                } else if let selectedPlayer {
                    PlayerDetailView(
                        player: selectedPlayer,
                        players: players,
                        matches: matches,
                        seasons: seasons,
                        sport: sport,
                        scoringRules: league?.scoring_rules,
                        onBack: { self.selectedPlayer = nil }
                    )
                } else {
                    LPTabBar(
                        tabs: Tab.allCases.map(\.rawValue),
                        selection: Binding(
                            get: { tab.rawValue },
                            set: { tab = Tab(rawValue: $0) ?? .standings }
                        )
                    )

                    switch tab {
                    case .standings:
                        StandingsPanel(
                            leagueId: leagueId,
                            sport: sport,
                            seasons: seasons,
                            players: players,
                            onOpenPlayer: openPlayer
                        )
                    case .matches:
                        MatchesPanel(
                            leagueId: leagueId,
                            sport: sport,
                            scoringRules: league?.scoring_rules,
                            seasons: seasons,
                            players: players,
                            teams: teams,
                            matches: matches,
                            isOwner: isOwner,
                            reload: load
                        )
                    case .brackets:
                        BracketsPanel(
                            leagueId: leagueId,
                            sport: sport,
                            seasons: seasons,
                            players: players,
                            teams: teams,
                            isOwner: isOwner
                        )
                    case .players:
                        PlayersPanel(
                            players: players,
                            joinCode: league?.join_code,
                            isOwner: isOwner,
                            onRegenerate: regenerateCode,
                            onOpen: { selectedPlayer = $0 },
                            reload: load
                        )
                    case .seasons:
                        SeasonsPanel(
                            leagueId: leagueId,
                            seasons: seasons,
                            isOwner: isOwner,
                            reload: load
                        )
                    }

                    if isOwner {
                        dangerZone
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 60)
        }
        .task { await load() }
        .confirmationDialog(
            "Delete league?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete league", role: .destructive) {
                Task { await deleteLeague() }
            }
        } message: {
            Text("Delete \"\(league?.name ?? "")\" and all its seasons, players, matches, and results? This cannot be undone.")
        }
        .confirmationDialog(
            "Change the join code?",
            isPresented: $confirmRegenerate,
            titleVisibility: .visible
        ) {
            Button("Change code") {
                Task { await regenerateCode() }
            }
        } message: {
            Text("The old code will stop working.")
        }
    }

    // MARK: - Heading

    private var heading: some View {
        VStack(alignment: .leading, spacing: 14) {
            LPLink(title: "← Leagues", small: true) { onBack() }
            Eyebrow(text: "02 / LEAGUE CONTROL ROOM")

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 16) {
                    Text(league?.name ?? "…")
                        .display(size: 44)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let league {
                        StatusPill(text: isOwner ? "OWNER" : "MEMBER", color: .lime)
                    }
                }
                Text("\(sport.label) · \(isOwner ? "Private competition" : "Shared competition")")
                    .font(.system(size: 12))
                    .textCase(.uppercase)
                    .tracking(1.1)
                    .foregroundColor(.paperDim)
            }
        }
        .padding(.bottom, 24)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.line).frame(height: 1)
        }
        .padding(.top, 10)
    }

    private var dangerZone: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Danger zone")
                .display(size: 22, color: .danger)
            Text("Delete this league, its seasons, players, matches, and results. This cannot be undone.")
                .font(.system(size: 12))
                .foregroundColor(.paperDim)
            LPButton(title: "Delete league", kind: .danger, small: true) {
                confirmDelete = true
            }
        }
        .padding(.vertical, 20)
        .padding(.top, 50)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.danger.opacity(0.55)).frame(height: 1)
        }
    }

    // MARK: - Data

    private func load() async {
        error = ""
        loading = true
        defer { loading = false }
        do {
            let l: League? = try await client.from("leagues")
                .select()
                .eq("id", value: leagueId)
                .maybeSingle()
                .execute().value
            league = l

            async let seasonsReq: [Season] = client.from("seasons")
                .select().eq("league_id", value: leagueId).order("created_at").execute().value
            async let playersReq: [Player] = client.from("players")
                .select().eq("league_id", value: leagueId).order("name").execute().value
            async let teamsReq: [Team] = client.from("teams")
                .select().eq("league_id", value: leagueId).order("name").execute().value
            async let matchesReq: [Match] = client.from("matches")
                .select().eq("league_id", value: leagueId).order("created_at", ascending: false).execute().value

            let (s, p, t, ms) = try await (seasonsReq, playersReq, teamsReq, matchesReq)
            seasons = s
            players = p
            teams = t

            let matchIds = ms.map(\.id)
            var sides: [MatchSide] = []
            var results: [MatchResult] = []
            if !matchIds.isEmpty {
                async let sidesReq: [MatchSide] = client.from("match_sides")
                    .select().in("match_id", values: matchIds).execute().value
                async let resultsReq: [MatchResult] = client.from("match_results")
                    .select().in("match_id", values: matchIds).execute().value
                (sides, results) = try await (sidesReq, resultsReq)
            }

            matches = ms.map { m in
                MatchWithDetails(
                    match: m,
                    sides: sides.filter { $0.match_id == m.id }
                        .sorted { $0.side_number < $1.side_number },
                    result: results.first { $0.match_id == m.id }
                )
            }
        } catch {
            error = friendly(error)
        }
    }

    private func openPlayer(_ id: UUID) {
        if let p = players.first(where: { $0.id == id }) {
            selectedPlayer = p
        }
    }

    private func regenerateCode() async {
        do {
            _ = try await client.rpc(
                "regenerate_join_code",
                params: ["p_league_id": leagueId.uuidString]
            ).execute().value as String
            await load()
        } catch {
            error = friendly(error)
        }
    }

    private func deleteLeague() async {
        do {
            try await client.from("leagues")
                .delete()
                .eq("id", value: leagueId)
                .execute()
            onBack()
        } catch {
            error = friendly(error)
        }
    }
}
