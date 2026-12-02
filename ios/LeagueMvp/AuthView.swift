import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/AuthScreen.tsx.
struct AuthView: View {
    private enum Mode {
        case signin, signup
    }

    @State private var mode: Mode = .signin
    @State private var email = ""
    @State private var password = ""
    @State private var error = ""
    @State private var notice = ""
    @State private var busy = false

    private let client = SupabaseEnv.client

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Spacer(minLength: 80)
                FormCard {
                    Eyebrow(text: "MATCHDAY / 00")
                    MastheadTitle(title: "LEEG")
                    Text(mode == .signin ? "Sign in to your leagues." : "Create your competition desk.")
                        .font(.system(size: 13))
                        .foregroundColor(.paperDim)

                    LPInput(
                        placeholder: "Email",
                        text: $email,
                        keyboard: .emailAddress,
                        autocapitalization: .never
                    )
                    .textContentType(.emailAddress)

                    LPSecureInput(placeholder: "Password", text: $password)
                        .textContentType(mode == .signin ? .password : .newPassword)

                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundColor(.danger)
                    }
                    if !notice.isEmpty {
                        Text(notice)
                            .font(.system(size: 12))
                            .foregroundColor(.mint)
                    }

                    LPButton(
                        title: busy
                            ? "Please wait…"
                            : (mode == .signin ? "Sign in" : "Create account"),
                        disabled: busy || email.isEmpty || password.count < 6
                    ) {
                        Task { await submit() }
                    }

                    LPLink(title: mode == .signin ? "Need an account? Sign up" : "Already have an account? Sign in", small: true) {
                        mode = mode == .signin ? .signup : .signin
                        error = ""
                        notice = ""
                    }
                }
                .frame(maxWidth: 620)
                Spacer(minLength: 60)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
    }

    private func submit() async {
        error = ""
        notice = ""
        busy = true
        defer { busy = false }
        do {
            if mode == .signup {
                let response = try await client.auth.signUp(email: email, password: password)
                if response.session == nil {
                    notice = "Account created. Check your email to confirm, then sign in."
                }
            } else {
                _ = try await client.auth.signIn(email: email, password: password)
            }
        } catch {
            error = friendly(error)
        }
    }
}
