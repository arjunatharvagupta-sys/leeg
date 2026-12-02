import Foundation

// ---------------------------------------------------------------------------
// Tolerant JSON value for jsonb columns (scoring_rules, match_results.details).
// The PostgREST client decodes jsonb into plain JSON, so we model it with this
// little enum instead of fighting the SDK's internal JSON types.
// ---------------------------------------------------------------------------

public enum FlexJSON: Codable, Hashable, Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([FlexJSON])
    case object([String: FlexJSON])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let n = try? c.decode(Double.self) { self = .number(n); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let a = try? c.decode([FlexJSON].self) { self = .array(a); return }
        if let o = try? c.decode([String: FlexJSON].self) { self = .object(o); return }
        throw DecodingError.dataCorruptedError(
            in: c, debugDescription: "FlexJSON: unexpected JSON value"
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n): try c.encode(n)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    public var objectValue: [String: FlexJSON]? {
        if case .object(let o) = self { return o }
        return nil
    }

    public func string(_ key: String) -> String? {
        if case .string(let s)? = objectValue?[key] { return s }
        return nil
    }

    public func number(_ key: String) -> Double? {
        if case .number(let n)? = objectValue?[key] { return n }
        return nil
    }

    /// Decodes a nested Codable value (e.g. tennis details) out of this JSON.
    public func decoded<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try JSONEncoder().encode(self)
        return try JSONDecoder().decode(type, from: data)
    }
}

// ---------------------------------------------------------------------------
// Scoring rules (leagues.scoring_rules jsonb)
// ---------------------------------------------------------------------------

public struct ScoringRules: Codable, Sendable, Equatable {
    public var points_for_win: Int?
    public var points_for_draw: Int?
    public var points_for_loss: Int?
    public var allow_draws: Bool?
    /// Sport-specific match format, e.g. tennis: { bestOf, gamesPerSet, tiebreak, decider }.
    public var format: FlexJSON?

    public init(
        points_for_win: Int? = nil,
        points_for_draw: Int? = nil,
        points_for_loss: Int? = nil,
        allow_draws: Bool? = nil,
        format: FlexJSON? = nil
    ) {
        self.points_for_win = points_for_win
        self.points_for_draw = points_for_draw
        self.points_for_loss = points_for_loss
        self.allow_draws = allow_draws
        self.format = format
    }

    public var effectiveWin: Int { points_for_win ?? 3 }
    public var effectiveDraw: Int { points_for_draw ?? 1 }
    public var effectiveLoss: Int { points_for_loss ?? 0 }
    public var effectiveAllowDraws: Bool { allow_draws ?? true }
}

// ---------------------------------------------------------------------------
// Tables
// ---------------------------------------------------------------------------

public struct Profile: Codable, Identifiable, Sendable {
    public let id: UUID
    public let display_name: String
    public let avatar_url: String?
}

public struct League: Codable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let sport: String
    public let owner_id: UUID
    public let scoring_rules: ScoringRules?
    public let is_active: Bool
    public let join_code: String
    public let created_at: String
    public let updated_at: String
}

public enum SeasonStatus: String, Codable, Sendable {
    case upcoming, active, completed
}

public struct Season: Codable, Identifiable, Sendable {
    public let id: UUID
    public let league_id: UUID
    public let name: String
    public let starts_at: String?
    public let ends_at: String?
    public let status: SeasonStatus
    public let created_at: String
    public let updated_at: String
}

public struct Player: Codable, Identifiable, Sendable {
    public let id: UUID
    public let league_id: UUID
    public let profile_id: UUID?
    public let name: String
    public let created_at: String
    public let updated_at: String
}

public struct Team: Codable, Identifiable, Sendable {
    public let id: UUID
    public let league_id: UUID
    public let name: String
}

public enum MatchStatus: String, Codable, Sendable {
    case scheduled, in_progress, completed, cancelled
}

public struct Match: Codable, Identifiable, Sendable {
    public let id: UUID
    public let league_id: UUID
    public let season_id: UUID
    public let status: MatchStatus
    public let scheduled_at: String?
    public let location: String?
    public let created_at: String
    public let updated_at: String
}

public struct MatchSide: Codable, Identifiable, Sendable {
    public let id: UUID
    public let match_id: UUID
    public let league_id: UUID
    public let side_number: Int
    public let team_id: UUID?
    public let player_id: UUID?
}

public struct MatchResult: Codable, Identifiable, Sendable {
    public let match_id: UUID
    /// 1 or 2, or nil for a draw.
    public let winner_side: Int?
    public let side_1_score: Int
    public let side_2_score: Int
    public let details: FlexJSON?
    public let recorded_at: String

    public var id: UUID { match_id }
}

/// A match with its two sides and optional result — assembled client-side,
/// mirroring the web app's MatchWithDetails.
public struct MatchWithDetails: Identifiable, Sendable {
    public let match: Match
    public let sides: [MatchSide]
    public let result: MatchResult?

    public init(match: Match, sides: [MatchSide], result: MatchResult?) {
        self.match = match
        self.sides = sides
        self.result = result
    }

    public var id: UUID { match.id }

    public func side(_ n: Int) -> MatchSide? {
        sides.first { $0.side_number == n }
    }
}

public struct StandingRow: Codable, Identifiable, Sendable {
    public let league_id: UUID
    public let season_id: UUID
    public let side_id: UUID
    public let side_number: Int
    public let contestant_type: String
    public let contestant_name: String?
    public let contestant_id: UUID?
    public let played: Int
    public let wins: Int
    public let draws: Int
    public let losses: Int
    public let points_for: Int
    public let points_against: Int
    public let score_difference: Int
    public let points: Int

    public var id: UUID { side_id }
}

public struct Bracket: Codable, Identifiable, Sendable {
    public let id: UUID
    public let league_id: UUID
    public let season_id: UUID
    public let name: String
    public let created_at: String
}

/// One slot of a knockout bracket. Each side is a seeded contestant (first
/// round), the winner of an earlier bracket match (advancing), or a bye.
public struct BracketMatch: Codable, Identifiable, Sendable {
    public let id: UUID
    public let bracket_id: UUID
    public let league_id: UUID
    /// 1 = first round; higher numbers are later rounds.
    public let round: Int
    /// 0-based slot within the round.
    public let position: Int
    public let player_1_id: UUID?
    public let team_1_id: UUID?
    public let player_2_id: UUID?
    public let team_2_id: UUID?
    public let source_match_1_id: UUID?
    public let source_match_2_id: UUID?
    public let winner_side: Int?
    public let side_1_score: Int
    public let side_2_score: Int
    public let details: FlexJSON?
    public let recorded_at: String?
    public let created_at: String
    public let updated_at: String
}

// ---------------------------------------------------------------------------
// Insert payloads. Custom encode so explicit nulls are sent (JSONEncoder skips
// nil optionals by default, which would leave stale values in place on update).
// ---------------------------------------------------------------------------

public struct MatchResultInsert: Encodable, Sendable {
    public let match_id: UUID
    public let winner_side: Int?
    public let side_1_score: Int
    public let side_2_score: Int
    public let details: FlexJSON?

    public init(match_id: UUID, winner_side: Int?, side_1_score: Int, side_2_score: Int, details: FlexJSON?) {
        self.match_id = match_id
        self.winner_side = winner_side
        self.side_1_score = side_1_score
        self.side_2_score = side_2_score
        self.details = details
    }

    private enum CodingKeys: String, CodingKey {
        case match_id, winner_side, side_1_score, side_2_score, details
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(match_id, forKey: .match_id)
        if let winner_side {
            try c.encode(winner_side, forKey: .winner_side)
        } else {
            try c.encodeNil(forKey: .winner_side)
        }
        try c.encode(side_1_score, forKey: .side_1_score)
        try c.encode(side_2_score, forKey: .side_2_score)
        if let details {
            try c.encode(details, forKey: .details)
        } else {
            try c.encodeNil(forKey: .details)
        }
    }
}
