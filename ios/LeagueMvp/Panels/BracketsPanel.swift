import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/panels/BracketsPanel.tsx.
struct BracketsPanel: View {
    let leagueId: UUID
    let sport: SportDef
    let seasons: [Season]
    let players: [Player]
    let teams: [Team]
    let isOwner: Bool

    @State private var seasonId: UUID?
    @State private var standings: [StandingRow] = []
    @State private var brackets: [Bracket] = []
    @State private var bracketMatches: [BracketMatch] = []
    @State private var loading = false
    @State private var error = ""

    // Generate form
    @State private var showForm = false
    @State private var name = "Playoffs"
    @State private var mode: Mode = .seeded
    @State private var busy = false

    private enum Mode: String, Hashable {
        case seeded, random
    }

    private let client = SupabaseEnv.client

    /// Seeding order: standings first, then unplayed roster members alphabetically.
    private var ranked: [RankedContestant] {
        var rows: [RankedContestant] = standings.map {
            RankedContestant(id: $0.contestant_id ?? $0.side_id, type: $0.contestant_type, name: $0.contestant_name ?? "Unknown")
        }
        var used = Set(rows.map(\.id))
        let roster = (sport.usesTeams ? teams : players).sorted { $0.name < $1.name }
        for contestant in roster where !used.contains(contestant.id) {
            rows.append(RankedContestant(id: contestant.id, type: sport.usesTeams ? "team" : "player", name: contestant.name))
            used.insert(contestant.id)
        }
        return rows
    }

    private var roster: [RankedContestant] {
        (sport.usesTeams ? teams : players).map {
            RankedContestant(id: $0.id, type: sport.usesTeams ? "team" : "player", name: $0.name)
        }
    }

    private var byId: [UUID: BracketMatch] {
        Dictionary(uniqueKeysWithValues: bracketMatches.map { ($0.id, $0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if seasons.isEmpty {
                Text("Create a season first, then generate a playoff bracket from its standings.")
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

                if isOwner && !showForm {
                    LPButton(title: "Generate bracket") { showForm = true }
                        .padding(.vertical, 6)
                }

                if isOwner && showForm { generateForm }

                if loading {
                    Text("Loading…")
                        .font(.system(size: 14))
                        .foregroundColor(.paperDim)
                        .padding(.vertical, 38)
                } else if brackets.isEmpty {
                    Text("No brackets for this season yet.")
                        .font(.system(size: 14))
                        .foregroundColor(.paperDim)
                        .padding(.vertical, 38)
                } else {
                    ForEach(brackets) { bracket in
                        bracketView(bracket)
                    }
                }
            }
        }
        .onAppear {
            if seasonId == nil { seasonId = seasons.first?.id }
        }
        .task(id: seasonId) { await load() }
    }

    // MARK: - Generate form

    private var generateForm: some View {
        FormCard {
            Text("Generate bracket")
                .display(size: 22)
            LPField(label: "Name") {
                LPInput(placeholder: "Playoffs", text: $name)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Ordering")
                    .display(size: 11, tracking: 0.11, color: .paperDim)
                modeOption(.seeded, "Seeded — by standings, top seeds get byes")
                modeOption(.random, "Random — shuffle the whole roster")
            }
            Text(mode == .seeded
                ? "Seeded from this season's standings; unplayed \(sport.usesTeams ? "teams" : "players") follow alphabetically."
                : "Everyone on the roster gets a random slot — no seeds, no standings involved.")
                .font(.system(size: 12))
                .foregroundColor(.paperDim)
            LPButton(title: busy ? "Generating…" : "Create bracket", disabled: busy || (mode == .seeded ? ranked : roster).count < 2) {
                Task { await generate() }
            }
            LPLink(title: "Cancel", small: true) { showForm = false }
        }
        .padding(.top, 8)
    }

    private func modeOption(_ option: Mode, _ label: String) -> some View {
        Button {
            mode = option
        } label: {
            HStack(spacing: 9) {
                Image(systemName: mode == option ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 15))
                    .foregroundColor(.lime)
                Text(label)
                    .font(.system(size: 13))
                    .foregroundColor(.paperDim)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bracket display

    private func bracketView(_ bracket: Bracket) -> some View {
        let matches = bracketMatches.filter { $0.bracket_id == bracket.id }
        let champName = championName(in: matches)
        let rounds = Array(Set(matches.map(\.round))).sorted()

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(bracket.name)
                    .display(size: 22)
                Spacer()
                if isOwner {
                    LPButton(title: "Delete", kind: .ghost, small: true) {
                        Task { await removeBracket(bracket) }
                    }
                }
            }
            .padding(.top, 20)

            if let champName {
                HStack {
                    Text("🏆 \(champName) wins \(bracket.name)!")
                        .font(.system(size: 14))
                        .fontWeight(.bold)
                        .foregroundColor(.lime)
                    Spacer()
                }
                .padding(14)
                .background(Color.limeSoft)
                .overlay(Rectangle().stroke(Color.lime, lineWidth: 1))
                .padding(.vertical, 12)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(rounds, id: \.self) { round in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(round == rounds.max() ? "Final" : "Round \(round)")
                                .display(size: 12, color: .lime)
                            ForEach(
                                matches.filter { $0.round == round }.sorted { $0.position < $1.position },
                                id: \.id
                            ) { match in
                                BracketMatchCard(
                                    match: match,
                                    scoreLabel: sport.scoreLabel,
                                    name1: sideLabel(match, side: 1),
                                    name2: sideLabel(match, side: 2),
                                    winner: resolveWinner(match),
                                    enterable: isEnterable(match),
                                    isOwner: isOwner,
                                    onSave: saveResult
                                )
                            }
                        }
                        .frame(minWidth: 215, alignment: .leading)
                    }
                }
                .padding(.vertical, 10)
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.lineSoft).frame(height: 1)
            }
        }
    }

    // MARK: - Bracket match card

    private struct BracketMatchCard: View {
        let match: BracketMatch
        let scoreLabel: String
        let name1: (name: String, decided: Bool)
        let name2: (name: String, decided: Bool)
        let winner: Int?
        let enterable: Bool
        let isOwner: Bool
        let onSave: (BracketMatch, Int, Int) async -> Bool

        @State private var showForm = false
        @State private var s1 = ""
        @State private var s2 = ""
        @State private var error = ""
        @State private var busy = false

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                LPMatchup(
                    name1: name1.name,
                    center: hasResult ? "\(match.side_1_score)–\(match.side_2_score)" : (winner != nil ? "advances" : "vs"),
                    name2: name2.name,
                    winner: winner
                )
                .font(.system(size: 14))

                if isOwner && enterable && !showForm {
                    LPLink(title: "Enter result", small: true) { showForm = true }
                }
                if isOwner && hasResult && !showForm {
                    LPLink(title: "Update", small: true) {
                        s1 = String(match.side_1_score)
                        s2 = String(match.side_2_score)
                        showForm = true
                    }
                }

                if isOwner && showForm {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            scoreField(name1.name, text: $s1)
                            scoreField(name2.name, text: $s2)
                        }
                        if !error.isEmpty {
                            Text(error).font(.system(size: 12)).foregroundColor(.danger)
                        }
                        HStack(spacing: 12) {
                            LPButton(title: busy ? "Saving…" : "Save result", small: true) {
                                Task { await submit() }
                            }
                            LPLink(title: "Cancel", small: true) { showForm = false }
                        }
                    }
                }
            }
            .padding(13)
            .background(Color.cardBg)
            .overlay(alignment: .leading) {
                Rectangle().fill(Color.lime).frame(width: 3)
            }
            .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
        }

        private var hasResult: Bool { winner != nil }

        private func scoreField(_ label: String, text: Binding<String>) -> some View {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(label) · \(scoreLabel)")
                    .font(.system(size: 11))
                    .foregroundColor(.paperDim)
                TextField("0", text: text)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 15))
                    .foregroundColor(.paper)
                    .padding(.vertical, 8)
                    .background(Color.inputBg)
                    .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func submit() async {
            guard let v1 = Int(s1), let v2 = Int(s2), v1 >= 0, v2 >= 0 else {
                error = "Enter whole numbers ≥ 0 for \(scoreLabel.lowercased())."
                return
            }
            if v1 == v2 {
                error = "Knockout matches can't be tied — the scores must differ."
                return
            }
            busy = true
            error = ""
            let ok = await onSave(match, v1, v2)
            busy = false
            if ok {
                showForm = false
                s1 = ""
                s2 = ""
            }
        }
    }

    // MARK: - Side labels

    /// The name of the bracket champion: the final match's resolved winner.
    private func championName(in matches: [BracketMatch]) -> String? {
        guard let champ = finalMatch(matches),
              let winner = resolveWinner(champ),
              let id = sideContestantId(champ, side: winner, byId: byId)
        else { return nil }
        return contestantName(id)
    }

    private func contestantName(_ id: UUID) -> String? {
        (sport.usesTeams ? teams : players).first { $0.id == id }?.name
    }

    private func sideLabel(_ match: BracketMatch, side: Int) -> (name: String, decided: Bool) {
        switch sideInput(match, side: side) {
        case .bye:
            return ("Bye", false)
        case .contestant(let playerId, let teamId):
            return (contestantName(playerId ?? teamId ?? UUID()) ?? "Unknown", true)
        case .source(let matchId):
            if let cid = sideContestantId(match, side: side, byId: byId) {
                return (contestantName(cid) ?? "Unknown", true)
            }
            if let src = byId[matchId] {
                return ("Winner of R\(src.round) · #\(src.position + 1)", false)
            }
            return ("TBD", false)
        }
    }

    // MARK: - Data

    private func load() async {
        guard let seasonId else {
            brackets = []
            bracketMatches = []
            return
        }
        loading = true
        error = ""
        defer { loading = false }
        do {
            var rows: [StandingRow] = try await client.from("standings")
                .select()
                .eq("league_id", value: leagueId)
                .eq("season_id", value: seasonId)
                .execute().value
            rows.sort {
                if $0.points != $1.points { return $0.points > $1.points }
                if $0.wins != $1.wins { return $0.wins > $1.wins }
                if $0.score_difference != $1.score_difference { return $0.score_difference > $1.score_difference }
                if $0.points_for != $1.points_for { return $0.points_for > $1.points_for }
                return ($0.contestant_name ?? "") < ($1.contestant_name ?? "")
            }
            standings = rows

            let list: [Bracket] = try await client.from("brackets")
                .select()
                .eq("league_id", value: leagueId)
                .eq("season_id", value: seasonId)
                .order("created_at")
                .execute().value
            brackets = list

            if !list.isEmpty {
                let matches: [BracketMatch] = try await client.from("bracket_matches")
                    .select()
                    .in("bracket_id", values: list.map(\.id))
                    .order("round")
                    .order("position")
                    .execute().value
                bracketMatches = matches
            } else {
                bracketMatches = []
            }
        } catch {
            error = bracketFriendly(error)
        }
    }

    private func generate() async {
        let contestants: [RankedContestant]
        switch mode {
        case .seeded:
            contestants = ranked
        case .random:
            contestants = roster.shuffled()
        }
        guard contestants.count >= 2 else { return }
        busy = true
        error = ""
        let built = buildBracket(
            leagueId: leagueId,
            seasonId: seasonId ?? UUID(),
            name: name.trimmed.isEmpty ? "Playoffs" : name.trimmed,
            ranked: contestants
        )
        do {
            try await client.from("brackets").insert([
                "id": .string(built.bracket.id.uuidString),
                "league_id": .string(built.bracket.league_id.uuidString),
                "season_id": .string(built.bracket.season_id.uuidString),
                "name": .string(built.bracket.name),
                "created_at": .string(built.bracket.created_at),
            ]).execute()

            do {
                try await client.from("bracket_matches").insert(
                    built.matches.map(bracketMatchRow)
                ).execute()
            } catch {
                // Remove the orphaned bracket, same as the web.
                try? await client.from("brackets").delete().eq("id", value: built.bracket.id).execute()
                throw error
            }

            name = "Playoffs"
            mode = .seeded
            showForm = false
            await load()
        } catch {
            error = bracketFriendly(error)
        }
        busy = false
    }

    private func bracketMatchRow(_ m: BracketMatch) -> [String: FlexJSON] {
        [
            "id": .string(m.id.uuidString),
            "bracket_id": .string(m.bracket_id.uuidString),
            "league_id": .string(m.league_id.uuidString),
            "round": .number(Double(m.round)),
            "position": .number(Double(m.position)),
            "player_1_id": m.player_1_id.map { .string($0.uuidString) } ?? .null,
            "team_1_id": m.team_1_id.map { .string($0.uuidString) } ?? .null,
            "player_2_id": m.player_2_id.map { .string($0.uuidString) } ?? .null,
            "team_2_id": m.team_2_id.map { .string($0.uuidString) } ?? .null,
            "source_match_1_id": m.source_match_1_id.map { .string($0.uuidString) } ?? .null,
            "source_match_2_id": m.source_match_2_id.map { .string($0.uuidString) } ?? .null,
            "winner_side": .null,
            "side_1_score": .number(0),
            "side_2_score": .number(0),
            "details": .null,
            "recorded_at": .null,
            "created_at": .string(m.created_at),
            "updated_at": .string(m.updated_at),
        ]
    }

    private func saveResult(_ match: BracketMatch, s1: Int, s2: Int) async -> Bool {
        let winner: Int = s1 > s2 ? 1 : 2
        do {
            try await client.from("bracket_matches")
                .update([
                    "winner_side": .number(Double(winner)),
                    "side_1_score": .number(Double(s1)),
                    "side_2_score": .number(Double(s2)),
                    "recorded_at": .string(Date().isoString()),
                ])
                .eq("id", value: match.id)
                .execute()
            await load()
            return true
        } catch {
            error = friendly(error)
            return false
        }
    }

    private func removeBracket(_ bracket: Bracket) async {
        do {
            try await client.from("brackets")
                .delete()
                .eq("id", value: bracket.id)
                .execute()
            await load()
        } catch {
            error = friendly(error)
        }
    }

    /// The web surfaces a friendlier message when the brackets migration is missing.
    private func bracketFriendly(_ error: Error) -> String {
        let message = friendly(error)
        if message.lowercased().contains("does not exist") {
            return "The brackets feature needs its database migration — run migration_brackets.sql in the Supabase SQL Editor, then reload."
        }
        return message
    }
}
