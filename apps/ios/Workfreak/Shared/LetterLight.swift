import SwiftUI

/// Slovo W iz znaka i svetlost koja kroz njega prolazi. Uspon i pad: svetlost brzo padne do dna, tamna,
/// pa se sporije popne i na vrhu posvetli. Tako dvaput, jer ni u životu nije sve glatko.
enum Letter {
    /// Razmere znaka: slovo je nacrtano u kvadratu 1024 × 1024, kao ikona.
    static let center = CGPoint(x: 511, y: 531)

    static let path: CGPath = {
        let path = CGMutablePath()
        func move(_ x: Double, _ y: Double) { path.move(to: CGPoint(x: x, y: y)) }
        func line(_ x: Double, _ y: Double) { path.addLine(to: CGPoint(x: x, y: y)) }
        func quad(_ cx: Double, _ cy: Double, _ x: Double, _ y: Double) {
            path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
        }
        func cubic(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ x: Double, _ y: Double) {
            path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: ax, y: ay), control2: CGPoint(x: bx, y: by))
        }
        move(237, 236)
        quad(236, 229, 243, 229)
        line(303, 225)
        quad(313, 224, 316, 236)
        cubic(340, 340, 382, 440, 421, 544)
        cubic(452, 432, 478, 330, 520, 244)
        quad(531, 220, 542, 220)
        quad(551, 220, 553, 232)
        cubic(570, 320, 610, 392, 648, 473)
        cubic(676, 420, 668, 330, 712, 240)
        quad(718, 224, 730, 222)
        line(764, 218)
        quad(787, 217, 785, 230)
        cubic(756, 340, 722, 440, 708, 530)
        cubic(706, 600, 690, 640, 676, 700)
        line(652, 815)
        quad(646, 842, 639, 842)
        quad(631, 843, 624, 828)
        cubic(580, 740, 554, 650, 524, 562)
        quad(519, 550, 514, 562)
        cubic(480, 630, 462, 690, 432, 812)
        quad(424, 842, 412, 842)
        quad(403, 842, 398, 820)
        cubic(356, 620, 290, 420, 237, 236)
        path.closeSubpath()
        return path
    }()

    /// Deo kvadrata u kome je slovo.
    static let bounds = CGRect(x: 211, y: 206, width: 600, height: 650)
}

/// Sličice svetlosti, izračunate unapred. Animaciju posle vrti sam sistem (Core Animation),
/// pa teče glatko i dok se aplikacija u pozadini još podiže.
private struct LightField {
    /// Jedna tačka slova: gde je na slici i koliko pripada svakom od četiri poteza.
    private struct Spot {
        let index: Int
        let row: Int
        /// Mesto na putu kroz slovo, od 0 do 4, i blizina srednjoj liniji tog poteza.
        let strokes: [(place: Double, near: Double)]
    }

    static let fps = 60.0
    private static let steps = 512
    /// Srednja linija slova: dole, gore, dole, gore.
    private static let road = [(276.0, 222.0), (411.0, 835.0), (541.0, 224.0), (639.0, 835.0), (752.0, 222.0)]

    private let width: Int
    private let height: Int
    private let spots: [Spot]
    /// Boja po visini: pri dnu tamna, na vrhu svetla.
    private let tones: [SIMD3<Double>]

    /// - Parameter cell: koliko jedinica slova pokriva jedna tačka sličice. Ivicu slova seče maska, pa sličica može da bude gruba.
    init(cell: Double) {
        width = Int((Letter.bounds.width / cell).rounded(.up))
        height = Int((Letter.bounds.height / cell).rounded(.up))
        let inside = Self.inside(cell: cell, width: width, height: height)
        var spots: [Spot] = []
        for row in 0..<height {
            for column in 0..<width where inside[row * width + column] > 0 {
                let x = Letter.bounds.minX + (Double(column) + 0.5) * cell
                let y = Letter.bounds.minY + (Double(row) + 0.5) * cell
                var strokes = (0..<4).map { index -> (place: Double, near: Double) in
                    let (ax, ay) = Self.road[index]
                    let dx = Self.road[index + 1].0 - ax, dy = Self.road[index + 1].1 - ay
                    let along = clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy))
                    let away = hypot(x - ax - dx * along, y - ay - dy * along)
                    // Blizina polako prelazi sa poteza na potez, pa na prevoju nema reza.
                    return (Double(index) + along, soft(1 - (away - 14) / 150) + 0.0001)
                }
                let top = strokes.map(\.near).max() ?? 1
                strokes = strokes.map { ($0.place, $0.near / top) }.filter { $0.near > 0.01 }
                spots.append(Spot(index: row * width + column, row: row, strokes: strokes))
            }
        }
        self.spots = spots
        let low = SIMD3(190.0, 74, 24), middle = SIMD3(240.0, 137, 74), high = SIMD3(255.0, 230, 204)
        tones = (0..<height).map { row in
            let up = clamp(1 - (Letter.bounds.minY + (Double(row) + 0.5) * cell - 222) / 620)
            return up < 0.5 ? low + (middle - low) * (up * 2) : middle + (high - middle) * (up * 2 - 1)
        }
    }

    /// Tačke koje slovo pokriva, malo šire od njega, da ivica ispod maske ostane puna.
    private static func inside(cell: Double, width: Int, height: Int) -> [UInt8] {
        var cover = [UInt8](repeating: 0, count: width * height)
        cover.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }
            // Prvi red u memoriji je vrh slike.
            context.translateBy(x: 0, y: Double(height))
            context.scaleBy(x: 1 / cell, y: -1 / cell)
            context.translateBy(x: -Letter.bounds.minX, y: -Letter.bounds.minY)
            context.setFillColor(gray: 1, alpha: 1)
            context.setStrokeColor(gray: 1, alpha: 1)
            context.setLineWidth(cell * 4)
            context.addPath(Letter.path)
            context.drawPath(using: .fillStroke)
        }
        return cover
    }

    /// Jedna sličica. `light` za mesto na putu kaže koliko svetli i koliko je već belo.
    func frame(_ light: (Double) -> (strength: Double, white: Double)) -> CGImage? {
        let table = (0...Self.steps).map { light(Double($0) / Double(Self.steps) * 4) }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for spot in spots {
            var dark = 1.0, colored = 1.0
            for stroke in spot.strokes {
                let value = table[Int(stroke.place / 4 * Double(Self.steps) + 0.5)]
                dark *= 1 - stroke.near * value.strength
                colored *= 1 - stroke.near * value.white
            }
            let alpha = 1 - dark
            let tone = tones[spot.row]
            let color = (tone + (SIMD3(repeating: 255) - tone) * (1 - colored)) * alpha
            let at = spot.index * 4
            pixels[at] = UInt8(color.x)
            pixels[at + 1] = UInt8(color.y)
            pixels[at + 2] = UInt8(color.z)
            pixels[at + 3] = UInt8(alpha * 255)
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }

    /// Mesto svetlosti na putu, od 0 do 4: ubrzava dok pada, a usporava dok se penje.
    static func head(_ progress: Double) -> Double {
        let pair = min(progress, 0.999_999) * 2
        let whole = pair.rounded(.down), part = pair - whole
        let fall = 0.38, pull = 0.78
        let falling = part < fall
        let x = falling ? part / fall : (part - fall) / (1 - fall)
        return 2 * whole + (falling ? 0 : 1) + (1 - pull) * x + pull * (falling ? x * x : 1 - (1 - x) * (1 - x))
    }
}

private func clamp(_ value: Double) -> Double { min(1, max(0, value)) }

/// Prelaz bez vidljivog početka i kraja.
private func soft(_ value: Double) -> Double {
    let x = clamp(value)
    return x * x * x * (x * (6 * x - 15) + 10)
}

/// Šta svetlost radi u slovu.
enum LetterMotion: Equatable {
    /// Jednom prođe i ostavi slovo belo. Slovo traje 72% od celog uvoda, ostatak je krug.
    case launch(total: Double)
    /// Kruži dok se čeka: jedna svetlost izađe na vrhu, sledeća krene da pada.
    case waiting

    fileprivate var duration: Double {
        switch self {
        // Beli se do kraja dok se krug zatvara.
        case .launch(let total): total * 0.92
        case .waiting: 2.1
        }
    }

    /// Čekanje se ponavlja i vidi se sitno, pa se računa jednom i u manjoj slici.
    private static let waitingFrames = render(.waiting, cell: 12)

    fileprivate var frames: [CGImage] {
        self == .waiting ? Self.waitingFrames : Self.render(self, cell: 6)
    }

    /// Mirna slika kad je uključeno „Smanji kretanje".
    fileprivate var still: CGImage? {
        switch self {
        case .launch: LightField(cell: 6).frame { _ in (1, 1) }
        case .waiting: LightField(cell: 12).frame { _ in (1, 0) }
        }
    }

    private static func render(_ motion: LetterMotion, cell: Double) -> [CGImage] {
        let field = LightField(cell: cell)
        let count = max(2, Int(motion.duration * LightField.fps))
        return (0..<count).compactMap { index in
            switch motion {
            case .launch:
                let front = 0.42
                // Udeo celog uvoda, pa se kratak i dug uvod razlikuju samo po brzini.
                let time = Double(index) / Double(count - 1) * 0.92
                let head = LightField.head(clamp(time / 0.72)) / 4 * (4 + front)
                let settle = max(0, (time - 0.72) / 0.2)
                return field.frame { place in
                    let past = (head - place) / front
                    return (soft(past), soft((past - 0.8) / 1.3 + settle))
                }
            case .waiting:
                let rise = 0.48, tail = 1.15
                let head = LightField.head(Double(index) / Double(count))
                return field.frame { place in
                    let behind = (head - place + 4).truncatingRemainder(dividingBy: 4)
                    return (behind > 4 - rise ? soft((behind - 4 + rise) / rise) : soft(1 - behind / tail), 0)
                }
            }
        }
    }
}

/// Svetlost u slovu, bez bledog slova ispod nje.
struct LetterLight: UIViewRepresentable {
    let motion: LetterMotion
    /// Javi kad svetlost stvarno krene, a to je tek kad je prvi prizor na ekranu.
    var onStart: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> LetterLightView {
        LetterLightView(motion: motion, still: reduceMotion, onStart: onStart)
    }
    func updateUIView(_ view: LetterLightView, context: Context) {}
}

final class LetterLightView: UIView {
    private let motion: LetterMotion
    private let still: Bool
    private let onStart: () -> Void
    private var started = false
    private let light = CALayer()
    private let outline = CAShapeLayer()

    fileprivate init(motion: LetterMotion, still: Bool, onStart: @escaping () -> Void) {
        self.motion = motion
        self.still = still
        self.onStart = onStart
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        light.magnificationFilter = .linear
        light.mask = outline
        layer.addSublayer(light)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        light.frame = bounds
        outline.frame = light.bounds
        let scale = bounds.width / Letter.bounds.width
        var fit = CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: -Letter.bounds.minX, y: -Letter.bounds.minY)
        outline.path = Letter.path.copy(using: &fit)
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Uvod se odigra jednom, a čekanje krene ponovo kad se oblačić vrati na ekran.
        guard window != nil, !started || motion == .waiting else { return }
        started = true
        if still {
            light.contents = motion.still
            onStart()
            return
        }
        // Tek posle prvog prizora: dok se on slaže, početak pokreta bi se izgubio.
        DispatchQueue.main.async { [weak self] in self?.start() }
    }

    private func start() {
        let frames = motion.frames
        let move = CAKeyframeAnimation(keyPath: "contents")
        move.values = frames
        move.calculationMode = .discrete
        move.duration = motion.duration
        if motion == .waiting {
            move.repeatCount = .infinity
            // Bez ovoga svetlost stane kad se aplikacija vrati iz pozadine.
            move.isRemovedOnCompletion = false
        } else {
            light.contents = frames.last
        }
        light.add(move, forKey: "light")
        onStart()
    }
}

/// Znak dok se čeka odgovor: bledo slovo kroz koje prolazi svetlost.
struct WaitingLetter: View {
    var width: CGFloat = 26

    var body: some View {
        ZStack {
            LetterShape().fill(Color.white.opacity(0.18))
            LetterLight(motion: .waiting)
        }
        .frame(width: width, height: width * Letter.bounds.height / Letter.bounds.width)
        .accessibilityHidden(true)
    }
}

/// Slovo W razvučeno na okvir u kome stoji.
struct LetterShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = rect.width / Letter.bounds.width
        return Path(Letter.path).applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: -Letter.bounds.minX, y: -Letter.bounds.minY)
        )
    }
}
