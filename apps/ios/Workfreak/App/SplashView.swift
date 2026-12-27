import SwiftUI

/// Uvodni ekran: svetlost padne i popne se kroz slovo W dvaput, a tek posle poslednjeg uspona zatvori krug.
/// Bledo slovo stoji tačno gde i na sistemskom ekranu pokretanja, pa prelaz sa njega nema skok.
struct SplashView: View {
    /// Koliko traje otkrivanje stranice ispod.
    static let exit = 0.35

    /// Koliko uvodni ekran stoji od kad svetlost krene. Prvi put ceo pokret, da se vidi i pročita ime, a posle isto to samo brže.
    private var hold: Double { named ? 1.5 : 0.6 }

    /// Ime i slogan se vide samo pri prvom pokretanju: pola sekunde nije dovoljno da se pročitaju svaki put.
    let named: Bool
    /// Uvod se sklanja: krug se raširi i nestane, a stranica se pojavi ispod njega.
    let leaving: Bool
    /// Krug je zatvoren i uvod može da se skloni.
    let onPlayed: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    /// Tačaka po jedinici slova. Slika `LaunchMark` je u istoj razmeri.
    private static let scale = LightRingView.radius / 480

    var body: some View {
        let moving = leaving && !reduceMotion
        ZStack {
            Theme.ink
                .opacity(leaving ? 0 : 1)
            if !reduceMotion {
                LightRing(total: hold)
                    .frame(width: 160, height: 160)
                    .scaleEffect(moving ? 1.35 : 1)
                    .modifier(Fade(out: leaving))
            }
            ZStack {
                Image("LaunchMark")
                LetterLight(motion: .launch(total: hold)) {
                    Task {
                        try? await Task.sleep(for: .seconds(hold))
                        onPlayed()
                    }
                }
                    .frame(width: Letter.bounds.width * Self.scale, height: Letter.bounds.height * Self.scale)
            }
            .scaleEffect(moving ? 1.08 : 1)
            .modifier(Fade(out: leaving))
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

/// Tanak krug koji svetlost iscrta kad izađe iz slova: kreće iznad poslednjeg uspona i ide ulevo preko vrha.
/// Crta ga sam sistem (Core Animation), pa teče glatko i dok se aplikacija u pozadini još podiže.
private struct LightRing: UIViewRepresentable {
    /// Trajanje celog uvoda. Krug uzima poslednju trećinu.
    let total: Double

    func makeUIView(context: Context) -> LightRingView { LightRingView(total: total) }
    func updateUIView(_ view: LightRingView, context: Context) {}
}

private final class LightRingView: UIView {
    static let radius: CGFloat = 68
    /// Ugao na kome poslednji uspon izlazi iz slova.
    private static let start = -58 * CGFloat.pi / 180

    private let total: Double
    private var started = false
    private let track = CAShapeLayer()
    /// Svetlost se okreće sa vrhom, a vidi se samo na delu kruga koji je već iscrtan.
    private let lit = CALayer()
    private let light = CAGradientLayer()
    private let drawn = CAShapeLayer()
    /// Ceo krug, koji se pojavi na kraju i popuni mekani vrh svetlosti.
    private let whole = CAShapeLayer()

    init(total: Double) {
        self.total = total
        super.init(frame: .zero)
        isUserInteractionEnabled = false

        let accent = UIColor(Theme.accent).cgColor
        let peach = UIColor(Theme.peach)
        track.strokeColor = UIColor.white.withAlphaComponent(0.1).cgColor
        track.lineWidth = 1.3

        // Od vrha svetlosti unazad: prvo se pojavi, pa iz breskve pređe u narandžastu.
        light.type = .conic
        light.colors = [peach.withAlphaComponent(0).cgColor, peach.cgColor, accent, accent]
        light.locations = [0, 0.12, 0.24, 1]
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 0.5 + 0.5 * cos(Self.start), y: 0.5 + 0.5 * sin(Self.start))

        drawn.strokeColor = UIColor.white.cgColor
        whole.strokeColor = accent
        for item in [drawn, whole] { item.lineWidth = 2.8 }
        for item in [track, drawn, whole] { item.fillColor = nil }
        lit.addSublayer(light)
        lit.mask = drawn

        for item in [track, lit, whole] { layer.addSublayer(item) }
        // Dok svetlost ne krene, vidi se samo bledo slovo.
        for item in [track, whole] { item.opacity = 0 }
        drawn.strokeEnd = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let circle = UIBezierPath(
            arcCenter: CGPoint(x: bounds.midX, y: bounds.midY), radius: Self.radius,
            startAngle: Self.start, endAngle: Self.start - 2 * .pi, clockwise: false
        ).cgPath
        for item in [track, lit, light, drawn, whole] { item.frame = bounds }
        for item in [track, drawn, whole] { item.path = circle }
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, !started else { return }
        started = true
        // Zajedno sa svetlošću u slovu, posle prvog prizora.
        DispatchQueue.main.async { [weak self] in self?.start() }
    }

    private func start() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for item in [track, whole] { item.opacity = 1 }
        drawn.strokeEnd = 1
        CATransaction.commit()
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        let sweep = CAMediaTimingFunction(controlPoints: 0.42, 0, 0.35, 1)
        /// Početak i kraj su udeo celog uvoda.
        func run(_ target: CALayer, _ path: String, from: Double, to: Double, start: Double, end: Double, curve: CAMediaTimingFunction) {
            let move = CABasicAnimation(keyPath: path)
            move.fromValue = from
            move.toValue = to
            move.beginTime = now + start * total
            move.duration = (end - start) * total
            move.timingFunction = curve
            // Do početka stoji prva vrednost.
            move.fillMode = .backwards
            target.add(move, forKey: path)
        }
        run(track, "opacity", from: 0, to: 1, start: 0, end: 0.2, curve: CAMediaTimingFunction(name: .easeOut))
        run(drawn, "strokeEnd", from: 0, to: 1, start: 0.65, end: 1, curve: sweep)
        run(light, "transform.rotation.z", from: 0, to: -2 * .pi, start: 0.65, end: 1, curve: sweep)
        run(whole, "opacity", from: 0, to: 1, start: 0.88, end: 1, curve: CAMediaTimingFunction(name: .easeInEaseOut))
    }
}
