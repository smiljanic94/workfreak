import SwiftUI

// Delovi koje dele prvo pokretanje i Nalog: isti izgled i ista polja na oba mesta.

@MainActor
func settingsCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    content()
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
}

@MainActor
func settingsLabel(_ text: String) -> some View {
    Text(text)
        .font(.app(.label))
        .foregroundStyle(Theme.muted)
}

@MainActor
func settingsRoundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: symbol)
            .font(.symbol(16, .bold))
            .frame(width: 46, height: 46)
            .background(Circle().fill(Theme.ground))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
}

/// Jedan od nekoliko izbora u redu: izabran je taman.
@MainActor
func settingsChoice(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title)
            .font(.app(.value))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(on ? Theme.ground : Theme.ink)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Capsule().fill(on ? Theme.ink : Theme.ground))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(on ? .isSelected : [])
}

/// O tebi: težina na vagi sa lenjirom, visina, pol i BMI. Svaka promena odmah preračunava plan.
struct ProfileFields: View {
    @AppStorage("profile.weight") private var weight = Plan.Defaults.weight
    @AppStorage("profile.height") private var height = Plan.Defaults.height
    @AppStorage("profile.sex") private var sex = ""
    @AppStorage("profile.birthYear") private var birthYear = 0
    @AppStorage(Lifts.Level.key) private var lifting = ""
    @AppStorage("profile.target") private var target = Plan.Defaults.target
    @State private var pressing = false
    /// Težina je promenjena dok je prst još na lenjiru.
    @State private var moved = false

    private var bmi: Double {
        let meters = Double(height) / 100
        return meters > 0 ? weight / (meters * meters) : 0
    }

    var body: some View {
        about
            .onChange(of: weight) { _, newWeight in
                // Promenu koju je donelo merenje iz Health-a ne računamo kao korisnikov unos i ne diramo plan.
                if WeightSync.adopted == newWeight {
                    WeightSync.adopted = nil
                    return
                }
                // Dok prst vuče lenjir, brojevi samo prolaze; važi tek onaj na kom stane.
                if pressing { moved = true } else { settle() }
            }
            .onChange(of: pressing) { _, now in
                if !now, moved { settle() }
            }
            .onChange(of: height) { _, _ in Plan.refresh() }
            .onChange(of: sex) { _, _ in Plan.refresh() }
            .onChange(of: birthYear) { _, _ in Plan.refresh() }
            .onDisappear {
                if moved { settle() }
            }
    }

    private func settle() {
        moved = false
        // Cilj mora da bude ispod težine, osim kad je do nje dovelo mršavljenje: tada je cilj dostignut i ne pomera se.
        // Ko čuva težinu, čuva onu sa kojom je počeo; nju usklađuje `PlanProgress.markStart`.
        if !Plan.maintains, target > weight - 0.5, !PlanProgress.isProgress(weight) {
            target = max(40, weight - 0.5)
        }
        WeightSync.markManual()
        Plan.refresh()
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: Space.cards) {
            settingsCard {
                VStack(spacing: 14) {
                    settingsLabel(L("Težina sada"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // Vaga: broj na njoj je ono što se podešava lenjirom ispod.
                    VStack(spacing: 10) {
                        // Ekran vage je uvek iste širine: mesto je odmereno po najširem broju,
                        // a decimala se uvek piše, pa se cifre pri prevlačenju ne pomeraju.
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(Fmt.number(888.8, digits: 1))
                                .font(.app(.big))
                                .monospacedDigit()
                                .lineLimit(1)
                                .hidden()
                                .overlay(alignment: .trailing) {
                                    Text(Fmt.number(weight, digits: 1))
                                        .font(.app(.big))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .fixedSize()
                                        .foregroundStyle(Theme.ink)
                                }
                            Text("kg")
                                .font(.app(.medium))
                                .foregroundStyle(Theme.ink)
                        }
                        .padding(.horizontal, 22)
                        .frame(height: 62)
                        .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.sage))
                        HStack(spacing: 46) { // mimo sistema: razmak između stopala na vagi
                            footprint
                            footprint
                        }
                    }
                    .padding(.vertical, 18)
                    .frame(maxWidth: 230)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).fill(Theme.ground))
                    .scaleEffect(pressing ? 0.97 : 1)
                    .animation(.snappy(duration: 0.2), value: pressing)
                    .accessibilityHidden(true)

                    RulerPicker(value: $weight, range: 40...220, label: L("Težina sada"), unit: "kg") { pressing = $0 }
                }
            }

            settingsCard {
                HStack(spacing: 14) {
                    Image(systemName: "figure.stand")
                        .font(.symbol(CGFloat(height) * 0.36, .regular))
                        .frame(width: 70, height: 84, alignment: .bottom)
                        .animation(.snappy(duration: 0.2), value: height)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        settingsLabel(L("Visina"))
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text("\(height)")
                                .font(.app(.number))
                                .monospacedDigit()
                            Text("cm")
                                .font(.app(.medium))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    settingsRoundButton("minus", label: L("Manja visina")) { height = max(140, height - 1) }
                    settingsRoundButton("plus", label: L("Veća visina")) { height = min(210, height + 1) }
                }
            }

            settingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        settingsLabel(L("Pol i godine"))
                        optional
                    }
                    HStack(spacing: Space.row) {
                        settingsChoice(L("Muški"), on: sex == "m") { sex = sex == "m" ? "" : "m" }
                        settingsChoice(L("Ženski"), on: sex == "z") { sex = sex == "z" ? "" : "z" }
                    }
                    HStack(spacing: 14) {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(age.map { "\($0)" } ?? "–")
                                .font(.app(.number))
                                .monospacedDigit()
                            Text(L("god."))
                                .font(.app(.medium))
                                .foregroundStyle(Theme.muted)
                        }
                        .accessibilityElement(children: .combine)
                        Spacer(minLength: 0)
                        // Držanje dugmeta ide dalje samo, da se do svojih godina ne kucka.
                        settingsRoundButton("minus", label: L("Manje godina")) { setAge(-1) }
                            .buttonRepeatBehavior(.enabled)
                        settingsRoundButton("plus", label: L("Više godina")) { setAge(1) }
                            .buttonRepeatBehavior(.enabled)
                    }
                    Text(L("Zbog tačnije računice kalorija. Možeš da preskočiš."))
                        .font(.app(.note))
                        .foregroundStyle(Theme.muted)
                }
            }

            settingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        settingsLabel(L("Tegovi"))
                        optional
                    }
                    HStack(spacing: Space.row) {
                        ForEach(Lifts.Level.allCases, id: \.self) { level in
                            settingsChoice(level.name, on: lifting == level.rawValue) { lifting = lifting == level.rawValue ? "" : level.rawValue }
                        }
                    }
                    Text(L("Po ovome i po težini biram kilažu kad vežbu radiš prvi put."))
                        .font(.app(.note))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            settingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        settingsLabel("BMI")
                        Spacer(minLength: 8)
                        Text(Fmt.number(bmi, digits: 1))
                            .font(.app(.title))
                            .monospacedDigit()
                    }
                    GeometryReader { geo in
                        let position = min(0.98, max(0.02, (bmi - 15) / 30))
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(LinearGradient(colors: [Theme.sky, Theme.sage, Theme.butter, Theme.peach], startPoint: .leading, endPoint: .trailing))
                            Circle()
                                .fill(Theme.ink)
                                .frame(width: 14, height: 14)
                                .offset(x: geo.size.width * CGFloat(position) - 7)
                        }
                    }
                    .frame(height: 14)
                    .accessibilityHidden(true)
                    Text(L("za računicu, ne za ocenu"))
                        .font(.app(.note))
                        .foregroundStyle(Theme.muted)
                }
            }

            Text(L("Sve se menja kasnije na ekranu Nalog."))
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 4)
        }
    }

    private var footprint: some View {
        Capsule()
            .fill(Theme.navIdle.opacity(0.35))
            .frame(width: 26, height: 44)
    }

    private var optional: some View {
        Text(L("opciono"))
            .font(.app(.micro))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Theme.ground))
    }

    private var year: Int { Calendar.current.component(.year, from: .now) }
    private var age: Int? { birthYear > 0 ? year - birthYear : nil }

    /// Prvi dodir upisuje 35, odakle računica i inače kreće.
    private func setAge(_ step: Int) {
        birthYear = year - min(90, max(18, age.map { $0 + step } ?? 35))
    }

}

/// Cilj i plan: putanja težine, ciljna težina, rok i brojevi koji iz toga slede.
struct GoalFields: View {
    @AppStorage("profile.weight") private var weight = Plan.Defaults.weight
    @AppStorage("profile.target") private var target = Plan.Defaults.target
    @AppStorage("profile.weeks") private var weeks = Plan.Defaults.weeks
    @AppStorage("profile.height") private var height = Plan.Defaults.height
    /// Nula dok plan nije počeo.
    @AppStorage(PlanProgress.beganKgKey) private var beganKg = 0.0
    @AppStorage(Plan.maintainKey) private var maintain = false
    @AppStorage(Plan.doctorKey) private var withDoctor = false
    /// Cilj koji je važio pre prelaska na čuvanje težine, da se vrati ako se korisnik predomisli.
    @State private var lastTarget: Double?

    /// Do cilja se stiglo mršavljenjem, a nije samo upisana niža težina.
    private var reached: Bool { !maintain && weight <= target && beganKg > target }

    private var plan: Plan.Numbers {
        Plan.compute(start: beganKg > 0 ? beganKg : weight, now: weight, target: target, weeks: weeks, height: height, sex: Plan.sex, age: Plan.age, maintain: maintain, doctor: withDoctor)
    }

    var body: some View {
        goal
            .onChange(of: target) { _, _ in Plan.refresh() }
            .onChange(of: weeks) { _, _ in Plan.refresh() }
            .onChange(of: withDoctor) { _, _ in Plan.refresh() }
    }

    private var goal: some View {
        VStack(alignment: .leading, spacing: Space.cards) {
            HStack(spacing: Space.row) {
                settingsChoice(L("Da smršam"), on: !maintain) { choose(false) }
                settingsChoice(L("Da zadržim težinu"), on: maintain) { choose(true) }
            }
            .padding(6)
            .background(Capsule().fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))

            settingsCard {
                pathChart
            }

            if !maintain { path }

            VStack(alignment: .leading, spacing: 12) {
                Text(L("Plan iz ovih brojeva"))
                    .font(.app(.captionStrong))
                    .foregroundStyle(Theme.navIdle)
                HStack(alignment: .top, spacing: Space.row) {
                    planNumber(Fmt.number(plan.kcal), L("kcal na dan treninga"))
                    if maintain {
                        planNumber(Fmt.number(plan.kcal - Plan.restCut), L("kcal na dan odmora"))
                    }
                    planNumber("\(plan.protein) g", L("proteina dnevno"))
                    if !maintain {
                        planNumber(Fmt.number(plan.rate, digits: 2) + " kg", L("nedeljno"))
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: Space.row) {
                    if warns {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.accent)
                            .accessibilityLabel(L("Upozorenje"))
                    }
                    Text(verdict)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.app(.action))
                if asksForDoctor {
                    Toggle(isOn: $withDoctor) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Radim ovo uz lekara"))
                                .font(.app(.strong))
                            Text(L("Bez toga plan ne ide ispod \(Fmt.number(plan.safe)) kcal na dan odmora."))
                                .font(.app(.note))
                                .foregroundStyle(Theme.navIdle)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(Theme.accent)
                    .frame(minHeight: 44)
                }
                if reached, weight >= Plan.healthyKg(height: height) {
                    Button {
                        choose(true)
                    } label: {
                        Text(L("Zadrži ovu težinu"))
                            .font(.app(.value))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(Capsule().fill(Theme.ground))
                    }
                    .buttonStyle(.plain)
                }
            }
            .foregroundStyle(Theme.ground)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.darkTile))

            SourcesCard()
        }
    }

    /// Težina koja se čuva je sadašnja. Povratak na mršavljenje vraća raniji cilj, a bez njega nudi pet kilograma manje.
    private func choose(_ keep: Bool) {
        guard keep != maintain else { return }
        Haptics.select()
        withAnimation(.snappy(duration: 0.25)) {
            if keep {
                lastTarget = target
                maintain = true
                target = weight
            } else {
                maintain = false
                // Raniji cilj se vraća tačno kakav je bio, i kad je već dostignut: tada se nastavlja i stari plan.
                target = lastTarget ?? max(40, weight - 5)
            }
        }
        Plan.refresh()
    }

    /// Ciljna težina i rok; kad se težina čuva, nema ni jednog ni drugog.
    private var path: some View {
        VStack(alignment: .leading, spacing: Space.cards) {
            settingsCard {
                VStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        settingsLabel(L("Ciljna težina"))
                        Spacer(minLength: 8)
                        Text(Fmt.number(target, digits: 1))
                            .font(.app(.number))
                            .monospacedDigit()
                        Text("kg")
                            .font(.app(.medium))
                            .foregroundStyle(Theme.muted)
                    }
                    RulerPicker(value: $target, range: 40...max(40.5, weight - 0.5), label: L("Ciljna težina"), unit: "kg") { _ in }
                }
            }

            settingsCard {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        settingsLabel(L("Rok"))
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text("\(weeks)")
                                .font(.app(.number))
                                .monospacedDigit()
                            Text(L("nedelja"))
                                .font(.app(.medium))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    settingsRoundButton("minus", label: L("Kraći rok")) { weeks = max(4, weeks - 1) }
                    settingsRoundButton("plus", label: L("Duži rok")) { weeks = min(40, weeks + 1) }
                }
            }
        }
    }

    /// Ko čuva težinu ili je stigao do cilja nema ni manjak ni rok, pa mu ostaje samo upozorenje na premalu težinu.
    private var warns: Bool { tooLight || (!maintain && !reached && (plan.held || plan.capped || plan.low || plan.rate > weight * 0.01)) }

    /// Potvrda se traži tek kad rok vodi ispod granice. Data ostaje na ekranu, da može i da se povuče.
    private var asksForDoctor: Bool { !maintain && !reached && (plan.held || withDoctor && plan.low) }

    private var tooLight: Bool { target < Plan.healthyKg(height: height) }

    private var verdict: String {
        if maintain {
            return tooLight
                ? L("Ova težina je ispod zdrave za tvoju visinu. Proveri je sa lekarom.")
                : L("Jedeš koliko i trošiš. Kilogram gore ili dole od dana do dana je uglavnom voda.")
        }
        if tooLight { return L("Cilj je ispod zdrave težine za tvoju visinu. Podigni ga.") }
        if reached { return L("Cilj je dostignut. Manjka više nema, sada se težina čuva.") }
        if plan.held { return L("Rok traži manje od \(Fmt.number(plan.safe)) kcal na dan odmora. Toliko malo se jede samo uz lekara, pa je plan stao tu. Produži rok.") }
        if plan.capped { return L("Rok traži manje od \(Plan.lowest) kcal na dan odmora, a to se radi samo uz lekara. Plan je stao tu. Produži rok.") }
        if plan.low { return L("Malo je: na dan odmora ispod \(Fmt.number(Plan.least(sex: Plan.sex))) kcal. Teže ćeš sačuvati mišiće i snagu. Duži rok je lakši.") }
        if plan.rate > weight * 0.01 { return L("Prebrzo: više od 1% težine nedeljno. Produži rok ili podigni ciljnu težinu.") }
        if plan.rate < weight * 0.003 { return L("Lagan tempo. Ako hoćeš čvršće, skrati rok.") }
        return L("Tempo je čvrst, ali održiv.")
    }

    private func planNumber(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.app(.heading))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(caption)
                .font(.app(.micro))
                .foregroundStyle(Theme.navIdle)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Putanja težine: od sadašnje levo do ciljne desno. Nagib raste sa razlikom.
    private var pathChart: some View {
        let drop = max(0, weight - target)
        let endY = CGFloat(24 + min(1, drop / 40) * 52)
        let place = maintain ? L("težina stoji") : L("\(weeks) nedelja")
        let startText = Fmt.number(weight, digits: weight == weight.rounded() ? 0 : 1)
        let endText = Fmt.number(target, digits: target == target.rounded() ? 0 : 1)
        return Canvas { context, size in
            let start = CGPoint(x: 26, y: 24)
            let end = CGPoint(x: size.width - 26, y: endY)
            let floor = size.height - 22

            var area = Path()
            area.move(to: start)
            area.addLine(to: end)
            area.addLine(to: CGPoint(x: end.x, y: floor))
            area.addLine(to: CGPoint(x: start.x, y: floor))
            area.closeSubpath()
            context.fill(area, with: .color(Theme.peachSoft))

            var line = Path()
            line.move(to: start)
            line.addLine(to: end)
            context.stroke(line, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))

            for point in [start, end] {
                let dot = Path(ellipseIn: CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10))
                context.fill(dot, with: .color(Theme.ink))
            }
            context.draw(
                Text(startText).font(.app(.label)),
                at: CGPoint(x: start.x, y: start.y - 14)
            )
            context.draw(
                Text(endText).font(.app(.label)),
                at: CGPoint(x: end.x, y: max(10, end.y - 14))
            )
            context.draw(
                Text(place).font(.app(.captionStrong)).foregroundStyle(Theme.muted),
                at: CGPoint(x: size.width / 2, y: size.height - 8)
            )
        }
        .frame(height: 118)
        .animation(.snappy(duration: 0.2), value: target)
        .accessibilityLabel(maintain ? L("Čuvaš težinu oko \(endText) kilograma") : L("Putanja težine: sa \(startText) na \(endText) kilograma za \(weeks) nedelja"))
    }

}
