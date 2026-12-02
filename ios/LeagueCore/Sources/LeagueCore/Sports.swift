import Foundation

// Mirror of web/src/lib/sports.ts. Sports are declared here; the league,
// match, result, and standings screens adapt via `usesTeams`,
// `scoringRules.allow_draws`, and the label fields.

public enum FormatFieldType: Sendable {
    case select([FormatFieldOption])
    case number(min: Int, max: Int)
}

public struct FormatFieldOption: Sendable, Equatable {
    public let value: String
    public let label: String
    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

public struct FormatField: Sendable {
    public let key: String
    public let label: String
    public let type: FormatFieldType
    public let defaultValue: FlexJSON
    public let hint: String?

    public init(key: String, label: String, type: FormatFieldType, defaultValue: FlexJSON, hint: String? = nil) {
        self.key = key
        self.label = label
        self.type = type
        self.defaultValue = defaultValue
        self.hint = hint
    }
}

public struct SportDef: Sendable {
    public let id: String
    public let label: String
    public let enabled: Bool
    public let usesTeams: Bool
    public let scoringRules: ScoringRules
    /// Label for each side's score input when entering a result (e.g. "Sets won").
    public let scoreLabel: String
    /// Label for the score column in the standings table (e.g. "Sets").
    public let statLabel: String
    public let formatFields: [FormatField]
    public let formatDefaults: [String: FlexJSON]
    public let note: String?

    public init(
        id: String, label: String, enabled: Bool, usesTeams: Bool,
        scoringRules: ScoringRules, scoreLabel: String, statLabel: String,
        formatFields: [FormatField] = [], formatDefaults: [String: FlexJSON] = [:],
        note: String? = nil
    ) {
        self.id = id
        self.label = label
        self.enabled = enabled
        self.usesTeams = usesTeams
        self.scoringRules = scoringRules
        self.scoreLabel = scoreLabel
        self.statLabel = statLabel
        self.formatFields = formatFields
        self.formatDefaults = formatDefaults
        self.note = note
    }
}

public enum Sports {
    public static let all: [SportDef] = [
        SportDef(
            id: "tennis",
            label: "Tennis",
            enabled: true,
            usesTeams: false,
            scoringRules: ScoringRules(points_for_win: 1, points_for_draw: 0, points_for_loss: 0, allow_draws: false),
            scoreLabel: "Sets won",
            statLabel: "Sets",
            formatFields: [
                FormatField(
                    key: "bestOf", label: "Format", type: .select([
                        FormatFieldOption(value: "3", label: "Best of 3 (first to 2 sets)"),
                        FormatFieldOption(value: "5", label: "Best of 5 (first to 3 sets)"),
                    ]),
                    defaultValue: .number(3)
                ),
                FormatField(
                    key: "gamesPerSet", label: "Games per set", type: .number(min: 4, max: 10),
                    defaultValue: .number(6),
                    hint: "A set is won by this many games, by 2."
                ),
                FormatField(
                    key: "tiebreak", label: "Tiebreak", type: .select([
                        FormatFieldOption(value: "standard", label: "7-point tiebreak at 6–6"),
                        FormatFieldOption(value: "none", label: "No tiebreak — keep playing (win by 2)"),
                    ]),
                    defaultValue: .string("standard")
                ),
                FormatField(
                    key: "decider", label: "Final set at match point", type: .select([
                        FormatFieldOption(value: "third_set", label: "Play a full final set"),
                        FormatFieldOption(value: "super_tiebreak", label: "10-point match tiebreak instead of the final set"),
                    ]),
                    defaultValue: .string("third_set")
                ),
            ],
            formatDefaults: [
                "bestOf": .number(3),
                "gamesPerSet": .number(6),
                "tiebreak": .string("standard"),
                "decider": .string("third_set"),
            ]
        ),
        SportDef(
            id: "pickleball",
            label: "Pickleball",
            enabled: false,
            usesTeams: false,
            scoringRules: ScoringRules(points_for_win: 1, points_for_draw: 0, points_for_loss: 0, allow_draws: false),
            scoreLabel: "Games won",
            statLabel: "Games",
            note: "Coming soon"
        ),
        SportDef(
            id: "soccer",
            label: "Soccer",
            enabled: false,
            usesTeams: true,
            scoringRules: ScoringRules(points_for_win: 3, points_for_draw: 1, points_for_loss: 0, allow_draws: true),
            scoreLabel: "Goals",
            statLabel: "Goals",
            note: "Coming soon"
        ),
    ]

    public static func sportById(_ id: String?) -> SportDef {
        all.first { $0.id == id } ?? all[0]
    }

    public static var enabled: [SportDef] { all.filter(\.enabled) }
}

/// Builds the scoring_rules payload for a new league: the sport's defaults plus
/// the chosen format values (numbers stay numbers, select values that look like
/// integers are stored as integers — same behavior as the web app).
public func mergedScoringRules(sport: SportDef, formatValues: [String: FlexJSON]) -> ScoringRules {
    var rules = sport.scoringRules
    var format: [String: FlexJSON] = [:]
    for f in sport.formatFields {
        let raw = formatValues[f.key] ?? f.defaultValue
        // Match the web's coercion: numeric fields stay numbers; select fields
        // become numbers when they look like integers (e.g. bestOf "3").
        if case .string(let s) = raw, let n = Int(s) {
            format[f.key] = .number(Double(n))
        } else {
            format[f.key] = raw
        }
    }
    if !format.isEmpty { rules.format = .object(format) }
    return rules
}
