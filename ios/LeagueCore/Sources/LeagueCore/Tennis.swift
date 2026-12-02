import Foundation

// Mirror of web/src/lib/tennis.ts — tennis result validation and formatting.

public enum TennisTiebreak: String, Codable, Sendable {
    case standard
    case none
}

public enum TennisDecider: String, Codable, Sendable {
    case third_set = "third_set"
    case super_tiebreak = "super_tiebreak"
}

public struct TennisFormat: Codable, Sendable, Equatable {
    /// Match is first to win this many sets: 3 or 5.
    public var bestOf: Int
    /// Games needed to win a set (e.g. 6). Sets are won by 2 games.
    public var gamesPerSet: Int
    public var tiebreak: TennisTiebreak
    public var decider: TennisDecider

    public init(bestOf: Int = 3, gamesPerSet: Int = 6, tiebreak: TennisTiebreak = .standard, decider: TennisDecider = .third_set) {
        self.bestOf = bestOf
        self.gamesPerSet = gamesPerSet
        self.tiebreak = tiebreak
        self.decider = decider
    }

    public static let `default` = TennisFormat()

    private enum CodingKeys: String, CodingKey { case bestOf, gamesPerSet, tiebreak, decider }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let bestOf = (try? c.decodeIfPresent(Int.self, forKey: .bestOf)) ?? 3
        let gps = (try? c.decodeIfPresent(Int.self, forKey: .gamesPerSet)) ?? 6
        let tiebreak = (try? c.decodeIfPresent(TennisTiebreak.self, forKey: .tiebreak)) ?? .standard
        let decider = (try? c.decodeIfPresent(TennisDecider.self, forKey: .decider)) ?? .third_set
        self.init(bestOf: bestOf == 5 ? 5 : 3, gamesPerSet: gps >= 4 ? gps : 6, tiebreak: tiebreak, decider: decider)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(bestOf, forKey: .bestOf)
        try c.encode(gamesPerSet, forKey: .gamesPerSet)
        try c.encode(tiebreak, forKey: .tiebreak)
        try c.encode(decider, forKey: .decider)
    }
}

/// One set (or the 10-point match tiebreak) in a tennis result.
public struct TennisSetDetail: Codable, Sendable, Equatable {
    /// Games won by side 1 (0 for a super tiebreak row).
    public var s1: Int
    /// Games won by side 2 (0 for a super tiebreak row).
    public var s2: Int
    /// Tiebreak points for a 7–6 set, or the match-tiebreak points when isSuper.
    public var tb1: Int?
    public var tb2: Int?
    /// True when this row is the 10-point match tiebreak instead of a set.
    public var isSuper: Bool

    public init(s1: Int, s2: Int, tb1: Int? = nil, tb2: Int? = nil, isSuper: Bool = false) {
        self.s1 = s1
        self.s2 = s2
        self.tb1 = tb1
        self.tb2 = tb2
        self.isSuper = isSuper
    }

    private enum CodingKeys: String, CodingKey {
        case s1, s2, tb1, tb2
        case `super`
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        s1 = (try? c.decodeIfPresent(Int.self, forKey: .s1)) ?? 0
        s2 = (try? c.decodeIfPresent(Int.self, forKey: .s2)) ?? 0
        tb1 = try? c.decodeIfPresent(Int.self, forKey: .tb1)
        tb2 = try? c.decodeIfPresent(Int.self, forKey: .tb2)
        isSuper = (try? c.decodeIfPresent(Bool.self, forKey: .super)) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(s1, forKey: .s1)
        try c.encode(s2, forKey: .s2)
        try c.encodeIfPresent(tb1, forKey: .tb1)
        try c.encodeIfPresent(tb2, forKey: .tb2)
        try c.encode(isSuper, forKey: .super)
    }
}

public struct TennisResultDetails: Codable, Sendable, Equatable {
    public var type: String
    public var sets: [TennisSetDetail]
    public var format: TennisFormat

    public init(sets: [TennisSetDetail], format: TennisFormat) {
        self.type = "tennis"
        self.sets = sets
        self.format = format
    }

    private enum CodingKeys: String, CodingKey { case type, sets, format }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = (try? c.decodeIfPresent(String.self, forKey: .type)) ?? "tennis"
        sets = (try? c.decodeIfPresent([TennisSetDetail].self, forKey: .sets)) ?? []
        format = (try? c.decodeIfPresent(TennisFormat.self, forKey: .format)) ?? .default
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(type, forKey: .type)
        try c.encode(sets, forKey: .sets)
        try c.encode(format, forKey: .format)
    }
}

/// Coerce whatever is stored in scoring_rules.format (or nothing) into a valid format.
public func normalizeTennisFormat(_ raw: FlexJSON?) -> TennisFormat {
    guard let obj = raw?.objectValue else { return .default }
    func str(_ k: String) -> String? { raw?.string(k) }
    func num(_ k: String) -> Double? { raw?.number(k) }
    let bestOf = Int(num("bestOf") ?? 0) == 5 ? 5 : 3
    let gps = Int(num("gamesPerSet") ?? 0)
    let gamesPerSet = gps >= 4 ? gps : TennisFormat.default.gamesPerSet
    let tiebreak: TennisTiebreak = str("tiebreak") == "none" ? .none : .standard
    let decider: TennisDecider = str("decider") == "super_tiebreak" ? .super_tiebreak : .third_set
    _ = obj
    return TennisFormat(bestOf: bestOf, gamesPerSet: gamesPerSet, tiebreak: tiebreak, decider: decider)
}

public func setsToWin(bestOf: Int) -> Int {
    bestOf / 2 + 1
}

private func isEmptyRow(_ r: TennisSetDetail) -> Bool {
    r.s1 == 0 && r.s2 == 0 && r.tb1 == nil && r.tb2 == nil
}

/// Validates one set row. Returns nil when valid, otherwise an error message.
/// A row is skipped (valid, unplayed) when it is empty.
public func validateSetRow(_ r: TennisSetDetail, format: TennisFormat) -> String? {
    if isEmptyRow(r) { return nil }

    if r.isSuper {
        // 10-point match tiebreak: first to 10, win by 2.
        guard let t1 = r.tb1, let t2 = r.tb2 else { return "Enter both match-tiebreak scores." }
        if t1 < 0 || t2 < 0 { return "Tiebreak scores must be ≥ 0." }
        if t1 == t2 { return "A match tiebreak cannot be tied." }
        if max(t1, t2) < 10 { return "A match tiebreak goes to 10 points." }
        if abs(t1 - t2) < 2 { return "A match tiebreak is won by 2 points." }
        return nil
    }

    let maxGames = max(r.s1, r.s2)
    let minGames = min(r.s1, r.s2)
    let diff = maxGames - minGames

    // Tiebreak set: games-per-set + 1 to games-per-set (e.g. 7–6).
    let isTiebreakSet = format.tiebreak == .standard
        && maxGames == format.gamesPerSet + 1
        && minGames == format.gamesPerSet

    if !isTiebreakSet {
        if maxGames < format.gamesPerSet {
            return "A set goes to \(format.gamesPerSet) games — enter the full set score."
        }
        if diff < 2 { return "A set is won by 2 games." }
    }

    if isTiebreakSet {
        guard let t1 = r.tb1, let t2 = r.tb2 else { return "Enter the tiebreak points (e.g. 7–5)." }
        if t1 < 0 || t2 < 0 { return "Tiebreak points must be ≥ 0." }
        if t1 == t2 { return "A tiebreak cannot be tied." }
        if max(t1, t2) < 7 { return "A tiebreak goes to 7 points." }
        if abs(t1 - t2) < 2 { return "A tiebreak is won by 2 points." }
        if (t1 > t2 ? 1 : 2) != (r.s1 > r.s2 ? 1 : 2) {
            return "The tiebreak winner must match the set winner."
        }
    }
    return nil
}

public struct MatchEval: Sendable {
    public let winner: Int? // 1 | 2 | nil
    public let setsWon: (Int, Int)
}

/// Count sets won and decide the match winner from the entered rows.
public func evaluateMatch(_ sets: [TennisSetDetail], format: TennisFormat) -> MatchEval {
    var w1 = 0
    var w2 = 0
    for s in sets {
        if s.isSuper {
            if let t1 = s.tb1, let t2 = s.tb2 {
                if t1 > t2 { w1 += 1 } else if t2 > t1 { w2 += 1 }
            }
            continue
        }
        if s.s1 > s.s2 { w1 += 1 } else if s.s2 > s.s1 { w2 += 1 }
    }
    let target = setsToWin(format.bestOf)
    return MatchEval(winner: w1 >= target ? 1 : (w2 >= target ? 2 : nil), setsWon: (w1, w2))
}

/// Standard tennis notation for one set, e.g. "6–4", "7–6(5)", "10–8" for a match tiebreak.
public func formatSetScore(_ s: TennisSetDetail) -> String {
    if s.isSuper {
        return "\(s.tb1 ?? 0)–\(s.tb2 ?? 0)"
    }
    if let t1 = s.tb1, let t2 = s.tb2 {
        let tb = s.s1 > s.s2 ? t1 : t2
        return "\(s.s1)–\(s.s2)(\(tb))"
    }
    return "\(s.s1)–\(s.s2)"
}

/// Full match score, e.g. "6–4, 3–6, 7–6(5)".
public func formatMatchScore(_ details: TennisResultDetails) -> String {
    details.sets.map(formatSetScore).joined(separator: ", ")
}

public func isTennisDetails(_ d: FlexJSON?) -> Bool {
    guard let obj = d?.objectValue,
          case .string(let t)? = obj["type"] else { return false }
    return t == "tennis"
}

public func decodeTennisDetails(_ d: FlexJSON?) -> TennisResultDetails? {
    guard isTennisDetails(d), let d else { return nil }
    return try? d.decoded(TennisResultDetails.self)
}

/// Display score for a match card: tennis notation when available, else sets won.
public func formatResultScore(_ result: MatchResult) -> String {
    if let details = decodeTennisDetails(result.details) {
        var w1 = 0
        var w2 = 0
        for s in details.sets {
            let w = s.isSuper ? (s.tb1 ?? 0) > (s.tb2 ?? 0) : s.s1 > s.s2
            if w { w1 += 1 } else { w2 += 1 }
        }
        return "\(w1)–\(w2) · \(formatMatchScore(details))"
    }
    return "\(result.side_1_score)–\(result.side_2_score)"
}
