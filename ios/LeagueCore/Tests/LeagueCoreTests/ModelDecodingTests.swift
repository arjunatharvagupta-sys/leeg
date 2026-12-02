import XCTest
@testable import LeagueCore

final class ModelDecodingTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testDecodeLeagueWithScoringRules() throws {
        let json = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "name": "Sunday Singles",
          "sport": "tennis",
          "owner_id": "22222222-2222-2222-2222-222222222222",
          "scoring_rules": {
            "points_for_win": 1,
            "points_for_draw": 0,
            "points_for_loss": 0,
            "allow_draws": false,
            "format": { "bestOf": 3, "gamesPerSet": 6, "tiebreak": "standard", "decider": "third_set" }
          },
          "is_active": true,
          "join_code": "AB12CD34",
          "created_at": "2026-08-01T12:00:00.000Z",
          "updated_at": "2026-08-01T12:00:00.000Z"
        }
        """
        let league = try decode(League.self, json)
        XCTAssertEqual(league.name, "Sunday Singles")
        XCTAssertEqual(league.join_code, "AB12CD34")
        XCTAssertEqual(league.scoring_rules?.effectiveWin, 1)
        XCTAssertEqual(normalizeTennisFormat(league.scoring_rules?.format), .default)
        XCTAssertEqual(league.scoring_rules?.format?.string("tiebreak"), "standard")
    }

    func testDecodeMatchResultWithTennisDetails() throws {
        let json = """
        {
          "match_id": "33333333-3333-3333-3333-333333333333",
          "winner_side": 1,
          "side_1_score": 2,
          "side_2_score": 1,
          "details": {
            "type": "tennis",
            "sets": [
              { "s1": 6, "s2": 4, "tb1": null, "tb2": null, "super": false },
              { "s1": 3, "s2": 6, "tb1": null, "tb2": null, "super": false },
              { "s1": 7, "s2": 6, "tb1": 7, "tb2": 5, "super": false }
            ],
            "format": { "bestOf": 3, "gamesPerSet": 6, "tiebreak": "standard", "decider": "third_set" }
          },
          "recorded_at": "2026-08-01T12:00:00.000Z"
        }
        """
        let result = try decode(MatchResult.self, json)
        XCTAssertEqual(result.winner_side, 1)
        XCTAssertEqual(formatResultScore(result), "2–1 · 6–4, 3–6, 7–6(7)")
        XCTAssertTrue(isTennisDetails(result.details))
    }

    func testDecodeStandingRow() throws {
        let json = """
        {
          "league_id": "11111111-1111-1111-1111-111111111111",
          "season_id": "44444444-4444-4444-4444-444444444444",
          "side_id": "55555555-5555-5555-5555-555555555555",
          "side_number": 1,
          "contestant_type": "player",
          "contestant_name": "Rafa",
          "contestant_id": "66666666-6666-6666-6666-666666666666",
          "played": 5, "wins": 4, "draws": 0, "losses": 1,
          "points_for": 12, "points_against": 5, "score_difference": 7,
          "points": 4
        }
        """
        let row = try decode(StandingRow.self, json)
        XCTAssertEqual(row.contestant_name, "Rafa")
        XCTAssertEqual(row.points, 4)
        XCTAssertEqual(row.score_difference, 7)
    }

    func testDecodeTennisResultDetailsRoundTrip() throws {
        let details = TennisResultDetails(
            sets: [
                TennisSetDetail(s1: 6, s2: 4),
                TennisSetDetail(s1: 0, s2: 0, tb1: 10, tb2: 6, isSuper: true),
            ],
            format: TennisFormat(bestOf: 5, gamesPerSet: 6, tiebreak: .standard, decider: .third_set)
        )
        let data = try JSONEncoder().encode(details)
        let back = try JSONDecoder().decode(TennisResultDetails.self, from: data)
        XCTAssertEqual(back, details)
        XCTAssertEqual(back.sets.count, 2)
        XCTAssertTrue(back.sets[1].isSuper)
    }

    func testMatchResultInsertEncodesExplicitNullWinner() throws {
        let insert = MatchResultInsert(
            match_id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            winner_side: nil, side_1_score: 1, side_2_score: 1, details: nil
        )
        let data = try JSONEncoder().encode(insert)
        let json = String(data: data, encoding: .utf8)!
        XCTAssertTrue(json.contains("\"winner_side\":null"), "draws must send an explicit null, got: \(json)")
    }

    func testFormattingParsesFractionalAndPlainTimestamps() {
        XCTAssertNotNil(parseISO("2026-08-22T15:00:00.000Z"))
        XCTAssertNotNil(parseISO("2026-08-22T15:00:00Z"))
        XCTAssertNil(parseISO(nil))
    }
}
