import SwiftUI

/// A short refresh transition for Sahara, Lantern, and Monsoon. A handful of shapes, then it is gone.
/// Reduce Motion never reaches this view. The plan plays a fade instead.
struct GentlePackCanvas: View {
    let style: PackMotion.Style
    let progress: Double

    var body: some View {
        Canvas { context, size in
            let dots = PackMotion.dots(style: style, progress: progress, reduceMotion: false)
            let width = Double(size.width)
            let height = Double(size.height)
            for dot in dots {
                let color = tint.opacity(dot.alpha)
                switch style {
                case .heat, .lanterns:
                    let side = width * dot.length * (style == .lanterns ? 2.2 : 1.4)
                    let rect = CGRect(x: dot.x * width - side / 2, y: dot.y * height - side / 2, width: side, height: side)
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                case .rain:
                    var line = Path()
                    let x = dot.x * width
                    let y = dot.y * height
                    line.move(to: CGPoint(x: x, y: y))
                    line.addLine(to: CGPoint(x: x + width * 0.01, y: y + height * dot.length))
                    context.stroke(line, with: .color(color), lineWidth: 1.5)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var tint: Color {
        switch style {
        case .heat: return Color(red: 0.95, green: 0.78, blue: 0.45)
        case .lanterns: return Color(red: 0.98, green: 0.72, blue: 0.38)
        case .rain: return Color(red: 0.75, green: 0.84, blue: 0.95)
        }
    }
}
