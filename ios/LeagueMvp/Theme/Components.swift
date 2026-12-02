import SwiftUI

// ---------------------------------------------------------------------------
// Editorial primitives translated from web/src/index.css
// ---------------------------------------------------------------------------

/// "01 / YOUR COMPETITION DESK" — lime rule + tracked caps.
struct Eyebrow: View {
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(Color.lime)
                .frame(width: 34, height: 1)
            Text(text)
                .display(size: 11, tracking: 0.16, color: .lime)
        }
    }
}

/// A page-title row like `<h1>Your leagues<span>_</span></h1>`.
struct MastheadTitle: View {
    let title: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(title)
                .display(size: 52)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            Text("_")
                .display(size: 52, color: .lime)
        }
    }
}

// ---------------------------------------------------------------------------
// Buttons
// ---------------------------------------------------------------------------

struct LPButton: View {
    enum Kind {
        case primary, ghost, danger
    }

    let title: String
    var kind: Kind = .primary
    var small = false
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .display(size: small ? 13 : 17, tracking: 0.07)
                .foregroundColor(foreground)
                .frame(maxWidth: small ? nil : .infinity)
                .padding(.horizontal, small ? 13 : 19)
                .padding(.vertical, small ? 9 : 13)
                .background(background)
                .overlay(
                    Rectangle().stroke(borderColor, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
    }

    private var foreground: Color {
        switch kind {
        case .primary: return .turf950
        case .ghost: return .paper
        case .danger: return .danger
        }
    }

    private var background: Color {
        switch kind {
        case .primary: return .lime
        case .ghost: return .turf950.opacity(0.24)
        case .danger: return .clear
        }
    }

    private var borderColor: Color {
        switch kind {
        case .primary: return .lime
        case .ghost: return .line
        case .danger: return .danger
        }
    }
}

/// The `.link` style — bare lime text button.
struct LPLink: View {
    let title: String
    var small = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: small ? 13 : 15))
                .foregroundColor(.lime)
        }
        .buttonStyle(.plain)
    }
}

// ---------------------------------------------------------------------------
// Forms
// ---------------------------------------------------------------------------

/// Boxed dark input matching `input`/`select` in the web CSS, with a lime
/// focus ring and left accent.
struct LPInput: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var autocapitalization: TextInputAutocapitalization = .sentences
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(keyboard)
            .textInputAutocapitalization(autocapitalization)
            .autocorrectionDisabled()
            .focused($focused)
            .font(.system(size: 16))
            .foregroundColor(.paper)
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Color.inputBg)
            .overlay(
                Rectangle().stroke(focused ? Color.lime : Color.line, lineWidth: 1)
            )
            .overlay(alignment: .leading) {
                if focused {
                    Rectangle().fill(Color.lime).frame(width: 3)
                }
            }
            .animation(.easeOut(duration: 0.12), value: focused)
    }
}

struct LPSecureInput: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        SecureField(placeholder, text: $text)
            .focused($focused)
            .font(.system(size: 16))
            .foregroundColor(.paper)
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Color.inputBg)
            .overlay(
                Rectangle().stroke(focused ? Color.lime : Color.line, lineWidth: 1)
            )
            .overlay(alignment: .leading) {
                if focused {
                    Rectangle().fill(Color.lime).frame(width: 3)
                }
            }
            .animation(.easeOut(duration: 0.12), value: focused)
    }
}

/// A native menu styled like the web's `<select>` box.
struct LPSelect<T: Hashable>: View {
    @Binding var selection: T
    let options: [(T, String)]

    var body: some View {
        Menu {
            ForEach(options, id: \.0) { option in
                Button(option.1) { selection = option.0 }
            }
        } label: {
            selectLabel(options.first { $0.0 == selection }?.1 ?? "Choose…")
        }
    }

    private func selectLabel(_ title: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(.paper)
                .lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.down")
                .font(.system(size: 11))
                .foregroundColor(.paperDim)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(Color.inputBg)
        .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
    }
}

/// Variant whose selection can be nil ("Choose…" / "All seasons").
struct LPSelectOptional<T: Hashable>: View {
    @Binding var selection: T?
    let options: [(T?, String)]

    var body: some View {
        Menu {
            ForEach(options, id: \.0) { option in
                Button(option.1) { selection = option.0 }
            }
        } label: {
            HStack(spacing: 10) {
                Text(options.first { $0.0 == selection }?.1 ?? "Choose…")
                    .font(.system(size: 15))
                    .foregroundColor(.paper)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11))
                    .foregroundColor(.paperDim)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Color.inputBg)
            .overlay(Rectangle().stroke(Color.line, lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Labeled field wrapper matching `.field` — dim caps label above content.
struct LPField<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .display(size: 11, tracking: 0.11, color: .paperDim)
            content
        }
    }
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

/// The bordered form card with the lime left edge (`form.card`).
struct FormCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBg)
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.lime).frame(width: 4)
        }
        .overlay(
            Rectangle().stroke(Color.line, lineWidth: 1)
        )
    }
}

/// A flat list row separated by a hairline — the web's `.list li` + `.card`.
struct ListRow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.lineSoft).frame(height: 1)
        }
    }
}

// ---------------------------------------------------------------------------
// Navigation, pills, matchup
// ---------------------------------------------------------------------------

/// The uppercase underline tab bar (`.tabs` / `.tab`).
struct LPTabBar: View {
    let tabs: [String]
    @Binding var selection: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 21) {
                ForEach(tabs, id: \.self) { tab in
                    Button {
                        selection = tab
                    } label: {
                        VStack(spacing: 0) {
                            Text(tab)
                                .display(size: 15)
                                .foregroundColor(selection == tab ? .lime : .paperDim)
                            Rectangle()
                                .fill(selection == tab ? Color.lime : Color.clear)
                                .frame(height: 3)
                                .padding(.top, 12)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 16)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.line).frame(height: 1)
        }
    }
}

/// Status pill (`OWNER`, season status, outcome W/L/D…).
struct StatusPill: View {
    let text: String
    var color: Color = .paper

    var body: some View {
        Text(text)
            .display(size: 11, tracking: 0.05)
            .foregroundColor(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .overlay(Rectangle().stroke(color, lineWidth: 1))
    }
}

/// Outcome pill: W mint, L danger, D yellow.
struct OutcomePill: View {
    let outcome: String

    private var color: Color {
        switch outcome {
        case "W": return .mint
        case "L": return .danger
        default: return Color(hex: 0xf5cf68)
        }
    }

    var body: some View {
        Text(outcome)
            .display(size: 11, tracking: 0.05)
            .foregroundColor(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color.opacity(0.1))
            .overlay(Rectangle().stroke(color, lineWidth: 1))
    }
}

/// The three-column matchup row (`name — score — name`), winner in lime.
struct LPMatchup: View {
    let name1: String
    let center: String
    let name2: String
    var winner: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name1)
                .font(.system(size: 19))
                .fontWeight(winner == 1 ? .bold : .regular)
                .foregroundColor(winner == 1 ? .lime : .paper)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(center)
                .font(.system(size: 14))
                .foregroundColor(.paperDim)
                .fixedSize()
            Text(name2)
                .font(.system(size: 19))
                .fontWeight(winner == 2 ? .bold : .regular)
                .foregroundColor(winner == 2 ? .lime : .paper)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Dashed join code display (`.join-code`).
struct JoinCodeView: View {
    let code: String?

    var body: some View {
        Text(code ?? "—")
            .display(size: 28, tracking: 0.2)
            .foregroundColor(.lime)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .overlay(
                Rectangle().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                    .foregroundColor(.lime)
            )
    }
}
