import SwiftUI

/// Port of web/src/components/AsciiBackground.tsx — a quiet ASCII field behind
/// the app. Same character ramp, same data-wave flow, same turf palette, drawn
/// in a SwiftUI Canvas at ~30 fps (the web version runs at rAF; 30fps keeps
/// the iPhone cool and the effect reads identically). Non-interactive to match
/// the web's `pointer-events: none`.
struct AsciiBackgroundView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let characters = Array(" .,:;irsXA253hMHGS#9B&@")

    var body: some View {
        ZStack {
            canvas
            vignette
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var canvas: some View {
        GeometryReader { geo in
            if reduceMotion {
                Canvas { ctx, size in
                    draw(ctx, size: size, elapsed: 0)
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    Canvas { ctx, size in
                        draw(ctx, size: size, elapsed: context.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
        }
    }

    /// Layered gradients matching the CSS `.ascii-vignette` (plus the lime
    /// vertical rule scanline from `.ascii-vignette::after`).
    private var vignette: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x030806, alpha: 0.74), .clear, Color(hex: 0x030806, alpha: 0.5)],
                startPoint: .leading, endPoint: .trailing
            )
            LinearGradient(
                colors: [Color(hex: 0x030806, alpha: 0.82), .clear, Color(hex: 0x030806, alpha: 0.68)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(
                colors: [.clear, Color(hex: 0x010403, alpha: 0.54)],
                center: UnitPoint(x: 0.5, y: 0.44), startRadius: 40, endRadius: 900
            )
        }
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize, elapsed: TimeInterval) {
        // The web uses fontSize 10 below 600px — every iPhone.
        let fontSize: CGFloat = 10
        let cellWidth = fontSize * 0.62
        let cellHeight = fontSize * 1.14
        let columns = Int(ceil(size.width / cellWidth)) + 1
        let rows = Int(ceil(size.height / cellHeight)) + 1

        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0x050806)))

        for row in 0..<rows {
            let y = (CGFloat(row) + 0.5) * cellHeight
            let ny = y / size.height
            for column in 0..<columns {
                let x = (CGFloat(column) + 0.5) * cellWidth
                let nx = x / size.width
                let flow = sin(nx * 12.5 - elapsed * 0.56 + sin(ny * 7 + elapsed * 0.22) * 1.6)
                let crossFlow = cos(ny * 17 - elapsed * 0.31 + nx * 4.5)
                let grain = sin((nx + ny) * 34 + elapsed * 0.18)
                var value = 0.29 + flow * 0.19 + crossFlow * 0.12 + grain * 0.06
                value = min(max(value, 0), 1)

                let index = Int(value * CGFloat(characters.count - 1))
                let ch = characters[index]
                if ch == " " { continue }

                let brightness = 132 + value * 100
                let color = Color(
                    red: brightness * 0.62 / 255,
                    green: brightness / 255,
                    blue: brightness * 0.66 / 255,
                    opacity: 0.12 + value * 0.34
                )
                let text = Text(String(ch))
                    .font(.system(size: fontSize, design: .monospaced))
                    .foregroundColor(color)
                ctx.draw(text, at: CGPoint(x: x, y: y))
            }
        }
    }
}
