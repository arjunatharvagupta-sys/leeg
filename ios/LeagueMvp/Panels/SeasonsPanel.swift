import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/panels/SeasonsPanel.tsx.
struct SeasonsPanel: View {
    let leagueId: UUID
    let seasons: [Season]
    let isOwner: Bool
    let reload: () async -> Void

    @State private var name = ""
    @State private var startsAt: Date?
    @State private var endsAt: Date?
    @State private var error = ""
    @State private var busy = false

    private let client = SupabaseEnv.client

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isOwner {
                FormCard {
                    Text("New season")
                        .display(size: 22)
                    LPInput(placeholder: "Season name (e.g. Spring 2026)", text: $name)
                    HStack(spacing: 12) {
                        dateField("Start", $startsAt)
                        dateField("End", $endsAt)
                    }
                    if !error.isEmpty {
                        Text(error).font(.system(size: 12)).foregroundColor(.danger)
                    }
                    LPButton(title: busy ? "Creating…" : "Create season", disabled: busy || name.trimmed.isEmpty) {
                        Task { await create() }
                    }
                }
                .padding(.top, 18)
            }

            if seasons.isEmpty {
                Text("No seasons yet.")
                    .font(.system(size: 14))
                    .foregroundColor(.paperDim)
                    .padding(.vertical, 38)
            } else {
                ForEach(seasons) { season in
                    ListRow {
                        HStack(alignment: .firstTextBaseline) {
                            Text(season.name)
                                .display(size: 20)
                            Spacer()
                            StatusPill(text: season.status.rawValue)
                        }
                        if season.starts_at != nil || season.ends_at != nil {
                            Text("\(formatDate(season.starts_at) ?? "?") → \(formatDate(season.ends_at) ?? "?")")
                                .font(.system(size: 12))
                                .foregroundColor(.paperDim)
                        }
                    }
                }
            }
        }
    }

    private func dateField(_ title: String, _ date: Binding<Date?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .display(size: 11, tracking: 0.11, color: .paperDim)
            DatePicker(
                "",
                selection: Binding(
                    get: { date.wrappedValue ?? Date() },
                    set: { date.wrappedValue = $0 }
                ),
                displayedComponents: .date
            )
            .labelsHidden()
            .datePickerStyle(.compact)
            .tint(.lime)
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .background(Color.inputBg)
            .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func create() async {
        busy = true
        error = ""
        do {
            var values: [String: FlexJSON] = [
                "league_id": .string(leagueId.uuidString),
                "name": .string(name.trimmed),
                "status": .string("upcoming"),
                "starts_at": startsAt.map { .string(dateOnlyString($0)) } ?? .null,
                "ends_at": endsAt.map { .string(dateOnlyString($0)) } ?? .null,
            ]
            try await client.from("seasons").insert(values).execute()
            name = ""
            startsAt = nil
            endsAt = nil
            await reload()
        } catch {
            error = friendly(error)
        }
        busy = false
    }
}
