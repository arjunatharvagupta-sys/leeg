import LeagueCore
import Supabase
import SwiftUI

/// Port of web/src/components/panels/TennisResultForm.tsx — set-by-set score
/// entry with the full validation pipeline from LeagueCore/Tennis.swift.
struct TennisResultForm: View {
    struct RowInput: Equatable {
        var s1 = ""
        var s2 = ""
        var tb1 = ""
        var tb2 = ""
        var isSuper = false

        var isEmpty: Bool {
            s1.isEmpty && s2.isEmpty && tb1.isEmpty && tb2.isEmpty
        }

        func number(_ v: String) -> Int {
            Int(v) ?? 0
        }
    }

    let match: MatchWithDetails
    let format: TennisFormat
    let name1: String
    let name2: String
    let onSaved: () async -> Void

    @State private var rows: [RowInput]
    @State private var error = ""
    @State private var busy = false

    private let client = SupabaseEnv.client

    init(match: MatchWithDetails, format: TennisFormat, name1: String, name2: String, onSaved: @escaping () async -> Void) {
        self.match = match
        self.format = format
        self.name1 = name1
        self.name2 = name2
        self.onSaved = onSaved

        var initial: [RowInput] = []
        if let details = decodeTennisDetails(match.result?.details) {
            for s in details.sets {
                initial.append(RowInput(
                    s1: String(s.s1),
                    s2: String(s.s2),
                    tb1: s.tb1.map(String.init) ?? "",
                    tb2: s.tb2.map(String.init) ?? "",
                    isSuper: s.isSuper
                ))
            }
        }
        while initial.count < format.bestOf {
            let index = initial.count
            initial.append(RowInput(
                isSuper: index == format.bestOf - 1 && format.decider == .super_tiebreak
            ))
        }
        _rows = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(name1) vs \(name2) — enter the game score of each set (\(format.gamesPerSet) games, win by 2)\(format.tiebreak == .standard ? ", 7-point tiebreak at 6–6" : "").")
                .font(.system(size: 12))
                .foregroundColor(.paperDim)

            ForEach(Array(rows.indices), id: \.self) { index in
                setRow(index)
            }

            if !preview.isEmpty {
                Text("Score: \(preview)")
                    .font(.system(size: 14))
                    .fontWeight(.semibold)
                    .foregroundColor(.lime)
                    .padding(.top, 6)
            }
            if !error.isEmpty {
                Text(error).font(.system(size: 12)).foregroundColor(.danger)
            }

            LPButton(title: busy ? "Saving…" : (match.result != nil ? "Update result" : "Save result")) {
                Task { await submit() }
            }
        }
        .padding(.top, 6)
    }

    // MARK: - Rows

    @ViewBuilder
    private func setRow(_ index: Int) -> some View {
        let row = rows[index]
        let isDecider = index == rows.count - 1 && format.decider == .super_tiebreak
        let isTbSet = format.tiebreak == .standard && !row.isSuper
            && ((row.number(row.s1) == format.gamesPerSet + 1 && row.number(row.s2) == format.gamesPerSet)
                || (row.number(row.s2) == format.gamesPerSet + 1 && row.number(row.s1) == format.gamesPerSet))

        HStack(spacing: 8) {
            Text(isDecider ? "Decider" : "Set \(index + 1)")
                .display(size: 12)
                .foregroundColor(.paperDim)
                .frame(width: 76, alignment: .leading)

            if row.isSuper {
                numberField("10", text: binding(for: index, keyPath: \.tb1))
                Text("–").foregroundColor(.paperDim)
                numberField("8", text: binding(for: index, keyPath: \.tb2))
                Text("match tiebreak (first to 10)")
                    .font(.system(size: 11))
                    .foregroundColor(.paperDim)
            } else {
                numberField("6", text: gamesBinding(for: index, keyPath: \.s1))
                Text("–").foregroundColor(.paperDim)
                numberField("4", text: gamesBinding(for: index, keyPath: \.s2))
                if isTbSet {
                    Text("TB")
                        .display(size: 11, color: .paperDim)
                    numberField("7", text: binding(for: index, keyPath: \.tb1), narrow: true)
                    Text("–").foregroundColor(.paperDim)
                    numberField("5", text: binding(for: index, keyPath: \.tb2), narrow: true)
                }
            }

            if isDecider {
                Menu {
                    Button("Full set") {
                        setRow(index, isSuper: false, clear: ["tb1", "tb2"])
                    }
                    Button("10-point match tiebreak") {
                        setRow(index, isSuper: true, clear: ["s1", "s2"])
                    }
                } label: {
                    Text(row.isSuper ? "10-point match tiebreak" : "Full set")
                        .font(.system(size: 12))
                        .foregroundColor(.lime)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func numberField(_ placeholder: String, text: Binding<String>, narrow: Bool = false) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(.system(size: 16))
            .foregroundColor(.paper)
            .frame(width: narrow ? 46 : 56)
            .padding(.vertical, 9)
            .background(Color.inputBg)
            .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
    }

    // MARK: - Bindings

    private func binding(for index: Int, keyPath: WritableKeyPath<RowInput, String>) -> Binding<String> {
        Binding(
            get: { rows[index][keyPath: keyPath] },
            set: { rows[index][keyPath: keyPath] = $0 }
        )
    }

    /// Games binding with the web's tiebreak prefill: reaching games-per-set
    /// all (6–6) reveals and prefills a 7-point tiebreak.
    private func gamesBinding(for index: Int, keyPath: WritableKeyPath<RowInput, String>) -> Binding<String> {
        Binding(
            get: { rows[index][keyPath: keyPath] },
            set: { newValue in
                var next = rows[index]
                next[keyPath: keyPath] = newValue
                if format.tiebreak == .standard && next.tb1.isEmpty && next.tb2.isEmpty {
                    let g1 = next.number(next.s1)
                    let g2 = next.number(next.s2)
                    let isTbSet =
                        (g1 == format.gamesPerSet + 1 && g2 == format.gamesPerSet)
                        || (g2 == format.gamesPerSet + 1 && g1 == format.gamesPerSet)
                    if isTbSet {
                        next.tb1 = g1 > g2 ? "7" : "5"
                        next.tb2 = g1 > g2 ? "5" : "7"
                    }
                }
                rows[index] = next
            }
        )
    }

    private func setRow(_ index: Int, isSuper: Bool, clear: [String]) {
        var next = rows[index]
        next.isSuper = isSuper
        if clear.contains("s1") { next.s1 = ""; next.s2 = "" }
        if clear.contains("tb1") { next.tb1 = ""; next.tb2 = "" }
        rows[index] = next
    }

    // MARK: - Preview + submit

    private var preview: String {
        rows
            .filter { !$0.isEmpty }
            .map { row in
                TennisSetDetail(
                    s1: row.number(row.s1),
                    s2: row.number(row.s2),
                    tb1: row.tb1.isEmpty ? nil : row.number(row.tb1),
                    tb2: row.tb2.isEmpty ? nil : row.number(row.tb2),
                    isSuper: row.isSuper
                )
            }
            .map(formatSetScore)
            .joined(separator: ", ")
    }

    private func submit() async {
        error = ""
        var details: [TennisSetDetail] = []
        for (index, row) in rows.enumerated() {
            if row.isEmpty { continue }
            let detail = TennisSetDetail(
                s1: row.number(row.s1),
                s2: row.number(row.s2),
                tb1: row.tb1.isEmpty ? nil : row.number(row.tb1),
                tb2: row.tb2.isEmpty ? nil : row.number(row.tb2),
                isSuper: row.isSuper
            )
            if let err = validateSetRow(detail, format: format) {
                error = row.isSuper ? "Match tiebreak: \(err)" : "Set \(index + 1): \(err)"
                return
            }
            let before = evaluateMatch(details, format: format)
            if before.winner != nil {
                error = "The match was already decided after set \(details.count) — leave the later sets empty."
                return
            }
            details.append(detail)
        }
        if details.isEmpty {
            error = "Enter the score for at least one set."
            return
        }
        let result = evaluateMatch(details, format: format)
        guard let winner = result.winner else {
            error = "Enter enough sets to decide the match — first to \(setsToWin(format.bestOf)) sets."
            return
        }

        busy = true
        do {
            try await client.from("match_results").upsert(
                MatchResultInsert(
                    match_id: match.id,
                    winner_side: winner,
                    side_1_score: result.setsWon.0,
                    side_2_score: result.setsWon.1,
                    details: flexJSON(TennisResultDetails(sets: details, format: format))
                ),
                onConflict: "match_id",
                returning: .minimal
            ).execute()
            try await client.from("matches")
                .update(["status": "completed"])
                .eq("id", value: match.id)
                .execute()
            await onSaved()
        } catch {
            error = friendly(error)
        }
        busy = false
    }
}
