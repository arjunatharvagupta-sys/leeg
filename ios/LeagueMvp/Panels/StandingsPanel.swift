import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/panels/StandingsPanel.tsx.
struct StandingsPanel: View {
    let leagueId: UUID
    let sport: SportDef
    let seasons: [Season]
    let players: [Player]
    let onOpenPlayer: (UUID) -> Void

    @State private var seasonId: UUID?
    @State private var rows: [StandingRow] = []
    @State private var loading = false
    @State private var error = ""

    private let client = SupabaseEnv.client

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if seasons.isEmpty {
                Text("Create a season first, then add matches to see standings.")
                    .font(.system(size: 14))
                    .foregroundColor(.paperDim)
                    .padding(.vertical, 38)
            } else {
                LPField(label: "Season") {
                    LPSelectOptional(
                        selection: $seasonId,
                        options: seasons.map { (Optional($0.id), $0.name) }
                    )
                }
                .padding(.vertical, 14)

                if !error.isEmpty {
                    Text(error).font(.system(size: 12)).foregroundColor(.danger).padding(.bottom, 10)
                }

                if loading {
                    Text("Loading…")
                        .font(.system(size: 14))
                        .foregroundColor(.paperDim)
                        .padding(.vertical, 38)
                } else if rows.isEmpty {
                    Text("No completed matches in this season yet.")
                        .font(.system(size: 14))
                        .foregroundColor(.paperDim)
                        .padding(.vertical, 38)
                } else {
                    table
                }
            }
        }
        .onAppear {
            if seasonId == nil { seasonId = seasons.first?.id }
        }
        .task(id: seasonId) { await load() }
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                headerCell("#", width: 30, center: true)
                headerCell("Name", width: nil, center: false)
                headerCell("W", width: 30, center: true)
                headerCell("L", width: 30, center: true)
                headerCell(sport.statLabel, width: 74, center: true)
                headerCell("Pts", width: 44, center: true)
            }
            .padding(.vertical, 12)

            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                HStack(spacing: 12) {
                    Text("\(index + 1)")
                        .font(.system(size: 14))
                        .foregroundColor(.paperDim)
                        .frame(width: 30, alignment: .center)
                    nameCell(row)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(row.wins)")
                        .font(.system(size: 14))
                        .foregroundColor(.paper)
                        .frame(width: 30, alignment: .center)
                    Text("\(row.losses)")
                        .font(.system(size: 14))
                        .foregroundColor(.paper)
                        .frame(width: 30, alignment: .center)
                    Text("\(row.points_for)–\(row.points_against)")
                        .font(.system(size: 14))
                        .foregroundColor(.paper)
                        .frame(width: 74, alignment: .center)
                    Text("\(row.points)")
                        .display(size: 15, color: .lime)
                        .frame(width: 44, alignment: .center)
                }
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.lineSoft).frame(height: 1)
                }
            }
        }
        .padding(.horizontal, 10)
        .background(Color(hex: 0x04170f, alpha: 0.36))
        .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
    }

    private func headerCell(_ title: String, width: CGFloat?, center: Bool) -> some View {
        Text(title)
            .display(size: 11, tracking: 0.12, color: .lime)
            .frame(width: width, alignment: center ? .center : .leading)
    }

    @ViewBuilder
    private func nameCell(_ row: StandingRow) -> some View {
        let isPlayer = row.contestant_type == "player"
            && row.contestant_id.map { id in players.contains { $0.id == id } } ?? false
        if isPlayer, let id = row.contestant_id {
            Button {
                onOpenPlayer(id)
            } label: {
                Text(row.contestant_name ?? "—")
                    .font(.system(size: 14))
                    .foregroundColor(.lime)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
        } else {
            Text(row.contestant_name ?? "—")
                .font(.system(size: 14))
                .foregroundColor(.paper)
                .lineLimit(1)
        }
    }

    private func load() async {
        guard let seasonId else {
            rows = []
            return
        }
        loading = true
        error = ""
        defer { loading = false }
        do {
            var list: [StandingRow] = try await client.from("standings")
                .select()
                .eq("league_id", value: leagueId)
                .eq("season_id", value: seasonId)
                .execute().value
            // Same tiebreaker order as the web app: points → wins → diff → for → name.
            list.sort {
                if $0.points != $1.points { return $0.points > $1.points }
                if $0.wins != $1.wins { return $0.wins > $1.wins }
                if $0.score_difference != $1.score_difference { return $0.score_difference > $1.score_difference }
                if $0.points_for != $1.points_for { return $0.points_for > $1.points_for }
                return ($0.contestant_name ?? "") < ($1.contestant_name ?? "")
            }
            rows = list
        } catch {
            error = friendly(error)
        }
    }
}
