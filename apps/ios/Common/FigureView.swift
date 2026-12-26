import SwiftUI

extension EnvironmentValues {
    /// Da li je stranica na kojoj je prikaz trenutno na ekranu. Van ekrana figure stoje, da ne troše bateriju.
    @Entry var pageVisible = true
}

/// Animirani crtež vežbe: figura prelazi iz početne u završnu pozu i nazad.
/// Ako je uključeno „Reduce Motion" ili animated = false, stoji u završnoj pozi.
struct FigureView: View {
    let key: String
    var animated = true
    /// Samo nepomičan crtež, za vidžet: on se crta unapred i ne ume da se kreće.
    var still = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageVisible) private var visible

    private static let board = CGSize(width: 200, height: 170)
    private static let period: Double = 2.8

    var body: some View {
        if still, let shapes = FigureData.shapes[key] {
            Canvas { context, size in
                Self.draw(shapes, progress: 0.85, in: &context, size: size)
            }
            .aspectRatio(Self.board.width / Self.board.height, contentMode: .fit)
            .accessibilityHidden(true)
        } else if let shapes = FigureData.shapes[key] {
            let moving = animated && !reduceMotion
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !moving || !visible)) { timeline in
                Canvas { context, size in
                    let progress = moving ? Self.progress(at: timeline.date) : 1
                    Self.draw(shapes, progress: progress, in: &context, size: size)
                }
            }
            .aspectRatio(Self.board.width / Self.board.height, contentMode: .fit)
            .accessibilityHidden(true)
        } else {
            Image(systemName: "dumbbell")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.navIdle)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
        }
    }

    /// Pokret traje 40% ciklusa u jednom smeru, kratko stane na kraju, pa se vraća.
    private static func progress(at date: Date) -> CGFloat {
        let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        let raw: Double
        if phase < 0.4 {
            raw = phase / 0.4
        } else if phase < 0.5 {
            raw = 1
        } else if phase < 0.9 {
            raw = 1 - (phase - 0.5) / 0.4
        } else {
            raw = 0
        }
        return CGFloat(raw * raw * (3 - 2 * raw))
    }

    private static func draw(_ shapes: [FigureShape], progress: CGFloat, in context: inout GraphicsContext, size: CGSize) {
        let scale = min(size.width / board.width, size.height / board.height)
        context.translateBy(
            x: (size.width - board.width * scale) / 2,
            y: (size.height - board.height * scale) / 2
        )
        context.scaleBy(x: scale, y: scale)

        for shape in shapes {
            let v = zip(shape.a, shape.b).map { $0 + ($1 - $0) * progress }
            var path = Path()
            switch shape.kind {
            case .line:
                guard v.count >= 4 else { continue }
                path.move(to: CGPoint(x: v[0], y: v[1]))
                path.addLine(to: CGPoint(x: v[2], y: v[3]))
            case .polyline:
                guard v.count >= 4 else { continue }
                path.move(to: CGPoint(x: v[0], y: v[1]))
                var index = 2
                while index + 1 < v.count {
                    path.addLine(to: CGPoint(x: v[index], y: v[index + 1]))
                    index += 2
                }
            case .circle:
                guard v.count >= 3 else { continue }
                path.addEllipse(in: CGRect(x: v[0] - v[2], y: v[1] - v[2], width: v[2] * 2, height: v[2] * 2))
            case .rect:
                guard v.count >= 4 else { continue }
                path.addRoundedRect(in: CGRect(x: v[0], y: v[1], width: v[2], height: v[3]), cornerSize: CGSize(width: 2, height: 2))
            }

            let look = style(shape.style)
            if let fill = look.fill {
                context.fill(path, with: .color(fill))
            }
            if let stroke = look.stroke {
                context.stroke(
                    path,
                    with: .color(stroke),
                    style: StrokeStyle(lineWidth: look.width, lineCap: .round, lineJoin: .round)
                )
            }
        }
    }

    private static func style(_ code: String) -> (stroke: Color?, width: CGFloat, fill: Color?) {
        switch code {
        case "g": return (Color(hex: 0xCFC9BF), 1.5, nil)
        case "b": return (Theme.ink, 6, nil)
        case "h": return (Theme.ink, 5, Theme.ground)
        case "a": return (Color(hex: 0x5F93AD), 5, nil)
        case "k": return (Theme.muted.opacity(0.6), 6, nil)
        case "p": return (Theme.muted, 4, nil)
        case "t": return (Theme.muted, 2, nil)
        case "P": return (Theme.muted, 3, Color.white)
        case "f": return (nil, 0, Theme.muted)
        default: return (Theme.ink, 3, nil)
        }
    }
}
