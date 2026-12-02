import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    // web/src/index.css :root tokens
    static let turf950 = Color(hex: 0x04130d)  // app background
    static let turf900 = Color(hex: 0x071d13)
    static let turf800 = Color(hex: 0x0b2b1b)
    static let turf700 = Color(hex: 0x12462a)
    static let paper = Color(hex: 0xf2f0d9)        // body text
    static let paperDim = Color(hex: 0xb9c7aa)     // muted text
    static let lime = Color(hex: 0xd9ff5a)         // accents
    static let limeSoft = Color(hex: 0xd9ff5a, alpha: 0.14)
    static let mint = Color(hex: 0x86edc0)
    static let orange = Color(hex: 0xff885d)
    static let danger = Color(hex: 0xff7566)
    static let line = Color(hex: 0xf2f0d9, alpha: 0.22)
    static let lineSoft = Color(hex: 0xf2f0d9, alpha: 0.11)
    static let inputBg = Color(hex: 0x020e09, alpha: 0.72)
    static let cardBg = Color(hex: 0x04170f, alpha: 0.72)
}

enum Theme {
    /// Display type — self-hosted "Jersey M54" (same font file the web app
    /// uses; registered via UIAppFonts in the project). Falls back to the
    /// system font if the family name ever changes.
    static let displayFont = "Jersey M54"
}

extension Text {
    /// Display type used like a sports magazine masthead: uppercase, tracked.
    func display(size: CGFloat, tracking: CGFloat = 0.045, color: Color = .paper) -> Text {
        self.font(.custom(Theme.displayFont, size: size))
            .tracking(size * tracking)
            .foregroundColor(color)
            .textCase(.uppercase)
    }
}
