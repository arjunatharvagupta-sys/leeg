import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/panels/MatchesPanel.tsx.
struct MatchesPanel: View {
    let leagueId: UUID
    let sport: SportDef
    let scoringRules: ScoringRules?
    let seasons: [Season]
    let players: [Player]
    let teams: [Team]
    let matches: [MatchWithDetails]
    let isOwner: Bool
    let reload: () async -> Void

    // New match form
    @State private var seasonId: UUID?
    @State private var side1Id: UUID?
    @State private var side2Id: UUID?
    @State private var scheduledAt: Date?
    @State private var location = ""
    @State private var error = ""
    @State private var busy = false

    // Season filter
    @State private var seasonFilter: UUID?

    private let client = SupabaseEnv.client

    private var contestantOptions: [(UUID, String)] {
        sport.usesTeams
            ? teams.map { ($0.id, $0.name) }
            : players.map { ($0.id, $0.name) }
    }

    private var contestantLabel: String {
        sport.usesTeams ? "team" : "player"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isOwner { newMatchForm }

            if !error.isEmpty {
                Text(error).font(.system(size: 12)).foregroundColor(.danger).padding(.vertical, 10)
            }

            LPField(label: "Season") {
                LPSelectOptional(
                    selection: $seasonFilter,
                    options: [(nil, "All seasons")] + seasons.map { (Optional($0.id), $0.name) }
                )
            }
            .padding(.top, 16)
            .padding(.bottom, 8)

            if filtered.isEmpty {
                Text(matches.isEmpty ? "No matches yet." : "No matches in this season.")
                    .font(.system(size: 14))
                    .foregroundColor(.paperDim)
                    .padding(.vertical, 38)
            } else {
                section("Upcoming", matches: upcoming)
                section("Played", matches: played)
                if !cancelled.isEmpty {
                    section("Cancelled", matches: cancelled, muted: true)
                }
            }
        }
    }

    // MARK: - New match form

    private var newMatchForm: some View {
        FormCard {
            Text("New match")
                .display(size: 22)

            if seasons.isEmpty {
                Text("Create a season first.")
                    .font(.system(size: 13))
                    .foregroundColor(.paperDim)
            } else if contestantOptions.count < 2 {
                Text("Add at least two \(contestantLabel)s first.")
                    .font(.system(size: 13))
                    .foregroundColor(.paperDim)
            } else {
                LPField(label: "Season") {
                    LPSelectOptional(
                        selection: $seasonId,
                        options: seasons.map { (Optional($0.id), $0.name) }
                    )
                }
                HStack(spacing: 12) {
                    LPField(label: "\(contestantLabel == "team" ? "Team" : "Player") 1") {
                        LPSelectOptional(
                            selection: $side1Id,
                            options: contestantOptions.map { (Optional($0.0), $0.1) }
                        )
                    }
                    LPField(label: "\(contestantLabel == "team" ? "Team" : "Player") 2") {
                        LPSelectOptional(
                            selection: $side2Id,
                            options: contestantOptions.map { (Optional($0.0), $0.1) }
                        )
                    }
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Date & time")
                            .display(size: 11, tracking: 0.11, color: .paperDim)
                        DatePicker(
                            "",
                            selection: Binding(
                                get: { scheduledAt ?? Date() },
                                set: { scheduledAt = $0 }
                            ),
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .tint(.lime)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 8)
                        .background(Color.inputBg)
                        .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
                    }
                    LPField(label: "Location") {
                        LPInput(placeholder: "e.g. Court 4", text: $location)
                    }
                }
                LPButton(title: busy ? "Creating…" : "Create match", disabled: busy) {
                    Task { await createMatch() }
                }
            }
        }
        .padding(.top, 18)
    }

    // MARK: - Lists

    private var filtered: [MatchWithDetails] {
        guard let seasonFilter else { return matches }
        return matches.filter { $0.match.season_id == seasonFilter }
    }

    private var upcoming: [MatchWithDetails] {
        filtered
            .filter { $0.match.status == .scheduled || $0.match.status == .in_progress }
            .sorted { ($0.match.scheduled_at ?? $0.match.created_at) < ($1.match.scheduled_at ?? $1.match.created_at) }
    }

    private var played: [MatchWithDetails] {
        filtered
            .filter { $0.match.status == .completed }
            .sorted { ($0.match.scheduled_at ?? $0.match.created_at) > ($1.match.scheduled_at ?? $1.match.created_at) }
    }

    private var cancelled: [MatchWithDetails] {
        filtered
            .filter { $0.match.status == .cancelled }
            .sorted { ($0.match.scheduled_at ?? $0.match.created_at) > ($1.match.scheduled_at ?? $1.match.created_at) }
    }

    private func section(_ title: String, matches: [MatchWithDetails], muted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .display(size: 16, color: muted ? .paperDim : .lime)
                .padding(.vertical, 12)
            ForEach(matches) { match in
                MatchCard(
                    match: match,
                    sport: sport,
                    scoringRules: scoringRules,
                    seasonName: seasons.first { $0.id == match.match.season_id }?.name ?? "Unknown season",
                    players: players,
                    teams: teams,
                    isOwner: isOwner,
                    onDelete: {
                        Task { await removeMatch(match) }
                    },
                    onSaved: reload
                )
            }
        }
    }

    // MARK: - Data

    private func createMatch() async {
        guard let seasonId, let side1Id, let side2Id, side1Id != side2Id else {
            error = "Pick a season and two different \(contestantLabel)s."
            return
        }
        busy = true
        error = ""
        let newMatchId = UUID()
        do {
            // Client-side id, matching the web (and its insert-without-return
            // workaround for the RLS 42501 quirk).
            var matchValues: [String: FlexJSON] = [
                "id": .string(newMatchId.uuidString),
                "league_id": .string(leagueId.uuidString),
                "season_id": .string(seasonId.uuidString),
                "status": .string("scheduled"),
                "location": location.trimmed.isEmpty ? .null : .string(location.trimmed),
            ]
            matchValues["scheduled_at"] = scheduledAt.map { .string($0.isoString()) } ?? .null
            try await client.from("matches").insert(matchValues).execute()

            do {
                try await client.from("match_sides").insert([
                    sideRow(newMatchId, side: 1, contestantId: side1Id),
                    sideRow(newMatchId, side: 2, contestantId: side2Id),
                ]).execute()
            } catch {
                // Remove the orphaned match, same as the web.
                try? await client.from("matches").delete().eq("id", value: newMatchId).execute()
                throw error
            }

            seasonId = nil
            side1Id = nil
            side2Id = nil
            scheduledAt = nil
            location = ""
            await reload()
        } catch {
            error = friendly(error)
        }
        busy = false
    }

    private func sideRow(_ matchId: UUID, side: Int, contestantId: UUID) -> [String: FlexJSON] {
        [
            "match_id": .string(matchId.uuidString),
            "league_id": .string(leagueId.uuidString),
            "side_number": .number(Double(side)),
            "team_id": sport.usesTeams ? .string(contestantId.uuidString) : .null,
            "player_id": sport.usesTeams ? .null : .string(contestantId.uuidString),
        ]
    }

    private func removeMatch(_ match: MatchWithDetails) async {
        do {
            try await client.from("matches")
                .delete()
                .eq("id", value: match.id)
                .execute()
            await reload()
        } catch {
            error = friendly(error)
        }
    }
}

// ---------------------------------------------------------------------------
// Match card
// ---------------------------------------------------------------------------

private struct MatchCard: View {
    let match: MatchWithDetails
    let sport: SportDef
    let scoringRules: ScoringRules?
    let seasonName: String
    let players: [Player]
    let teams: [Team]
    let isOwner: Bool
    let onDelete: () -> Void
    let onSaved: () async -> Void

    @State private var editing = false

    private var side1: MatchSide? { match.side(1) }
    private var side2: MatchSide? { match.side(2) }

    private var name1: String { sideName(side1) }
    private var name2: String { sideName(side2) }

    var body: some View {
        ListRow {
            HStack {
                Text("\(seasonName) · \(statusLabel(match.match.status))")
                    .font(.system(size: 11))
                    .foregroundColor(.paperDim)
                Spacer()
                if isOwner && !editing {
                    LPLink(title: "Edit", small: true) { editing = true }
                }
            }

            if let when = formatDateTime(match.match.scheduled_at), let location = match.match.location {
                Text("📅 \(when) · 📍 \(location)")
                    .font(.system(size: 12))
                    .foregroundColor(.paperDim)
            } else if let when = formatDateTime(match.match.scheduled_at) {
                Text("📅 \(when)")
                    .font(.system(size: 12))
                    .foregroundColor(.paperDim)
            } else if let location = match.match.location {
                Text("📍 \(location)")
                    .font(.system(size: 12))
                    .foregroundColor(.paperDim)
            }

            LPMatchup(
                name1: name1,
                center: match.result.map { formatResultScore($0) } ?? "vs",
                name2: name2,
                winner: match.result?.winner_side
            )

            if isOwner && editing {
                ScheduleForm(match: match, onSaved: onSaved) { editing = false }
            }

            if isOwner, let side1, let side2, !editing {
                resultForm(side1: side1, side2: side2)
            }

            if isOwner && !editing {
                HStack {
                    Spacer()
                    LPButton(title: "Delete", kind: .ghost, small: true, action: onDelete)
                }
            }
        }
    }

    @ViewBuilder
    private func resultForm(side1: MatchSide, side2: MatchSide) -> some View {
        if sport.id == "tennis" {
            TennisResultForm(
                match: match,
                format: normalizeTennisFormat(scoringRules?.format),
                name1: name1,
                name2: name2,
                onSaved: onSaved
            )
        } else {
            GenericResultForm(match: match, sport: sport, name1: name1, name2: name2, onSaved: onSaved)
        }
    }

    private func sideName(_ side: MatchSide?) -> String {
        guard let side else { return "TBD" }
        if let pid = side.player_id {
            return players.first { $0.id == pid }?.name ?? "Unknown"
        }
        if let tid = side.team_id {
            return teams.first { $0.id == tid }?.name ?? "Unknown"
        }
        return "TBD"
    }

    private func statusLabel(_ status: MatchStatus) -> String {
        switch status {
        case .scheduled: return "Scheduled"
        case .in_progress: return "In progress"
        case .completed: return "Played"
        case .cancelled: return "Cancelled"
        }
    }
}

/// Edit schedule + status (web: ScheduleForm).
private struct ScheduleForm: View {
    let match: MatchWithDetails
    let onSaved: () async -> Void
    let onCancel: () -> Void

    @State private var scheduledAt: Date?
    @State private var location = ""
    @State private var status: MatchStatus = .scheduled
    @State private var error = ""
    @State private var busy = false

    private let client = SupabaseEnv.client

    init(match: MatchWithDetails, onSaved: @escaping () async -> Void, onCancel: @escaping () -> Void) {
        self.match = match
        self.onSaved = onSaved
        self.onCancel = onCancel
        _scheduledAt = State(initialValue: parseISO(match.match.scheduled_at))
        _location = State(initialValue: match.match.location ?? "")
        _status = State(initialValue: match.match.status)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Date & time")
                        .display(size: 11, tracking: 0.11, color: .paperDim)
                    DatePicker(
                        "",
                        selection: Binding(
                            get: { scheduledAt ?? Date() },
                            set: { scheduledAt = $0 }
                        ),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .tint(.lime)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 8)
                    .background(Color.inputBg)
                    .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
                }
                LPField(label: "Location") {
                    LPInput(placeholder: "e.g. Court 4", text: $location)
                }
            }

            if match.result == nil {
                LPField(label: "Status") {
                    LPSelect(
                        selection: $status,
                        options: [
                            (.scheduled, "Scheduled"),
                            (.in_progress, "In progress"),
                            (.cancelled, "Cancelled"),
                        ]
                    )
                }
            }

            if !error.isEmpty {
                Text(error).font(.system(size: 12)).foregroundColor(.danger)
            }

            HStack(spacing: 14) {
                LPButton(title: busy ? "Saving…" : "Save changes", small: true) {
                    Task { await submit() }
                }
                LPLink(title: "Cancel", small: true) { onCancel() }
            }
        }
    }

    private func submit() async {
        busy = true
        error = ""
        do {
            var values: [String: FlexJSON] = [
                "scheduled_at": scheduledAt.map { .string($0.isoString()) } ?? .null,
                "location": location.trimmed.isEmpty ? .null : .string(location.trimmed),
            ]
            // Once a result is recorded the match is completed; don't let
            // editing clobber that (the result form owns status).
            if match.result == nil {
                values["status"] = .string(status.rawValue)
            }
            try await client.from("matches")
                .update(values)
                .eq("id", value: match.id)
                .execute()
            await onSaved()
            onCancel()
        } catch {
            error = friendly(error)
        }
        busy = false
    }
}

/// Simple two-score result form for non-tennis sports (web: GenericResultForm).
struct GenericResultForm: View {
    let match: MatchWithDetails
    let sport: SportDef
    let name1: String
    let name2: String
    let onSaved: () async -> Void

    @State private var s1: String
    @State private var s2: String
    @State private var error = ""
    @State private var busy = false

    private let client = SupabaseEnv.client

    init(match: MatchWithDetails, sport: SportDef, name1: String, name2: String, onSaved: @escaping () async -> Void) {
        self.match = match
        self.sport = sport
        self.name1 = name1
        self.name2 = name2
        self.onSaved = onSaved
        _s1 = State(initialValue: match.result.map { String($0.side_1_score) } ?? "")
        _s2 = State(initialValue: match.result.map { String($0.side_2_score) } ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                LPField(label: "\(name1) · \(sport.scoreLabel)") {
                    LPInput(placeholder: "0", text: $s1, keyboard: .numberPad)
                }
                LPField(label: "\(name2) · \(sport.scoreLabel)") {
                    LPInput(placeholder: "0", text: $s2, keyboard: .numberPad)
                }
            }
            if !error.isEmpty {
                Text(error).font(.system(size: 12)).foregroundColor(.danger)
            }
            LPButton(title: busy ? "Saving…" : (match.result != nil ? "Update result" : "Save result")) {
                Task { await submit() }
            }
        }
        .padding(.top, 6)
    }

    private func submit() async {
        guard let v1 = Int(s1), let v2 = Int(s2), v1 >= 0, v2 >= 0 else {
            error = "Enter whole numbers ≥ 0 for \(sport.scoreLabel.lowercased())."
            return
        }
        if !sport.scoringRules.effectiveAllowDraws && v1 == v2 {
            error = "This sport has no draws — the two scores must differ."
            return
        }
        let winner: Int? = v1 == v2 ? nil : (v1 > v2 ? 1 : 2)
        busy = true
        error = ""
        do {
            try await client.from("match_results").upsert(
                MatchResultInsert(
                    match_id: match.id,
                    winner_side: winner,
                    side_1_score: v1,
                    side_2_score: v2,
                    details: nil
                ),
                onConflict: "match_id",
                returning: .minimal
            ).execute()
            try await client.from("matches")
                .update(["status": "completed"])
                .eq("id", value: match.id)
                .execute()
            await onSaved()
        } catch {
            error = friendly(error)
        }
        busy = false
    }
}
