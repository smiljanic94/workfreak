import SwiftUI
import UserNotifications

/// Prvo pokretanje u četiri koraka, kao na platnu: ti, cilj, dozvole, asistent.
struct OnboardingView: View {
    let health: HealthStore
    let calendar: CalendarStore
    var onDone: () -> Void

    @AppStorage("reminders.on") private var remindersOn = false

    @Environment(\.scenePhase) private var scenePhase

    @State private var step = 0
    @State private var healthAsked = false
    @State private var remindersDenied = false
    /// Dozvola za koju je sistemski upit upravo otvoren.
    @State private var asking: String?

    private var titles: [String] {
        [L("O tebi"), L("Tvoj cilj"), L("Šta mi treba i zašto"), L("Asistent")]
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Korak \(step + 1) od 4"))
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

                    if step == 0 {
                        // Jezik je unapred onaj sa telefona; ovde se menja pre svega ostalog.
                        LanguageMenu {
                            HStack(spacing: 8) {
                                Image(systemName: "globe")
                                    .font(.system(size: 15, weight: .semibold))
                                Text(AppLanguage.shared.current.nativeName)
                                    .font(.system(size: 15, weight: .heavy))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Theme.navIdle)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(Capsule().fill(Theme.card).shadow(color: Theme.shadow, radius: 10, y: 5))
                            .contentShape(Capsule())
                        }
                    }

                    stepContent
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .id(step)
            .transition(.opacity)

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
            .accessibilityLabel(L("Nazad"))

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
            .accessibilityLabel(step < 3 ? L("Dalje") : L("Završi"))
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Theme.ground)
    }

    private func finish() {
        // Težina iz prvog koraka je korisnikov unos: važi dok Health ne dobije novije merenje.
        WeightSync.markManual()
        Plan.keep()
        Plan.refresh()
        Haptics.success()
        onDone()
    }

    // MARK: Korak 3: dozvole

    /// Stanje jedne dozvole. Menja se samo sadržaj dugmeta, na mestu: kartica je uvek iste veličine.
    private enum Access: Equatable {
        case ask, asking, on, denied, unavailable
    }

    private var healthAccess: Access {
        if asking == "health" { return .asking }
        if health.status == .unavailable { return .unavailable }
        return healthAsked ? .on : .ask
    }

    private var calendarAccess: Access {
        if asking == "calendar" { return .asking }
        switch calendar.status {
        case .ready: return .on
        case .denied: return .denied
        case .unknown: return .ask
        }
    }

    private var remindersAccess: Access {
        if asking == "reminders" { return .asking }
        if remindersOn { return .on }
        return remindersDenied ? .denied : .ask
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Ništa nije obavezno: bez dozvole taj deo unosiš ručno. Predomisliš se kad hoćeš."))
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            // Šta gde teče: podaci sa telefona ulaze u aplikaciju. Kvačica stigne kad je dozvola data.
            HStack(spacing: 10) {
                flowIcon("heart.fill", Theme.peach).overlay(alignment: .bottomTrailing) { flowCheck(healthAccess == .on) }
                flowIcon("calendar", Theme.sky).overlay(alignment: .bottomTrailing) { flowCheck(calendarAccess == .on) }
                flowIcon("bell.fill", Theme.butter).overlay(alignment: .bottomTrailing) { flowCheck(remindersAccess == .on) }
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

            permission("heart.fill", Theme.peach, "Apple Health", L("Koraci, potrošnja, težina, san i puls stižu sami, bez kucanja. iPhone samo čita, a sat upisuje trening."), onLabel: L("Gotovo"), access: healthAccess) {
                asking = "health"
                await health.load()
                asking = nil
                if case .failed = health.status { return }
                guard health.status != .unavailable else { return }
                healthAsked = true
                Haptics.success()
            }
            permission("calendar", Theme.sky, L("Kalendar"), L("Da vidiš sastanke i slobodne termine. Asistent dobija samo kad si zauzet, bez naziva."), onLabel: L("Uključeno"), access: calendarAccess) {
                asking = "calendar"
                await calendar.load(askIfNeeded: true)
                asking = nil
                if calendar.status == .ready { Haptics.success() }
            }
            permission("bell.fill", Theme.butter, L("Obaveštenja"), L("Samo kad imaju razlog: neupisan obrok, propušten trening, ekrani u 23:00. Posle toga je tišina."), onLabel: L("Uključeno"), access: remindersAccess) {
                asking = "reminders"
                let granted = await Reminders.enable()
                asking = nil
                remindersOn = granted
                remindersDenied = !granted
                if granted { Haptics.success() }
            }

            // Ove dve se ne traže sada, pa nemaju dugme: jedan miran red umesto dve kartice.
            HStack(spacing: 12) {
                HStack(spacing: -12) {
                    laterIcon("mic.fill")
                    laterIcon("camera.fill")
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Mikrofon i kamera"))
                        .font(.system(size: 15, weight: .heavy))
                    Text(L("Pitam tek kad prvi put zatreba: za glas i za sliku tanjira."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.card.opacity(0.55)))
            .accessibilityElement(children: .combine)
        }
        .task { await refreshAccess() }
        .onChange(of: scenePhase) { _, phase in
            // Povratak iz Podešavanja: stanje se osveži na mestu.
            if phase == .active { Task { await refreshAccess() } }
        }
    }

    /// Čita ono što telefon već zna, bez ijednog upita.
    private func refreshAccess() async {
        guard asking == nil else { return }
        await calendar.load(askIfNeeded: false)
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        remindersDenied = settings.authorizationStatus == .denied
    }

    private func flowIcon(_ symbol: String, _ tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .frame(width: 44, height: 44)
            .background(Circle().fill(tint))
    }

    /// Kvačica uz ikonu u toku podataka. Uvek je tu, pa pojavljivanje ništa ne pomera.
    private func flowCheck(_ on: Bool) -> some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(Theme.ink)
            .background(Circle().fill(Theme.ground).padding(1))
            .offset(x: 4, y: 4)
            .scaleEffect(on ? 1 : 0.4)
            .opacity(on ? 1 : 0)
            .animation(.snappy(duration: 0.3), value: on)
    }

    private func laterIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .frame(width: 40, height: 40)
            .background(Circle().fill(Theme.ground))
            .overlay(Circle().stroke(Theme.card, lineWidth: 2))
    }

    /// Cela kartica je dugme. Gore ikona, ime i stanje, ispod objašnjenje preko cele širine,
    /// pa se tekst ne prelama drugačije kad se stanje promeni.
    private func permission(
        _ symbol: String,
        _ tint: Color,
        _ title: String,
        _ why: String,
        onLabel: String,
        access: Access,
        action: @escaping () async -> Void
    ) -> some View {
        Button {
            switch access {
            case .ask:
                Haptics.tap()
                Task { await action() }
            case .denied:
                // Telefon ne pita drugi put: dozvola se uključuje u Podešavanjima.
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            case .asking, .on, .unavailable:
                break
            }
        } label: {
            settingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        flowIcon(symbol, tint)
                        Text(title)
                            .font(.system(size: 17, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 8)
                        accessPill(access, onLabel: onLabel)
                    }
                    Text(why)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(CardPressStyle())
        .allowsHitTesting(access == .ask || access == .denied)
    }

    private func accessText(_ access: Access, onLabel: String) -> String {
        switch access {
        case .ask, .asking: L("Dozvoli")
        case .on: onLabel
        case .denied: L("Podešavanja")
        case .unavailable: L("Nedostupno")
        }
    }

    /// Stanje dozvole u polju stalne veličine: stari natpis izbledi, novi se pojavi na istom mestu.
    private func accessPill(_ access: Access, onLabel: String) -> some View {
        let waiting = access == .ask || access == .asking
        let fill: Color = waiting ? Theme.ink : (access == .on ? Theme.sage : Theme.ground)
        let ink: Color = waiting ? Theme.ground : (access == .unavailable ? Theme.muted : Theme.ink)
        let text = accessText(access, onLabel: onLabel)
        return ZStack {
            Capsule().fill(fill)
            HStack(spacing: 5) {
                if access == .on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                }
                Text(text)
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 10)
            .opacity(access == .asking ? 0.5 : 1)
            .id(text)
            .transition(.opacity)
        }
        .frame(width: 116, height: 40)
        .animation(.snappy(duration: 0.25), value: access)
    }

    // MARK: Korak 4: asistent

    private var assistantStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Asistent piše predloge i razume glas i slike. Radi preko firme Anthropic ili OpenAI, kako izabereš."))
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)

            // Mali prikaz: kažeš šta si jeo, asistent upiše.
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                    Text(L("Piletina, pirinač i salata · 620 kcal"))
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(Capsule().fill(Theme.sage))
                HStack(spacing: 10) {
                    ListeningBars()
                    Text(L("Slušam"))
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
                    settingsLabel(L("Asistentu ide"))
                    Text(L("Težina, kalorije, san, koraci i puls kao brojevi. Obroci i treninzi. Slobodni i zauzeti termini. Slika tanjira bez lokacije. Poruke i beleške iz razgovora. Navike koje pratiš."))
                        .font(.system(size: 14))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            settingsCard {
                VStack(alignment: .leading, spacing: 4) {
                    settingsLabel(L("Asistentu ne ide"))
                    Text(L("Ime, mejl, datum rođenja. Nazivi sastanaka i učesnici. Lokacija. Sirovi podaci iz Apple Healtha."))
                        .font(.system(size: 14))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            AssistantConnectionPanel()

            settingsCard {
                VStack(alignment: .leading, spacing: 4) {
                    settingsLabel(L("Ton: realan i čvrst"))
                    Text(L("Kratko, činjenica pa naredba."))
                        .font(.system(size: 14))
                }
            }

            Button {
                finish()
            } label: {
                Text(L("Nastavi bez asistenta, sa ručnim unosom"))
                    .font(.system(size: 14, weight: .semibold))
                    .underline()
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Kartica koja je cela dugme: pod prstom se malo smanji, a isključena ne bledi.
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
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
