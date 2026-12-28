import SwiftUI

/// Napredak na treningu kroz poslednjih osam nedelja: snaga prema težini, najvažnije vežbe i broj treninga.
/// Računa telefon iz upisanih serija i težine iz Apple Health-a; ništa novo se ne upisuje.
struct TrainingProgress: Equatable {
    static let weekCount = 8

    /// Vrednost jedne nedelje. `week` je 0 za najstariju, 7 za tekuću.
    struct Point: Equatable {
        let week: Int
        let value: Double
    }

    struct Lift: Equatable, Identifiable {
        let key: String
        let sessions: [LiftSession]
        var id: String { key }
        var item: Exercise { TrainingPlan.exercise(key) }
    }

    /// Promena snage u procentima od prve nedelje sa podacima. Prazno dok se ista vežba ne ponovi u drugoj nedelji.
    let strength: [Point]
    /// Prosečna težina po nedelji, u kilogramima.
    let weight: [Point]
    let lifts: [Lift]
    /// Dana sa treningom po nedelji.
    let trainings: [Int]
    let goal: Int
    /// Prvi dan sa upisanom serijom u ovih osam nedelja.
    let since: Date?

    var strengthChange: Double? { strength.last?.value }
    var weightChange: Double? {
        guard let first = weight.first, let last = weight.last, weight.count > 1 else { return nil }
        return last.value - first.value
    }

    /// „Snaga raste, težina pada“
    var headline: String? {
        guard let strengthChange else { return nil }
        let first = strengthChange >= 1 ? L("Snaga raste") : (strengthChange <= -2 ? L("Snaga pada") : L("Snaga drži"))
        guard let weightChange else { return first }
        return first + ", " + (weightChange <= -0.5 ? L("težina pada") : (weightChange >= 0.5 ? L("težina raste") : L("težina stoji")))
    }

    static func start(_ today: Date) -> Date {
        let this = HabitStore.weekStart(today)
        return Calendar.current.date(byAdding: .day, value: -7 * (weekCount - 1), to: this) ?? this
    }

    static func make(logs: [ExerciseLog], weights: [DayValue], today: Date, goal: Int) -> TrainingProgress {
        let start = start(today)
        let done = logs.filter { $0.setsDone > 0 && $0.day >= start && $0.day <= today }
        // Zaokruženo, jer nedelja sa pomeranjem sata nema tačno sedam puta 24 sata.
        func week(_ day: Date) -> Int {
            let weeks = HabitStore.weekStart(day).timeIntervalSince(start) / 604_800
            return min(weekCount - 1, max(0, Int(weeks.rounded())))
        }

        var trainings = [Int](repeating: 0, count: weekCount)
        for day in Set(done.map(\.day)) { trainings[week(day)] += 1 }

        let all = Set(done.map(\.exercise)).map { Lift(key: $0, sessions: Lifts.sessions($0, logs: done)) }

        // Snaga nedelje je lanac: koliko se u proseku promenila svaka vežba koja je već rađena.
        // Vežba koja te nedelje nije rađena računa se kao ista, a nova ulazi tek od sledećeg puta, pa ne povlači prosek.
        var known: [String: Double] = [:]
        var index = 1.0
        var strength: [Point] = []
        var repeated = false
        for number in 0..<weekCount {
            var best: [String: Double] = [:]
            for lift in all {
                let values = lift.sessions.filter { week($0.day) == number }.map { Lifts.strength($0.best, lift.item) }.filter { $0 > 0 }
                if let top = values.max() { best[lift.key] = top }
            }
            if !known.isEmpty {
                let ratios = known.map { key, last in (best[key] ?? last) / last }
                index *= ratios.reduce(0, +) / Double(ratios.count)
                if best.keys.contains(where: { known[$0] != nil }) { repeated = true }
            }
            known.merge(best) { _, new in new }
            if !known.isEmpty { strength.append(Point(week: number, value: (index - 1) * 100)) }
        }
        if !repeated { strength = [] }

        // Težina se crta od iste nedelje od koje i snaga.
        let from = strength.first?.week ?? 0
        var measured: [Int: [Double]] = [:]
        for day in weights where day.date >= start && day.date <= today {
            if let value = day.value { measured[week(day.date), default: []].append(value) }
        }
        let weight = measured.keys.sorted().filter { $0 >= from }.map { number -> Point in
            let values = measured[number] ?? []
            return Point(week: number, value: values.reduce(0, +) / Double(values.count))
        }

        // Prvo vežbe koje rade ceo sistem, pa one koje se najčešće ponavljaju.
        let lifts = all.filter { $0.sessions.count > 1 }
            .sorted { one, two in
                if one.item.demand != two.item.demand { return one.item.demand > two.item.demand }
                if one.sessions.count != two.sessions.count { return one.sessions.count > two.sessions.count }
                return one.key < two.key
            }
            .prefix(4)
        return TrainingProgress(strength: strength, weight: weight, lifts: Array(lifts), trainings: trainings, goal: goal, since: done.map(\.day).min())
    }

    static func signed(_ value: Double, digits: Int = 0) -> String {
        let text = Fmt.number(abs(value), digits: digits)
        guard text.contains(where: { ("1"..."9").contains($0) }) else { return text }
        return (value > 0 ? "+" : "−") + text
    }
}

extension TrainingProgress.Lift {
    /// „+10 kg“, „+2 pon.“ ili „stoji 3 ned.“, i da li je snaga porasla.
    var change: (text: String, up: Bool) {
        guard let first = sessions.first, let last = sessions.last else { return ("", false) }
        let up = Lifts.strength(last.best, item) > Lifts.strength(first.best, item) + 0.01
        let kg = last.best.kg - first.best.kg
        if kg != 0 { return ((kg > 0 ? "+" : "−") + Fmt.kilos(abs(kg)) + " kg", up) }
        let reps = last.best.reps - first.best.reps
        if reps != 0 { return ((reps > 0 ? "+" : "−") + "\(abs(reps)) " + (item.repUnit.isEmpty ? L("pon.") : item.repUnit), up) }
        let weeks = (Calendar.current.dateComponents([.day], from: first.day, to: last.day).day ?? 0) / 7
        return (weeks > 0 ? L("stoji \(weeks) ned.") : L("isto"), false)
    }
}

// MARK: Kartica

/// Sadržaj kartice „Napredak“.
struct ProgressCard: View {
    let progress: TrainingProgress
    var onClose: () -> Void
    /// Vežba čiji je grafikon na vrhu, umesto zbirnog.
    @State private var open: String?

    private var opened: TrainingProgress.Lift? { progress.lifts.first { $0.id == open } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.symbol(15))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.sky))
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("Napredak"))
                        .font(.app(.card))
                    if let since = progress.since {
                        Text(L("Od \(since.formatted(.dateTime.day().month(.abbreviated).locale(Fmt.locale)))"))
                            .font(.app(.note))
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 0)
                DetailRoundButton(symbol: "xmark", label: L("Zatvori"), fill: Theme.ground, action: onClose)
            }

            summary
                .opacity(opened == nil ? 1 : 0)
                .accessibilityHidden(opened != nil)
                // Grafikon vežbe staje na isto mesto, pa se kartica ne pomera.
                .frame(minHeight: progress.lifts.isEmpty ? 0 : 150, alignment: .topLeading)
                .overlay {
                    if let opened {
                        LiftGraph(sessions: opened.sessions, item: opened.item)
                            .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(Theme.ground))
                            .id(opened.id)
                            .transition(.opacity)
                    }
                }

            if !progress.lifts.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("Vežbe"))
                        .font(.app(.label))
                        .foregroundStyle(Theme.muted)
                    ForEach(progress.lifts) { lift in
                        if lift.id != progress.lifts.first?.id {
                            Rectangle().fill(Theme.ground).frame(height: 1)
                        }
                        row(lift)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(L("Treninga nedeljno"))
                    Spacer(minLength: 0)
                    Text(L("cilj \(progress.goal)"))
                }
                .font(.app(.label))
                .foregroundStyle(Theme.muted)
                TrainingWeeks(trainings: progress.trainings, goal: progress.goal)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.top, DetailCorner.top)
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var summary: some View {
        if let headline = progress.headline {
            VStack(alignment: .leading, spacing: 6) {
                Text(headline)
                    .font(.app(.heading))
                    .fixedSize(horizontal: false, vertical: true)
                ProgressGraph(progress: progress)
            }
            .accessibilityElement(children: .combine)
        } else {
            Text(L("Upiši iste vežbe i sledeće nedelje, pa se ovde vidi da li snaga raste."))
                .font(.app(.body))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ lift: TrainingProgress.Lift) -> some View {
        let change = lift.change
        let best = lift.sessions.last?.best
        let chosen = open == lift.id
        return Button {
            Haptics.select()
            withAnimation(.snappy(duration: 0.25)) { open = chosen ? nil : lift.id }
        } label: {
            HStack(spacing: Space.row) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(lift.item.name)
                        .font(.app(.value))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let best {
                        Text(best.label(lift.item))
                            .font(.app(.caption))
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 0)
                Sparkline(values: lift.sessions.suffix(10).map { Lifts.strength($0.best, lift.item) })
                    .frame(width: 52, height: 24)
                Text(change.text)
                    .font(.app(.action))
                    .monospacedDigit()
                    .foregroundStyle(change.up ? Theme.goodInk : Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 84, alignment: .trailing)
            }
            .frame(minHeight: 50)
            .background {
                // Izabran red ima istu podlogu kao grafikon koji mu pripada.
                RoundedRectangle(cornerRadius: Radius.box, style: .continuous)
                    .fill(chosen ? Theme.ground : .clear)
                    .padding(.horizontal, -8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(lift.item.name + ", " + (best?.label(lift.item) ?? "") + ", " + change.text)
        .accessibilityHint(L("Prikaži napredak"))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Snaga i težina na istoj osi, obe kao promena od početka. Tako se vidi da li težina pada, a snaga ostaje.
struct ProgressGraph: View {
    let progress: TrainingProgress

    private struct Line {
        let points: [TrainingProgress.Point]
        let color: Color
        let value: String
        let name: String
    }

    private var lines: [Line] {
        var result = [Line(points: progress.strength, color: Theme.ink, value: TrainingProgress.signed(progress.strengthChange ?? 0) + "%", name: L("snaga"))]
        if let change = progress.weightChange, let first = progress.weight.first?.value, first > 0 {
            let points = progress.weight.map { TrainingProgress.Point(week: $0.week, value: ($0.value / first - 1) * 100) }
            result.append(Line(points: points, color: Theme.skyInk, value: TrainingProgress.signed(change, digits: 1) + " kg", name: L("težina")))
        }
        return result
    }

    /// Gde na crtežu stoji nedelja i promena u procentima.
    private struct Plot {
        let size: CGSize
        let from: Int
        let middle: Double
        let half: Double

        init(size: CGSize, from: Int, values: [Double]) {
            self.size = size
            self.from = from
            let high = max(0, values.max() ?? 0), low = min(0, values.min() ?? 0)
            middle = (high + low) / 2
            // Bar četiri procenta visine, da sitna promena ne izgleda kao velika.
            half = max(2, (high - low) / 2)
        }

        /// Desno od linija ostaje mesto za natpise.
        var right: CGFloat { size.width - 88 }

        func y(_ value: Double) -> CGFloat {
            let part = CGFloat((value - middle + half) / (2 * half))
            return 10 + (size.height - 28) * (1 - part)
        }

        func x(_ week: Int) -> CGFloat {
            let part = CGFloat(week - from) / CGFloat(max(1, TrainingProgress.weekCount - 1 - from))
            return 4 + (right - 4) * part
        }

        func point(_ point: TrainingProgress.Point) -> CGPoint {
            CGPoint(x: x(point.week), y: y(point.value))
        }
    }

    var body: some View {
        let lines = lines
        GeometryReader { box in
            let plot = Plot(size: box.size, from: progress.strength.first?.week ?? 0, values: lines.flatMap(\.points).map(\.value))
            let ends = labels(lines.map { plot.y($0.points.last?.value ?? 0) }, height: box.size.height)
            Path { path in
                path.move(to: CGPoint(x: 4, y: plot.y(0)))
                path.addLine(to: CGPoint(x: plot.right, y: plot.y(0)))
            }
            .stroke(Theme.figureFloor, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))
            ForEach(lines.indices, id: \.self) { index in
                draw(lines[index], plot: plot)
                label(lines[index])
                    .position(x: box.size.width - 36, y: ends[index])
            }
        }
        .frame(height: 122)
    }

    @ViewBuilder
    private func draw(_ line: Line, plot: Plot) -> some View {
        let dots = line.points.map(plot.point)
        Path { $0.addLines(dots) }
            .stroke(line.color, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        if let last = dots.last {
            Circle()
                .fill(line.color)
                .overlay(Circle().stroke(Theme.card, lineWidth: 2.5))
                .frame(width: 13, height: 13)
                .position(last)
        }
    }

    private func label(_ line: Line) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(line.value)
                .font(.app(.strong))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(line.name)
                .font(.app(.captionStrong))
                .foregroundStyle(Theme.muted)
        }
        .frame(width: 72, alignment: .leading)
    }

    /// Natpisi stoje uz kraj svoje linije, ali se razmaknu kad su linije blizu.
    private func labels(_ ends: [CGFloat], height: CGFloat) -> [CGFloat] {
        let edge: CGFloat = 18, gap: CGFloat = 38
        let inside: [CGFloat] = ends.map { min(height - edge, max(edge, $0)) }
        guard inside.count == 2, abs(inside[0] - inside[1]) < gap else { return inside }
        let middle: CGFloat = min(height - edge - gap / 2, max(edge + gap / 2, (ends[0] + ends[1]) / 2))
        let first: CGFloat = ends[0] <= ends[1] ? -gap / 2 : gap / 2
        return [middle + first, middle - first]
    }
}

/// Mala linija bez brojeva: smer se vidi na prvi pogled.
struct Sparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { box in
            let dots = values.indices.map { point($0, in: box.size) }
            Path { $0.addLines(dots) }
                .stroke(Theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if let last = dots.last {
                Circle().fill(Theme.ink).frame(width: 7, height: 7).position(last)
            }
        }
        .accessibilityHidden(true)
    }

    private func point(_ index: Int, in size: CGSize) -> CGPoint {
        let low = values.min() ?? 0, high = values.max() ?? 0
        let part = CGFloat(index) / CGFloat(max(1, values.count - 1))
        // Bez promene linija stoji na sredini.
        let level: CGFloat = high - low < 0.01 ? 0.5 : CGFloat((values[index] - low) / (high - low))
        return CGPoint(x: 4 + (size.width - 8) * part, y: 4 + (size.height - 8) * (1 - level))
    }
}

/// Osam stubića, po jedan za nedelju. Svaki trening je jedna crtica, a prazne pokazuju koliko fali do cilja.
struct TrainingWeeks: View {
    let trainings: [Int]
    let goal: Int

    var body: some View {
        let height = max(goal, trainings.max() ?? 0)
        HStack(alignment: .bottom, spacing: Space.row) {
            ForEach(Array(trainings.enumerated()), id: \.offset) { index, count in
                let now = index == trainings.count - 1
                VStack(spacing: 4) {
                    VStack(spacing: 3) {
                        ForEach((0..<height).reversed(), id: \.self) { step in
                            Capsule()
                                .fill(step < count ? (now ? Theme.ink : Theme.skyInk) : (step < goal ? Theme.ground : .clear))
                                .frame(height: 8)
                        }
                    }
                    Text("\(count)")
                        .font(.app(.micro))
                        .foregroundStyle(now ? Theme.ink : Theme.muted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Treninga nedeljno") + ": " + trainings.map(String.init).joined(separator: ", "))
    }
}

/// Kartica koja poraste iz okruglog dugmeta, iznad stranice, i vrati se u njega.
struct ProgressLayer: View {
    @Binding var isPresented: Bool
    /// Gde na stranici stoji dugme.
    let source: CGRect
    let progress: TrainingProgress?
    @Environment(SwipeLock.self) private var swipeLock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Kartica se crta i dok se vraća u dugme.
    @State private var shown = false
    @State private var open = false
    @State private var height: CGFloat = 480

    var body: some View {
        ZStack(alignment: .topLeading) {
            DetailDim.color.opacity(isPresented ? 1 : 0)
                .ignoresSafeArea()
                .animation(DetailDim.fade, value: isPresented)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if shown, let progress {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { isPresented = false }
                    .accessibilityLabel(L("Zatvori detalje"))
                    .accessibilityAddTraits(.isButton)
                GeometryReader { geo in card(progress, in: geo.size) }
            }
        }
        // Zatvoren sloj leži preko cele stranice; čitač ekrana ne sme da ga vidi umesto nje.
        .accessibilityHidden(!shown)
        .onChange(of: isPresented) { _, on in present(on) }
    }

    private func card(_ progress: TrainingProgress, in size: CGSize) -> some View {
        let width = size.width - 2 * Space.page
        // Kad ne staje, sadržaj se skroluje unutar kartice.
        let tall = min(height, size.height - PageHeader.height - 12)
        let top = max(PageHeader.height, min(source.minY, size.height - tall - 12))
        let rect = open ? CGRect(x: Space.page, y: top, width: width, height: tall) : source
        let shape = RoundedRectangle(cornerRadius: open ? Radius.open : Radius.tile, style: .continuous)

        return ZStack(alignment: .topTrailing) {
            shape.fill(Theme.card)
            ScrollView {
                ProgressCard(progress: progress) { isPresented = false }
                    .background {
                        GeometryReader { proxy in
                            Color.clear
                                .onAppear { height = proxy.size.height }
                                .onChange(of: proxy.size.height) { _, value in height = value }
                        }
                    }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: width, height: tall)
            .opacity(open ? 1 : 0)
        }
        .frame(width: rect.width, height: rect.height, alignment: .topTrailing)
        .clipShape(shape)
        .shadow(color: Theme.ink.opacity(open ? 0.22 : 0), radius: 28, y: 14)
        .modifier(LiftTilt(progress: reduceMotion ? 0 : (open ? 1 : 0)))
        .position(x: rect.midX, y: rect.midY)
        .animation(.snappy(duration: 0.25), value: height)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { isPresented = false }
    }

    private func present(_ on: Bool) {
        if on {
            shown = true
            open = false
            swipeLock.modal = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(20))
                withAnimation(.spring(duration: 0.5, bounce: 0.24)) { open = true }
            }
        } else if shown {
            withAnimation(.spring(duration: 0.42, bounce: 0.1), completionCriteria: .logicallyComplete) {
                open = false
            } completion: {
                guard !isPresented else { return }
                shown = false
                swipeLock.modal = false
            }
        }
    }
}
