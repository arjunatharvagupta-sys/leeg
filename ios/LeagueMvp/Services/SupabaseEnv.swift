import Foundation
import LeagueCore
import Supabase

/// The single Supabase client for the app. Same project, same publishable key,
/// and therefore the same RLS enforcement as the web app.
enum SupabaseEnv {
    static let isConfigured = SupabaseConfig.isConfigured

    static let client: SupabaseClient = {
        SupabaseClient(
            supabaseURL: URL(string: SupabaseConfig.url)!,
            supabaseKey: SupabaseConfig.anonKey
        )
    }()
}

/// Encodes any Codable value into our tolerant JSON type for jsonb columns.
func flexJSON<E: Encodable>(_ value: E) -> FlexJSON {
    (try? JSONEncoder().encode(value))
        .flatMap { try? JSONDecoder().decode(FlexJSON.self, from: $0) } ?? .null
}

/// Turns SDK errors into the same user-facing messages the web app shows
/// (the PostgREST `message` field usually reads naturally).
func friendly(_ error: Error) -> String {
    if let e = error as? LocalizedError, let d = e.errorDescription, !d.isEmpty {
        return d
    }
    return String(describing: error)
}

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
