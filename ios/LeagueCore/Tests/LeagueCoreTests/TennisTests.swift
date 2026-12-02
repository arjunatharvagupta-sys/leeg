import XCTest
@testable import LeagueCore

final class TennisTests: XCTestCase {
    private let defaultFormat = TennisFormat.default

    // --- normalizeTennisFormat ---------------------------------------------

    func testNormalizeNilFallsBackToDefault() {
        XCTAssertEqual(normalizeTennisFormat(nil), .default)
    }

    func testNormalizeBadValuesFallBackToDefault() {
        let rules = ScoringRules(format: .object([
            "bestOf": .number(99),
            "gamesPerSet": .number(1),
            "tiebreak": .string("weird"),
            "decider": .string("weird"),
        ]))
        XCTAssertEqual(normalizeTennisFormat(rules.format), .default)
    }

    func testNormalizeValidValues() {
        let rules = ScoringRules(format: .object([
            "bestOf": .number(5),
            "gamesPerSet": .number(7),
            "tiebreak": .string("none"),
            "decider": .string("super_tiebreak"),
        ]))
        XCTAssertEqual(
            normalizeTennisFormat(rules.format),
            TennisFormat(bestOf: 5, gamesPerSet: 7, tiebreak: .none, decider: .super_tiebreak)
        )
    }

    // --- validateSetRow ----------------------------------------------------

    func testEmptyRowIsValidAndSkipped() {
        XCTAssertNil(validateSetRow(TennisSetDetail(s1: 0, s2: 0), format: defaultFormat))
    }

    func testValidSet() {
        XCTAssertNil(validateSetRow(TennisSetDetail(s1: 6, s2: 4), format: defaultFormat))
    }

    func testSetTooShort() {
        XCTAssertEqual(
            validateSetRow(TennisSetDetail(s1: 4, s2: 2), format: defaultFormat),
            "A set goes to 6 games — enter the full set score."
        )
    }

    func testSetMustWinByTwo() {
        XCTAssertEqual(
            validateSetRow(TennisSetDetail(s1: 7, s2: 6), format: defaultFormat),
            "Enter the tiebreak points (e.g. 7–5)."
        )
        XCTAssertEqual(
            validateSetRow(TennisSetDetail(s1: 6, s2: 5), format: defaultFormat),
            "A set is won by 2 games."
        )
    }

    func testTiebreakSetWithoutPoints() {
        XCTAssertEqual(
            validateSetRow(TennisSetDetail(s1: 7, s2: 6), format: defaultFormat),
            "Enter the tiebreak points (e.g. 7–5)."
        )
    }

    func testTiebreakSetValid() {
        XCTAssertNil(validateSetRow(
            TennisSetDetail(s1: 7, s2: 6, tb1: 7, tb2: 5),
            format: defaultFormat
        ))
    }

    func testTiebreakMustReachSeven() {
        XCTAssertEqual(
            validateSetRow(TennisSetDetail(s1: 7, s2: 6, tb1: 6, tb2: 5), format: defaultFormat),
            "A tiebreak goes to 7 points."
        )
    }

    func testTiebreakWinnerMustMatchSetWinner() {
        XCTAssertEqual(
            validateSetRow(TennisSetDetail(s1: 7, s2: 6, tb1: 5, tb2: 7), format: defaultFormat),
            "The tiebreak winner must match the set winner."
        )
    }

    func testSuperTiebreakValid() {
        XCTAssertNil(validateSetRow(
            TennisSetDetail(s1: 0, s2: 0, tb1: 10, tb2: 8, isSuper: true),
            format: defaultFormat
        ))
    }

    func testSuperTiebreakTooShort() {
        XCTAssertEqual(
            validateSetRow(TennisSetDetail(s1: 0, s2: 0, tb1: 9, tb2: 7, isSuper: true), format: defaultFormat),
            "A match tiebreak goes to 10 points."
        )
    }

    // --- evaluateMatch -----------------------------------------------------

    func testStraightSetsWin() {
        let sets = [
            TennisSetDetail(s1: 6, s2: 4),
            TennisSetDetail(s1: 6, s2: 2),
            TennisSetDetail(s1: 0, s2: 0),
        ]
        let eval = evaluateMatch(sets, format: defaultFormat)
        XCTAssertEqual(eval.winner, 1)
        XCTAssertEqual(eval.setsWon.0, 2)
        XCTAssertEqual(eval.setsWon.1, 0)
    }

    func testSuperTiebreakDecides() {
        let sets = [
            TennisSetDetail(s1: 6, s2: 4),
            TennisSetDetail(s1: 3, s2: 6),
            TennisSetDetail(s1: 0, s2: 0, tb1: 10, tb2: 7, isSuper: true),
        ]
        let eval = evaluateMatch(sets, format: defaultFormat)
        XCTAssertEqual(eval.winner, 1)
        XCTAssertEqual(eval.setsWon.0, 2)
    }

    func testUndecided() {
        let sets = [TennisSetDetail(s1: 6, s2: 4)]
        let eval = evaluateMatch(sets, format: defaultFormat)
        XCTAssertNil(eval.winner)
    }

    // --- Formatting --------------------------------------------------------

    func testFormatSetScoreWithTiebreak() {
        XCTAssertEqual(formatSetScore(TennisSetDetail(s1: 7, s2: 6, tb1: 7, tb2: 5)), "7–6(7)")
        XCTAssertEqual(formatSetScore(TennisSetDetail(s1: 6, s2: 4)), "6–4")
        XCTAssertEqual(formatSetScore(TennisSetDetail(s1: 0, s2: 0, tb1: 10, tb2: 8, isSuper: true)), "10–8")
    }

    func testFormatMatchScore() {
        let details = TennisResultDetails(
            sets: [
                TennisSetDetail(s1: 6, s2: 4),
                TennisSetDetail(s1: 3, s2: 6),
                TennisSetDetail(s1: 7, s2: 6, tb1: 7, tb2: 5),
            ],
            format: defaultFormat
        )
        XCTAssertEqual(formatMatchScore(details), "6–4, 3–6, 7–6(7)")
    }
}
