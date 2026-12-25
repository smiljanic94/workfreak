import SwiftUI

/// Prvo pokretanje u četiri koraka, kao na platnu: ti, cilj, dozvole, asistent.
struct OnboardingView: View {
    let health: HealthStore
    let calendar: CalendarStore
    var onDone: () -> Void

    @AppStorage("reminders.on") private var remindersOn = false

    @State private var step = 0
    @State private var healthAsked = false

    private let titles = ["O tebi", "Tvoj cilj", "Šta mi treba i zašto", "Asistent"]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Korak \(step + 1) od 4")
                                .font(.system(size: 11, weight: .bold))
                                .tracking(0.8)
                                .textCase(.uppercase)
                                .foregroundStyle(Theme.muted)
                            Text(titles[step])
                                .font(.system(size: 30, weight: .heavy))
                                .tracking(-0.5)
                                .accessibilityAddTraits(.isHeader)
                        }
                        Spacer(minLength: 0)
                        HStack(spacing: 6) {
                            if step == 0 {
                                Text("Workfreak")
                                    .font(.system(size: 13, weight: .heavy))
                            }
                            Image("WorkfreakMark")
                                .resizable()
                                .frame(width: 24, height: 24)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Workfreak")
                    }
                    .padding(.top, 10)

                    stepContent
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            footer
        }
        .background(Theme.ground.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case 0: ProfileFields()
        case 1: GoalFields()
        case 2: permissions
        default: assistantStep
        }
    }

    // MARK: Dno: nazad, tačkice, narandžasto dugme desno

    private var footer: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { step = max(0, step - 1) }
            } label: {
                Image(systemName: "arrow.left")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Theme.card))
            }
            .buttonStyle(.plain)
            .opacity(step == 0 ? 0 : 1)
            .disabled(step == 0)
            .accessibilityLabel("Nazad")

            Spacer(minLength: 0)
            HStack(spacing: 7) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule()
                        .fill(index == step ? Theme.ink : Theme.navIdle.opacity(0.45))
                        .frame(width: index == step ? 22 : 8, height: 8)
                }
            }
            .accessibilityHidden(true)
            Spacer(minLength: 0)

            Button {
                if step < 3 {
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.25)) { step += 1 }
                } else {
                    finish()
                }
            } label: {
                Image(systemName: step < 3 ? "arrow.right" : "checkmark")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 60, height: 60)
                    .background(Circle().fill(Theme.accent))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step < 3 ? "Dalje" : "Završi")
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Theme.ground)
    }

    private func finish() {
        // Težina iz prvog koraka je korisnikov unos: važi dok Health ne dobije novije merenje.
        WeightSync.markManual()
        Plan.refresh()
        Haptics.success()
        onDone()
    }

    // MARK: Korak 3: dozvole

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Uz svaku piše zašto. Bez dozvole taj deo unosiš ručno, a povući je možeš kad hoćeš.")
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)

            // Šta gde teče: podaci sa telefona ulaze u aplikaciju.
            HStack(spacing: 10) {
                flowIcon("heart.fill", Theme.peach)
                flowIcon("calendar", Theme.sky)
                flowIcon("bell.fill", Theme.butter)
                Image(systemName: "arrow.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.navIdle)
                Image(systemName: "house.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.ground)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Theme.ink))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .accessibilityHidden(true)

            permission("heart.fill", Theme.peach, "Apple Health", "Koraci, potrošnja, težina, san i puls stižu sami, bez kucanja. Aplikacija ih samo čita.", done: healthAsked) {
                await health.load()
                healthAsked = true
            }
            permission("calendar", Theme.sky, "Kalendar", "Da vidiš sastanke i slobodne termine. Asistent dobija samo kad si zauzet, bez naziva.", done: calendar.status != .unknown) {
                await calendar.load(askIfNeeded: true)
            }
            permission("bell.fill", Theme.butter, "Obaveštenja", "Tri dnevno: jutarnji plan, unos hrane i gašenje ekrana u 23:00. Posle 23:00 je tišina.", done: remindersOn) {
                remindersOn = await Reminders.enable()
            }
            later("mic.fill", "Mikrofon i govor", "Da asistentu govoriš umesto da kucaš.")
            later("camera.fill", "Kamera", "Da slikaš tanjir za procenu kalorija.")
        }
    }

    private func flowIcon(_ symbol: String, _ tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .frame(width: 44, height: 44)
            .background(Circle().fill(tint))
    }

    private func permission(
        _ symbol: String,
        _ tint: Color,
        _ title: String,
        _ why: String,
        done: Bool,
        action: @escaping () async -> Void
    ) -> some View {
        settingsCard {
            HStack(alignment: .top, spacing: 12) {
                flowIcon(symbol, tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 17, weight: .heavy))
                    Text(why)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .accessibilityLabel("Urađeno")
                } else {
                    Button {
                        Task { await action() }
                    } label: {
                        Text("Dozvoli")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.ground)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(Theme.ink))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dozvoli: \(title)")
                }
            }
        }
    }

    private func later(_ symbol: String, _ title: String, _ why: String) -> some View {
        settingsCard {
            HStack(alignment: .top, spacing: 12) {
                flowIcon(symbol, Theme.ground)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 17, weight: .heavy))
                    Text(why)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("pitam kad prvi put zatreba")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.peachInk)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Korak 4: asistent

    private var assistantStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Asistent piše predloge i razume glas i slike. Radi preko Claudea.")
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)

            // Mali prikaz: kažeš šta si jeo, asistent upiše.
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                    Text("Burek sa sirom i jogurt · 720 kcal")
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(Capsule().fill(Theme.sage))
                HStack(spacing: 10) {
                    ListeningBars()
                    Text("Slušam")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "mic.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.accent))
                }
            }
            .foregroundStyle(Theme.ground)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.ink))
            .accessibilityHidden(true)

            settingsCard {
                VStack(alignment: .leading, spacing: 4) {
                    settingsLabel("Claudeu ide")
                    Text("Težina, kalorije, san, koraci i puls kao brojevi. Obroci i treninzi. Slobodni i zauzeti termini. Slika tanjira bez lokacije.")
                        .font(.system(size: 14))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            settingsCard {
                VStack(alignment: .leading, spacing: 4) {
                    settingsLabel("Claudeu ne ide")
                    Text("Ime, mejl, datum rođenja. Nazivi sastanaka i učesnici. Lokacija. Sirovi podaci iz Apple Healtha.")
                        .font(.system(size: 14))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            AssistantConnectionPanel()

            settingsCard {
                VStack(alignment: .leading, spacing: 4) {
                    settingsLabel("Ton: realan i čvrst")
                    Text("Kratko, činjenica pa naredba.")
                        .font(.system(size: 14))
                }
            }

            Button {
                finish()
            } label: {
                Text("Nastavi bez asistenta, sa ručnim unosom")
                    .font(.system(size: 14, weight: .semibold))
                    .underline()
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Lenjir koji se prevlači: vrednost stoji pod narandžastom crtom, korak je pola jedinice.
struct RulerPicker: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String
    let unit: String
    var onDragging: (Bool) -> Void

    @State private var dragStart: Double?
    private let pointsPerUnit: CGFloat = 12

    private func clamp(_ candidate: Double) -> Double {
        min(range.upperBound, max(range.lowerBound, candidate))
    }

    var body: some View {
        HStack(spacing: 10) {
            side("minus") { value = clamp(value - 0.5) }

            Canvas { context, size in
                let middle = size.width / 2
                let reach = Double(middle / pointsPerUnit) + 1
                let first = Int((value - reach).rounded(.down))
                let last = Int((value + reach).rounded(.up))
                for mark in first...last {
                    let position = Double(mark)
                    if position < range.lowerBound || position > range.upperBound { continue }
                    let x = middle + CGFloat(position - value) * pointsPerUnit
                    let major = mark % 5 == 0
                    var tick = Path()
                    tick.move(to: CGPoint(x: x, y: major ? 8 : 16))
                    tick.addLine(to: CGPoint(x: x, y: 32))
                    context.stroke(
                        tick,
                        with: .color(major ? Theme.ink : Theme.navIdle),
                        style: StrokeStyle(lineWidth: major ? 2 : 1.5, lineCap: .round)
                    )
                    if major {
                        context.draw(
                            Text("\(mark)").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted),
                            at: CGPoint(x: x, y: 44)
                        )
                    }
                }
                var needle = Path()
                needle.move(to: CGPoint(x: middle, y: 2))
                needle.addLine(to: CGPoint(x: middle, y: 34))
                context.stroke(needle, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
            .frame(height: 54)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.ground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { gesture in
                        if dragStart == nil {
                            dragStart = value
                            onDragging(true)
                        }
                        let raw = (dragStart ?? value) - Double(gesture.translation.width / pointsPerUnit)
                        value = clamp((raw * 2).rounded() / 2)
                    }
                    .onEnded { _ in
                        dragStart = nil
                        onDragging(false)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(Fmt.number(value, digits: 1) + " " + unit)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: value = clamp(value + 0.5)
                case .decrement: value = clamp(value - 0.5)
                @unknown default: break
                }
            }

            side("plus") { value = clamp(value + 0.5) }
        }
        .sensoryFeedback(.selection, trigger: value)
    }

    private func side(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .frame(width: 46, height: 46)
                .background(Circle().fill(Theme.ground))
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }
}

/// Stubići koji se pomeraju dok asistent sluša.
struct ListeningBars: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: 4, height: CGFloat(8 + 12 * abs(sin(time * 3 + Double(index) * 0.8))))
                }
            }
            .frame(height: 22)
        }
    }
}
