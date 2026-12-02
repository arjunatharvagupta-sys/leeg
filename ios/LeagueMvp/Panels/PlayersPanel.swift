import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/panels/PlayersPanel.tsx.
struct PlayersPanel: View {
    let players: [Player]
    let joinCode: String?
    let isOwner: Bool
    let onRegenerate: () async -> Void
    let onOpen: (Player) -> Void
    let reload: () async -> Void

    @State private var error = ""
    @State private var pendingRemoval: Player?

    private let client = SupabaseEnv.client

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isOwner {
                FormCard {
                    Text("Join code")
                        .display(size: 22)
                    Text("Players join this league themselves from the leagues screen — share this code with them.")
                        .font(.system(size: 13))
                        .foregroundColor(.paperDim)
                    HStack(alignment: .center, spacing: 14) {
                        JoinCodeView(code: joinCode)
                        Spacer()
                        LPButton(title: "New code", kind: .ghost, small: true) {
                            Task { await onRegenerate() }
                        }
                    }
                }
                .padding(.top, 18)
            }

            if !error.isEmpty {
                Text(error).font(.system(size: 12)).foregroundColor(.danger).padding(.vertical, 10)
            }

            if players.isEmpty {
                Text(isOwner ? "No players yet — share the join code above." : "No players yet.")
                    .font(.system(size: 14))
                    .foregroundColor(.paperDim)
                    .padding(.vertical, 38)
            } else {
                ForEach(players) { player in
                    ListRow {
                        HStack {
                            Button {
                                onOpen(player)
                            } label: {
                                Text(player.name)
                                    .font(.system(size: 15))
                                    .foregroundColor(.lime)
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            if isOwner {
                                LPButton(title: "Remove", kind: .ghost, small: true) {
                                    pendingRemoval = player
                                }
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            "Remove player?",
            isPresented: Binding(
                get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if let player = pendingRemoval {
                    Task { await remove(player) }
                }
            }
        } message: {
            Text("Remove \"\(pendingRemoval?.name ?? "")\" from the league?")
        }
    }

    private func remove(_ player: Player) async {
        do {
            try await client.from("players")
                .delete()
                .eq("id", value: player.id)
                .execute()
            pendingRemoval = nil
            await reload()
        } catch {
            error = friendly(error)
        }
    }
}
