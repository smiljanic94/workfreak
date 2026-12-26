import SwiftUI

/// Uvodni ekran: znak na tamnoplavoj dok se aplikacija priprema.
/// Znak stoji tačno gde i na sistemskom ekranu pokretanja, pa prelaz sa njega nema skok.
struct SplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var ring = false
    @State private var breathe = false

    var body: some View {
        ZStack {
            Theme.ink
            // Prsten se širi iz znaka i nestaje, a znak blago diše: vidi se da aplikacija radi.
            Circle()
                .stroke(Color.white.opacity(0.55), lineWidth: 2)
                .frame(width: 92, height: 92)
                .scaleEffect(ring ? 1.8 : 1)
                .opacity(reduceMotion ? 0 : (ring ? 0 : 0.7))
            Image("WorkfreakMark")
                .resizable()
                .frame(width: 96, height: 96)
                .scaleEffect(breathe ? 1.05 : 1)
            VStack(spacing: 6) {
                Text("Workfreak")
                    .font(.system(size: 30, weight: .heavy))
                    .tracking(-0.6)
                    .foregroundStyle(Color.white)
                Text(L("Radi na sebi."))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.suggestionMuted)
                LoadingDots()
                    .padding(.top, 18)
            }
            .offset(y: 116 + (shown || reduceMotion ? 0 : 8))
            .opacity(shown ? 1 : 0)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeOut(duration: 0.45).delay(0.1)) { shown = true }
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.3).repeatForever(autoreverses: false)) { ring = true }
            withAnimation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true)) { breathe = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Workfreak se učitava"))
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
