import XCTest
@testable import LeagueCore

final class BracketTests: XCTestCase {
    private func contestant(_ n: Int) -> RankedContestant {
        RankedContestant(id: UUID(), type: "player", name: "P\(n)")
    }

    func testSeedOrder8() {
        XCTAssertEqual(seedOrder(8), [1, 8, 4, 5, 2, 7, 3, 6])
    }

    func testSeedOrder4() {
        XCTAssertEqual(seedOrder(4), [1, 4, 2, 3])
    }

    func testNextPowerOfTwo() {
        XCTAssertEqual(nextPowerOfTwo(1), 1)
        XCTAssertEqual(nextPowerOfTwo(2), 2)
        XCTAssertEqual(nextPowerOfTwo(3), 4)
        XCTAssertEqual(nextPowerOfTwo(8), 8)
        XCTAssertEqual(nextPowerOfTwo(9), 16)
    }

    func testFullBracketOfEight() {
        let ranked = (1...8).map(contestant)
        let built = buildBracket(leagueId: UUID(), seasonId: UUID(), name: "Playoffs", ranked: ranked)

        XCTAssertEqual(built.bracket.name, "Playoffs")
        XCTAssertEqual(built.matches.count, 7) // 4 + 2 + 1
        let rounds = Set(built.matches.map(\.round))
        XCTAssertEqual(rounds, [1, 2, 3])
        XCTAssertEqual(built.matches.filter { $0.round == 1 }.count, 4)
        XCTAssertEqual(built.matches.filter { $0.round == 2 }.count, 2)
        XCTAssertEqual(built.matches.filter { $0.round == 3 }.count, 1)

        // First round: seeds 1v8, 4v5, 2v7, 3v6 by contestant.
        let r1 = built.matches.filter { $0.round == 1 }.sorted { $0.position < $1.position }
        XCTAssertEqual(r1[0].player_1_id, ranked[0].id)
        XCTAssertEqual(r1[0].player_2_id, ranked[7].id)
        XCTAssertEqual(r1[1].player_1_id, ranked[3].id)
        XCTAssertEqual(r1[1].player_2_id, ranked[4].id)
        XCTAssertEqual(r1[2].player_1_id, ranked[1].id)
        XCTAssertEqual(r1[2].player_2_id, ranked[6].id)
        XCTAssertEqual(r1[3].player_1_id, ranked[2].id)
        XCTAssertEqual(r1[3].player_2_id, ranked[5].id)

        // Round 2 feeds from round 1 winners.
        let r2 = built.matches.filter { $0.round == 2 }.sorted { $0.position < $1.position }
        XCTAssertEqual(r2[0].source_match_1_id, r1[0].id)
        XCTAssertEqual(r2[0].source_match_2_id, r1[1].id)
        XCTAssertEqual(r2[1].source_match_1_id, r1[2].id)
        XCTAssertEqual(r2[1].source_match_2_id, r1[3].id)
    }

    func testSixContestantsGetByesForTopSeeds() {
        let ranked = (1...6).map(contestant)
        let built = buildBracket(leagueId: UUID(), seasonId: UUID(), name: "Playoffs", ranked: ranked)

        XCTAssertEqual(nextPowerOfTwo(6), 8)
        XCTAssertEqual(built.matches.count, 7)
        let r1 = built.matches.filter { $0.round == 1 }.sorted { $0.position < $1.position }

        // Slots follow seed order [1,8,4,5,2,7,3,6]; seeds 7 and 8 are byes,
        // so slot 2 (seed 8) and slot 6 (seed 7) have no contestant.
        XCTAssertEqual(r1[0].player_1_id, ranked[0].id) // seed 1
        XCTAssertNil(r1[0].player_2_id)                 // seed 8 = bye
        XCTAssertEqual(r1[1].player_1_id, ranked[3].id) // seed 4
        XCTAssertEqual(r1[1].player_2_id, ranked[4].id) // seed 5
        XCTAssertEqual(r1[2].player_1_id, ranked[1].id) // seed 2
        XCTAssertNil(r1[2].player_2_id)                 // seed 7 = bye
        XCTAssertEqual(r1[3].player_1_id, ranked[2].id) // seed 3
        XCTAssertEqual(r1[3].player_2_id, ranked[5].id) // seed 6
    }

    func testResolveWinnerWithBye() {
        var m = BracketMatch(
            id: UUID(), bracket_id: UUID(), league_id: UUID(), round: 1, position: 0,
            player_1_id: UUID(), team_1_id: nil, player_2_id: nil, team_2_id: nil,
            source_match_1_id: nil, source_match_2_id: nil,
            winner_side: nil, side_1_score: 0, side_2_score: 0,
            details: nil, recorded_at: nil,
            created_at: "now", updated_at: "now"
        )
        XCTAssertEqual(resolveWinner(m), 1) // side 2 is a bye

        m.player_2_id = UUID()
        XCTAssertNil(resolveWinner(m)) // both sides open, no result yet

        m.winner_side = 2
        XCTAssertEqual(resolveWinner(m), 2)
    }

    func testSideContestantIdFollowsAdvancingWinners() {
        let bracketId = UUID()
        let a = match(id: UUID(), bracketId: bracketId, round: 1, position: 0, p1: UUID(), p2: UUID(), winner: 1)
        let b = match(id: UUID(), bracketId: bracketId, round: 1, position: 1, p1: UUID(), p2: UUID(), winner: 2)
        let final = match(id: UUID(), bracketId: bracketId, round: 2, position: 0, p1: nil, p2: nil,
                          source1: a.id, source2: b.id, winner: nil)

        let byId = [a.id: a, b.id: b, final.id: final]
        XCTAssertEqual(sideContestantId(final, side: 1, byId: byId), a.player_1_id)
        XCTAssertEqual(sideContestantId(final, side: 2, byId: byId), b.player_2_id)
        XCTAssertEqual(sideContestantId(final, side: 1, byId: byId), sideContestantId(a, side: 1, byId: byId))
    }

    func testIsEnterable() {
        let bracketId = UUID()
        let open = match(id: UUID(), bracketId: bracketId, round: 1, position: 0, p1: UUID(), p2: UUID())
        XCTAssertTrue(isEnterable(open))

        let withBye = match(id: UUID(), bracketId: bracketId, round: 1, position: 1, p1: UUID(), p2: nil)
        XCTAssertFalse(isEnterable(withBye)) // a bye is not open

        var decided = open
        decided.winner_side = 1
        XCTAssertFalse(isEnterable(decided))
    }

    func testFinalMatch() {
        let bracketId = UUID()
        let r1 = match(id: UUID(), bracketId: bracketId, round: 1, position: 0, p1: UUID(), p2: UUID())
        let r2 = match(id: UUID(), bracketId: bracketId, round: 2, position: 0, p1: nil, p2: nil,
                       source1: r1.id, source2: r1.id)
        let champ = match(id: UUID(), bracketId: bracketId, round: 3, position: 0, p1: nil, p2: nil,
                          source1: r2.id, source2: r2.id)
        XCTAssertEqual(finalMatch([r1, r2, champ])?.id, champ.id)
    }

    // MARK: - helpers

    private func match(
        id: UUID, bracketId: UUID, round: Int, position: Int,
        p1: UUID?, p2: UUID?, source1: UUID? = nil, source2: UUID? = nil, winner: Int? = nil
    ) -> BracketMatch {
        BracketMatch(
            id: id, bracket_id: bracketId, league_id: UUID(), round: round, position: position,
            player_1_id: p1, team_1_id: nil, player_2_id: p2, team_2_id: nil,
            source_match_1_id: source1, source_match_2_id: source2,
            winner_side: winner, side_1_score: 0, side_2_score: 0,
            details: nil, recorded_at: winner != nil ? "now" : nil,
            created_at: "now", updated_at: "now"
        )
    }
}
