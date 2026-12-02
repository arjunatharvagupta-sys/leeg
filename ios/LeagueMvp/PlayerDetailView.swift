import LeagueCore
import SwiftUI

/// Port of web/src/components/PlayerDetail.tsx.
struct PlayerDetailView: View {
    struct HistoryRow: Identifiable {
        let id = UUID()
        let seasonName: String
        let opponent: String
        let score: String
        let outcome: String // W | L | D
        let date: String?
    }

    let player: Player
    let players: [Player]
    let matches: [MatchWithDetails]
    let seasons: [Season]
    let sport: SportDef
    let scoringRules: ScoringRules?
    let onBack: () -> Void

    private var stats: (played: Int, wins: Int, draws: Int, losses: Int, points: Int, history: [HistoryRow]) {
        let played = matches.filter { m in
            m.sides.contains { $0.player_id == player.id } && m.result != nil
        }
        var wins = 0
        var draws = 0
        var losses = 0
        var history: [HistoryRow] = []
        let byId = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })

        for m in played {
            guard let side = m.sides.first(where: { $0.player_id == player.id }),
                  let result = m.result else { continue }
            let outcome: String
            if result.winner_side == nil {
                outcome = "D"
            } else if result.winner_side == side.side_number {
                outcome = "W"
            } else {
                outcome = "L"
            }
            switch outcome {
            case "W": wins += 1
            case "D": draws += 1
            default: losses += 1
            }

            let opponent = m.sides.first { $0.side_number != side.side_number }
            let opponentName = opponent?.player_id.flatMap { byId[$0]?.name } ?? "Unknown"
            history.append(HistoryRow(
                seasonName: seasons.first { $0.id == m.match.season_id }?.name ?? "Unknown season",
                opponent: opponentName,
                score: formatResultScore(result),
                outcome: outcome,
                date: formatDate(m.match.scheduled_at ?? m.match.created_at)
            ))
        }

        history.sort { ($0.date ?? "") > ($1.date ?? "") }

        let rules = scoringRules ?? sport.scoringRules
        let points = wins * rules.effectiveWin + draws * rules.effectiveDraw + losses * rules.effectiveLoss
        return (played.count, wins, draws, losses, points, history)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LPLink(title: "← Back", small: true) { onBack() }
                .padding(.top, 14)

            Text(player.name)
                .display(size: 40)
                .padding(.top, 8)

            statsGrid

            Text("Match history")
                .display(size: 20, color: .lime)
                .padding(.vertical, 14)

            if stats.history.isEmpty {
                Text("No completed matches yet.")
                    .font(.system(size: 14))
                    .foregroundColor(.paperDim)
                    .padding(.vertical, 32)
            } else {
                ForEach(stats.history) { row in
                    ListRow {
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.opponent)
                                    .font(.system(size: 15))
                                    .fontWeight(.semibold)
                                    .foregroundColor(.paper)
                                Text([row.seasonName, row.date].compactMap { $0 }.joined(separator: " · "))
                                    .font(.system(size: 11))
                                    .foregroundColor(.paperDim)
                            }
                            Spacer()
                            Text(row.score)
                                .font(.system(size: 12))
                                .foregroundColor(.paperDim)
                            OutcomePill(outcome: row.outcome)
                        }
                    }
                }
            }
        }
    }

    private var statsGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
            statCell("Played", value: stats.played)
            statCell("Wins", value: stats.wins)
            statCell("Draws", value: stats.draws)
            statCell("Losses", value: stats.losses)
            statCell("Points", value: stats.points)
        }
        .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
        .padding(.vertical, 26)
    }

    private func statCell(_ label: String, value: Int) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .display(size: 36, color: .lime)
            Text(label)
                .display(size: 11, tracking: 0.1)
                .foregroundColor(.paperDim)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color.lineSoft).frame(width: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.lineSoft).frame(height: 1)
        }
    }
}
