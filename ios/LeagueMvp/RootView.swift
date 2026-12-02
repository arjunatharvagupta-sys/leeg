import LeagueCore
import Supabase
import SwiftUI

/// Mirrors web/src/App.tsx — auth state, topbar, and the leagues/league stack.
struct RootView: View {
    enum Route {
        case leagues
        case league(UUID)
    }

    @State private var session: Session?
    @State private var loaded = false
    @State private var profile: Profile?
    @State private var editingName = false
    @State private var route: Route = .leagues

    @Environment(\.horizontalSizeClass) private var sizeClass

    private let client = SupabaseEnv.client

    var body: some View {
        ZStack {
            if !SupabaseEnv.isConfigured {
                SetupView()
            } else if !loaded {
                ProgressView()
                    .tint(.lime)
            } else if session == nil {
                AuthView()
            } else {
                mainContent
            }
        }
        .task {
            // authStateChanges always emits .initialSession first, so `loaded`
            // flips once the stored session (if any) is known.
            for await (_, newSession) in client.auth.authStateChanges {
                session = newSession
                if !loaded { loaded = true }
            }
        }
        .onChange(of: session?.user.id) { _, id in
            guard let id else {
                profile = nil
                return
            }
            Task {
                profile = try? await loadProfile(id: id)
            }
        }
        .sheet(isPresented: $editingName) {
            NameEditorSheet(profile: profile) { newName in
                Task { await saveName(newName) }
            }
        }
    }

    // MARK: - Main content

    private var mainContent: some View {
        VStack(spacing: 0) {
            topbar
            Group {
                switch route {
                case .leagues:
                    LeaguesListView(
                        userId: session?.user.id ?? UUID(),
                        onOpen: { route = .league($0) }
                    )
                case .league(let id):
                    LeagueView(
                        leagueId: id,
                        userId: session?.user.id ?? UUID(),
                        onBack: { route = .leagues }
                    )
                }
            }
            .frame(maxWidth: 1280)
            .frame(maxWidth: .infinity)
        }
    }

    private var topbar: some View {
        HStack(spacing: 12) {
            Button {
                route = .leagues
            } label: {
                HStack(spacing: 8) {
                    Text("//")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.lime)
                    Text("LEEG")
                        .display(size: 20)
                }
            }
            .buttonStyle(.plain)

            if sizeClass == .regular {
                Text("COMPETITION / 01")
                    .display(size: 10, tracking: 0.14)
                    .foregroundColor(.paperDim)
            }

            Spacer(minLength: 8)

            Text(profile?.display_name ?? session?.user.email ?? "")
                .font(.system(size: 12))
                .foregroundColor(.paperDim)
                .lineLimit(1)
                .frame(maxWidth: sizeClass == .compact ? 110 : 220, alignment: .trailing)

            LPLink(title: "Edit name", small: true) { editingName = true }

            LPButton(title: "Sign out", kind: .ghost, small: true) {
                Task { try? await client.auth.signOut() }
            }

            Circle()
                .fill(Color.lime)
                .frame(width: 8, height: 8)
                .shadow(color: Color.lime.opacity(0.65), radius: 6)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.line).frame(height: 1)
        }
    }

    // MARK: - Profile helpers

    private func loadProfile(id: UUID) async throws -> Profile? {
        let p: Profile? = try await client.from("profiles")
            .select()
            .eq("id", value: id)
            .maybeSingle()
            .execute().value
        return p
    }

    private func saveName(_ raw: String) async {
        let trimmed = raw.trimmed
        guard !trimmed.isEmpty, let id = session?.user.id else { return }
        do {
            try await client.from("profiles")
                .update(["display_name": trimmed])
                .eq("id", value: id)
                .execute()
            profile = try? await loadProfile(id: id)
            editingName = false
        } catch {
            // The sheet keeps its field; a full error surface is overkill here.
        }
    }
}

/// Edit-display-name sheet (web: the inline "Edit name" card).
private struct NameEditorSheet: View {
    let profile: Profile?
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: String = ""

    var body: some View {
        FormCard {
            Text("Edit display name")
                .display(size: 22)
            Text("This is the name other players see when you join a league.")
                .font(.system(size: 13))
                .foregroundColor(.paperDim)
            LPInput(placeholder: "Your name", text: $draft)
            LPButton(title: "Save name", disabled: draft.trimmed.isEmpty) {
                onSave(draft)
                dismiss()
            }
            LPLink(title: "Cancel", small: true) { dismiss() }
        }
        .padding(20)
        .presentationDetents([.medium])
        .onAppear {
            if draft.isEmpty { draft = profile?.display_name ?? "" }
        }
    }
}

/// web/src/App.tsx SetupScreen — shown when web/.env values are missing.
struct SetupView: View {
    var body: some View {
        ScrollView {
            FormCard {
                Text("Setup required")
                    .display(size: 28)
                Text("Create a .env file in the web folder (copy web/.env.example) with:")
                    .font(.system(size: 13))
                    .foregroundColor(.paperDim)
                Text("VITE_SUPABASE_URL=https://YOUR-PROJECT.supabase.co\nVITE_SUPABASE_PUBLISHABLE_KEY=your-publishable-key")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.paperDim)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.inputBg)
                    .overlay(Rectangle().stroke(Color.lineSoft, lineWidth: 1))
                Text("Find both under Project Settings → API in your Supabase dashboard, then rebuild.")
                    .font(.system(size: 13))
                    .foregroundColor(.paperDim)
            }
            .padding(20)
        }
    }
}
