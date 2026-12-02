import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/LeaguesView.tsx.
struct LeaguesListView: View {
    let userId: UUID
    let onOpen: (UUID) -> Void

    @State private var leagues: [League] = []
    @State private var loading = true
    @State private var error = ""

    // New league form
    @State private var showForm = false
    @State private var name = ""
    @State private var sportId = "tennis"
    @State private var formatValues: [String: FlexJSON] = [:]
    @State private var busy = false

    // Join form
    @State private var showJoin = false
    @State private var joinCode = ""
    @State private var joinName = ""
    @State private var joinError = ""
    @State private var joinBusy = false

    @Environment(\.horizontalSizeClass) private var sizeClass
    private let client = SupabaseEnv.client

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                if !showForm && !showJoin {
                    actionStrip
                }
                if showForm { createForm }
                if showJoin { joinForm }
                if !error.isEmpty {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundColor(.danger)
                        .padding(.vertical, 12)
                }

                list
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 60)
        }
        .task {
            await load()
            await prefillJoinName()
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow(text: "01 / YOUR COMPETITION DESK")
            VStack(alignment: .leading, spacing: 6) {
                MastheadTitle(title: "YOUR LEAGUES")
                Text("One sharp place for every fixture, result and rivalry. **Make the season count.**")
                    .font(.system(size: 14))
                    .foregroundColor(.paperDim)
            }
        }
        .padding(.bottom, 26)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.line).frame(height: 1)
        }
    }

    private var actionStrip: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                LPButton(title: "New league") { showForm = true }
                LPButton(title: "Join league", kind: .ghost) { showJoin = true }
            }
            .frame(maxWidth: 380)
            Text("LIVE ROSTER / PRIVATE BY DEFAULT")
                .display(size: 10, tracking: 0.1)
                .foregroundColor(.paperDim)
        }
        .padding(.vertical, 22)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.lineSoft).frame(height: 1)
        }
    }

    // MARK: - Create form

    private var createForm: some View {
        FormCard {
            Text("New league")
                .display(size: 22)
            LPInput(placeholder: "League name (e.g. Sunday Singles)", text: $name)

            LPField(label: "Sport") {
                LPSelect(
                    selection: $sportId,
                    options: Sports.enabled.map { ($0.id, $0.label) }
                )
            }

            if !selectedSport.formatFields.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Match format")
                        .display(size: 22)
                        .padding(.top, 8)
                    ForEach(selectedSport.formatFields, id: \.key) { field in
                        LPField(label: field.label) {
                            switch field.type {
                            case .select(let options):
                                LPSelect(
                                    selection: Binding(
                                        get: { formatValues[field.key] ?? field.defaultValue },
                                        set: { formatValues[field.key] = $0 }
                                    ),
                                    options: options.map { (FlexJSON.string($0.value), $0.label) }
                                )
                            case .number(let min, let max):
                                LPInput(
                                    placeholder: "\(min)–\(max)",
                                    text: numberBinding(for: field.key, fallback: field.defaultValue),
                                    keyboard: .numberPad
                                )
                            }
                            if let hint = field.hint {
                                Text(hint)
                                    .font(.system(size: 11))
                                    .foregroundColor(.paperDim)
                            }
                        }
                    }
                }
                .padding(.top, 10)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.lineSoft).frame(height: 1)
                }
            }

            if !error.isEmpty {
                Text(error).font(.system(size: 12)).foregroundColor(.danger)
            }

            LPButton(title: busy ? "Creating…" : "Create league", disabled: busy || name.trimmed.isEmpty) {
                Task { await create() }
            }
            LPLink(title: "Cancel", small: true) {
                showForm = false
                name = ""
            }
        }
        .onChange(of: sportId) { _, newValue in
            formatValues = Sports.sportById(newValue).formatDefaults
        }
    }

    private var selectedSport: SportDef {
        Sports.sportById(sportId)
    }

    /// Numeric format inputs keep their value as a string while typing, then
    /// store the parsed number (web converts "6" → 6 on submit).
    private func numberBinding(for key: String, fallback: FlexJSON) -> Binding<String> {
        Binding(
            get: {
                if case .number(let n) = formatValues[key] {
                    return String(Int(n))
                }
                if case .number(let n) = fallback {
                    return String(Int(n))
                }
                return ""
            },
            set: { newValue in
                if let n = Int(newValue) {
                    formatValues[key] = .number(Double(n))
                } else if newValue.isEmpty {
                    formatValues[key] = .number(0)
                } else {
                    formatValues[key] = .string(newValue)
                }
            }
        )
    }

    // MARK: - Join form

    private var joinForm: some View {
        FormCard {
            Text("Join a league")
                .display(size: 22)
            LPField(label: "Join code") {
                LPInput(placeholder: "e.g. AB12CD34", text: $joinCode, autocapitalization: .characters)
            }
            LPField(label: "Your name (shown to other players)") {
                LPInput(placeholder: "Your name", text: $joinName)
            }
            if !joinError.isEmpty {
                Text(joinError).font(.system(size: 12)).foregroundColor(.danger)
            }
            LPButton(title: joinBusy ? "Joining…" : "Join league", disabled: joinBusy || joinCode.trimmed.isEmpty) {
                Task { await join() }
            }
            LPLink(title: "Cancel", small: true) {
                showJoin = false
                joinCode = ""
            }
        }
    }

    // MARK: - List

    @ViewBuilder
    private var list: some View {
        if loading {
            Text("Loading…")
                .font(.system(size: 14))
                .foregroundColor(.paperDim)
                .padding(.vertical, 38)
        } else if leagues.isEmpty {
            Text("No leagues yet — create one, or join a league with a code from someone else.")
                .font(.system(size: 14))
                .foregroundColor(.paperDim)
                .padding(.vertical, 38)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.lineSoft).frame(height: 1)
                }
        } else {
            ForEach(Array(leagues.enumerated()), id: \.element.id) { index, league in
                Button {
                    onOpen(league.id)
                } label: {
                    HStack(spacing: 12) {
                        Text(String(format: "%02d", index + 1))
                            .display(size: 18, color: .lime)
                            .frame(width: 34, alignment: .leading)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(league.name)
                                .display(size: 24)
                                .lineLimit(1)
                            Text("\(Sports.sportById(league.sport).label) · OPEN DESK")
                                .font(.system(size: 10))
                                .textCase(.uppercase)
                                .tracking(1.1)
                                .foregroundColor(.paperDim)
                        }
                        if sizeClass == .regular {
                            Spacer()
                            Text("ENTER / VIEW SEASON")
                                .display(size: 10, tracking: 0.1)
                                .foregroundColor(.paperDim)
                        }
                        Spacer()
                        Text("↗")
                            .font(.system(size: 22))
                            .foregroundColor(.lime)
                    }
                    .padding(.vertical, 16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.lineSoft).frame(height: 1)
                }
            }
        }
    }

    // MARK: - Data

    private func load() async {
        error = ""
        do {
            let list: [League] = try await client.from("leagues")
                .select()
                .order("created_at", ascending: false)
                .execute().value
            leagues = list
        } catch {
            error = friendly(error)
        }
        loading = false
    }

    private func prefillJoinName() async {
        let p: Profile? = try? await client.from("profiles")
            .select()
            .eq("id", value: userId)
            .maybeSingle()
            .execute().value
        if let displayName = p?.display_name, !displayName.isEmpty, joinName.isEmpty {
            joinName = displayName
        }
    }

    private func create() async {
        guard let sport = Sports.enabled.first(where: { $0.id == sportId }) else { return }
        let rules = mergedScoringRules(sport: sport, formatValues: formatValues)
        let newId = UUID()
        busy = true
        error = ""
        do {
            // Client-side id, matching the web: inserting without return
            // avoids the known return=representation RLS quirk (42501).
            try await client.from("leagues").insert([
                "id": .string(newId.uuidString),
                "name": .string(name.trimmed),
                "sport": .string(sport.id),
                "owner_id": .string(userId.uuidString),
                "scoring_rules": flexJSON(rules),
            ]).execute()
            name = ""
            showForm = false
            onOpen(newId)
        } catch {
            error = friendly(error)
        }
        busy = false
    }

    private func join() async {
        guard !joinCode.trimmed.isEmpty else { return }
        joinBusy = true
        joinError = ""
        do {
            let leagueIdString: String = try await client.rpc(
                "join_league",
                params: [
                    "code": joinCode.trimmed.uppercased(),
                    "display_name": joinName.trimmed,
                ]
            ).execute().value
            joinCode = ""
            joinName = ""
            showJoin = false
            if let id = UUID(uuidString: leagueIdString) {
                onOpen(id)
            }
            await load()
        } catch {
            joinError = friendly(error)
        }
        joinBusy = false
    }
}
