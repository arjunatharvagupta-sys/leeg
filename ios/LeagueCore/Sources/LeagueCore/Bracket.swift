import Foundation

// Mirror of web/src/lib/bracket.ts — single-elimination bracket logic.

public struct RankedContestant: Sendable, Equatable {
    public let id: UUID
    public let type: String // "player" | "team"
    public let name: String

    public init(id: UUID, type: String, name: String) {
        self.id = id
        self.type = type
        self.name = name
    }
}

public func nextPowerOfTwo(_ n: Int) -> Int {
    var p = 1
    while p < n { p *= 2 }
    return p
}

/// Standard single-elimination seed order for a p-slot bracket, e.g.
/// [1, 8, 4, 5, 2, 7, 3, 6] for p = 8. Seeds 1 and 2 can only meet in the
/// final; with byes (teams beyond the field size) the top seeds get them.
public func seedOrder(_ p: Int) -> [Int] {
    var order = [1]
    var size = 2
    while size <= p {
        order = order.flatMap { x in [x, size + 1 - x] }
        size *= 2
    }
    return order
}

public struct BuiltBracket: Sendable {
    public let bracket: Bracket
    public let matches: [BracketMatch]
}

private func matchRow(
    bracketId: UUID, leagueId: UUID, round: Int, position: Int,
    c1: RankedContestant?, c2: RankedContestant?,
    source1: UUID?, source2: UUID?
) -> BracketMatch {
    let now = Date().isoString()
    return BracketMatch(
        id: UUID(),
        bracket_id: bracketId,
        league_id: leagueId,
        round: round,
        position: position,
        player_1_id: c1?.type == "player" ? c1?.id : nil,
        team_1_id: c1?.type == "team" ? c1?.id : nil,
        player_2_id: c2?.type == "player" ? c2?.id : nil,
        team_2_id: c2?.type == "team" ? c2?.id : nil,
        source_match_1_id: source1,
        source_match_2_id: source2,
        winner_side: nil,
        side_1_score: 0,
        side_2_score: 0,
        details: nil,
        recorded_at: nil,
        created_at: now,
        updated_at: now
    )
}

/// Build a complete single-elimination bracket from a ranked contestant list
/// (standings order first, unplayed roster members after). Ids are generated
/// client-side so the caller can insert the bracket and its matches without
/// reading rows back. Round 1 pairs adjacent seeds; every later-round match
/// takes the winners of two previous-round matches as its inputs.
public func buildBracket(
    leagueId: UUID, seasonId: UUID, name: String,
    ranked: [RankedContestant], bracketId: UUID = UUID()
) -> BuiltBracket {
    let bracket = Bracket(
        id: bracketId,
        league_id: leagueId,
        season_id: seasonId,
        name: name,
        created_at: Date().isoString()
    )

    let n = ranked.count
    let p = nextPowerOfTwo(n)
    // slot index -> ranked contestant, or nil for a bye
    let slots: [RankedContestant?] = seedOrder(p).map { seed in
        seed <= n ? ranked[seed - 1] : nil
    }

    var matches: [BracketMatch] = []
    for i in 0..<(p / 2) {
        matches.append(matchRow(
            bracketId: bracketId, leagueId: leagueId, round: 1, position: i,
            c1: slots[2 * i], c2: slots[2 * i + 1], source1: nil, source2: nil
        ))
    }

    var round = 2
    var prev = matches
    while prev.count > 1 {
        var next: [BracketMatch] = []
        for i in 0..<(prev.count / 2) {
            next.append(matchRow(
                bracketId: bracketId, leagueId: leagueId, round: round, position: i,
                c1: nil, c2: nil,
                source1: prev[2 * i].id, source2: prev[2 * i + 1].id
            ))
        }
        matches.append(contentsOf: next)
        prev = next
        round += 1
    }

    return BuiltBracket(bracket: bracket, matches: matches)
}

// --- Resolution helpers (all pure; given the full match set of a bracket) ----

public enum SideInput: Sendable, Equatable {
    case contestant(playerId: UUID?, teamId: UUID?)
    case source(matchId: UUID)
    case bye
}

public func sideInput(_ m: BracketMatch, side: Int) -> SideInput {
    let pid = side == 1 ? m.player_1_id : m.player_2_id
    let tid = side == 1 ? m.team_1_id : m.team_2_id
    let src = side == 1 ? m.source_match_1_id : m.source_match_2_id
    if let src { return .source(matchId: src) }
    if pid != nil || tid != nil { return .contestant(playerId: pid, teamId: tid) }
    return .bye
}

/// The winner of a match: the recorded winner, or the non-bye side when the
/// other side is a bye. Nil when undecided.
public func resolveWinner(_ m: BracketMatch) -> Int? {
    if let w = m.winner_side { return w }
    if case .bye = sideInput(m, side: 1) { return 2 }
    if case .bye = sideInput(m, side: 2) { return 1 }
    return nil
}

/// The contestant id occupying a side (following advancing winners through
/// earlier rounds), or nil when the side is undecided or a bye.
public func sideContestantId(
    _ m: BracketMatch, side: Int, byId: [UUID: BracketMatch]
) -> UUID? {
    switch sideInput(m, side: side) {
    case .contestant(let pid, let tid):
        return pid ?? tid
    case .bye:
        return nil
    case .source(let matchId):
        guard let src = byId[matchId] else { return nil }
        guard let w = resolveWinner(src) else { return nil }
        return sideContestantId(src, side: w, byId: byId)
    }
}

/// True when a side has a real input (contestant or advancing winner).
public func sideIsOpen(_ m: BracketMatch, side: Int) -> Bool {
    if case .bye = sideInput(m, side: side) { return false }
    return true
}

/// Whether a result can be entered: both sides are open and no winner yet.
public func isEnterable(_ m: BracketMatch) -> Bool {
    sideIsOpen(m, side: 1) && sideIsOpen(m, side: 2) && resolveWinner(m) == nil
}

/// The final round's match — its winner is the bracket champion.
public func finalMatch(_ matches: [BracketMatch]) -> BracketMatch? {
    matches.max { a, b in a.round < b.round }
}
