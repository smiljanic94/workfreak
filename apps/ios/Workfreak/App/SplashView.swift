import SwiftUI

/// Uvodni ekran: znak na tamnoplavoj, a oko njega svetlost jednom opiše krug.
/// Znak stoji tačno gde i na sistemskom ekranu pokretanja, pa prelaz sa njega nema skok.
struct SplashView: View {
    /// Koliko uvodni ekran stoji. Krug se za to vreme zatvori.
    static let hold: Duration = .milliseconds(500)
    /// Koliko traje otkrivanje stranice ispod.
    static let exit = 0.35

    /// Ime i slogan se vide samo pri prvom pokretanju: pola sekunde nije dovoljno da se pročitaju svaki put.
    let named: Bool
    /// Uvod se sklanja: krug se raširi i nestane, a stranica se pojavi ispod njega.
    let leaving: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let moving = leaving && !reduceMotion
        ZStack {
            Theme.ink
                .opacity(leaving ? 0 : 1)
            if !reduceMotion {
                LightRing()
                    .frame(width: 280, height: 280)
                    .scaleEffect(moving ? 1.35 : 1)
                    .modifier(Fade(out: leaving))
            }
            Image("WorkfreakMark")
                .resizable()
                .frame(width: 96, height: 96)
                .scaleEffect(moving ? 1.08 : 1)
                .modifier(Fade(out: leaving))
                // Slika ima svoj tamni krug; ovako od nje ostaje samo belo slovo, i dok se uvod sklanja.
                .blendMode(.lighten)
            if named {
                VStack(spacing: 6) {
                    Text("Workfreak")
                        .font(.system(size: 30, weight: .heavy))
                        .tracking(-0.6)
                        .foregroundStyle(Color.white)
                    Text(L("Radi na sebi."))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.suggestionMuted)
                }
                .offset(y: 138)
                .opacity(shown ? 1 : 0)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeOut(duration: 0.25)) { shown = true }
        }
        // Stranica ispod prima dodir čim uvod krene da se sklanja.
        .allowsHitTesting(!leaving)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Workfreak se učitava"))
    }
}

/// Znak i krug nestaju pre pozadine, da ne stoje preko sadržaja stranice.
private struct Fade: ViewModifier {
    let out: Bool

    func body(content: Content) -> some View {
        content
            .opacity(out ? 0 : 1)
            .animation(.easeOut(duration: SplashView.exit * 0.55), value: out)
    }
}

/// Tanak krug koji svetlost jednom iscrta oko znaka, sa toplim vrhom i repom koji bledi.
/// Crta ga sam sistem (Core Animation), pa teče glatko i dok se aplikacija u pozadini još podiže.
private struct LightRing: UIViewRepresentable {
    func makeUIView(context: Context) -> LightRingView { LightRingView() }
    func updateUIView(_ view: LightRingView, context: Context) {}
}

private final class LightRingView: UIView {
    private static let radius: CGFloat = 68
    private static let sweep: CFTimeInterval = 0.46

    private let glow = CAGradientLayer()
    private let track = CAShapeLayer()
    /// Svetlost se okreće sa vrhom, a vidi se samo na delu kruga koji je već iscrtan.
    private let lit = CALayer()
    private let light = CAGradientLayer()
    private let drawn = CAShapeLayer()
    /// Nosi vrh svetlosti i okreće se oko sredine.
    private let arm = CALayer()
    private let head = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false

        let accent = UIColor(Theme.accent)
        glow.type = .radial
        // Oreol počinje tek izvan znaka, da slovo ostane na čistoj podlozi.
        let clear = UIColor(Theme.darkTile).withAlphaComponent(0).cgColor
        glow.colors = [clear, clear, UIColor(Theme.darkTile).cgColor, clear]
        glow.locations = [0, 0.34, 0.5, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)

        track.fillColor = nil
        track.strokeColor = UIColor.white.withAlphaComponent(0.1).cgColor
        track.lineWidth = 1

        light.type = .conic
        light.colors = [
            UIColor.white.withAlphaComponent(0).cgColor,
            UIColor.white.withAlphaComponent(0.6).cgColor,
            accent.cgColor,
        ]
        light.locations = [0, 0.6, 1]
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 0.5, y: 0)

        drawn.fillColor = nil
        drawn.strokeColor = UIColor.white.cgColor
        drawn.lineWidth = 2.5
        lit.addSublayer(light)
        lit.mask = drawn

        head.bounds = CGRect(x: 0, y: 0, width: 5, height: 5)
        head.cornerRadius = 2.5
        head.backgroundColor = UIColor(Theme.peach).cgColor
        head.shadowColor = accent.cgColor
        head.shadowOpacity = 1
        head.shadowRadius = 7
        head.shadowOffset = .zero
        arm.addSublayer(head)

        for item in [glow, track, lit, arm] { layer.addSublayer(item) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        // Od vrha, u smeru kazaljke.
        let circle = UIBezierPath(arcCenter: center, radius: Self.radius, startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true).cgPath
        for item in [glow, track, lit, light, drawn, arm] { item.frame = bounds }
        track.path = circle
        drawn.path = circle
        head.position = CGPoint(x: center.x, y: center.y - Self.radius)
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        let curve = CAMediaTimingFunction(controlPoints: 0.45, 0, 0.2, 1)
        func run(_ target: CALayer, _ path: String, from: Double, to: Double) {
            let move = CABasicAnimation(keyPath: path)
            move.fromValue = from
            move.toValue = to
            move.duration = Self.sweep
            move.timingFunction = curve
            target.add(move, forKey: path)
        }
        run(drawn, "strokeEnd", from: 0, to: 1)
        run(light, "transform.rotation.z", from: 0, to: 2 * .pi)
        run(arm, "transform.rotation.z", from: 0, to: 2 * .pi)
        run(glow, "opacity", from: 0, to: 1)
        run(track, "opacity", from: 0, to: 1)
    }
}

/// Tri tačke koje redom zasvetle dok traje učitavanje.
struct LoadingDots: View {
    var color = Theme.accent
    var size: CGFloat = 7
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(color)
                        .frame(width: size, height: size)
                        .opacity(reduceMotion ? 0.7 : 0.3 + 0.7 * max(0, sin(time * 4 - Double(index) * 0.9)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
