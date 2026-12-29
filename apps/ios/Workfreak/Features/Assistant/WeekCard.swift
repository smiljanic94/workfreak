import SwiftUI

/// Pregled nedelje u razgovoru: koliko je otišlo, šta je najviše kočilo i jedan dogovor za sledeću. Svi brojevi su iza dodira.
struct WeekCard: View {
    let review: WeekReview
    /// Koja se promena trenutno nudi.
    let offered: Int
    /// Kartica iz ranijeg razgovora je samo zapis.
    let live: Bool
    var onAccept: () -> Void
    var onOther: () -> Void
    var onUndo: () -> Void
    /// Odustajanje od dogovora koji važi za ovu nedelju.
    var onDrop: () -> Void
    @State private var expanded = false

    private var pact: WeekPacts.Pact? { WeekPacts.shared.pact(for: WeekReview.day(review.start, 7)) }
    /// Nedelja na koju se ponuda odnosi je već počela.
    private var hasStarted: Bool { Date.now >= WeekReview.day(review.start, 7) }
    /// Dok nedelja traje, od dogovora može da se odustane.
    private var canDrop: Bool { live && !review.isOver }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let deal = review.deal, !canDrop || WeekPacts.shared.pact(for: review.start) != nil { dealRow(deal) }
            head
            if let finding = review.finding {
                FindingBox(finding: finding)
            } else {
                Text(review.isOver ? L("Ništa nije kočilo. Ponovi istu nedelju.") : L("Za sada ništa ne koči."))
                    .font(.app(.strong))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if live, review.isOver, pact != nil || !review.changes.isEmpty { offer }
            numbers
        }
        .foregroundStyle(Theme.ink)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(Theme.card))
    }

    private var head: some View {
        HStack(alignment: .lastTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("Tvoja nedelja") + ", " + review.range)
                    .font(.app(.label))
                    .foregroundStyle(Theme.muted)
                if let weight = review.weight {
                    Text(WeekReview.kg(weight.change ?? weight.total ?? 0))
                        .font(.app(.number))
                        .monospacedDigit()
                } else {
                    Text(L("Težina nije merena"))
                        .font(.app(.heading))
                }
            }
            Spacer(minLength: 0)
            if let weight = review.weight {
                // Bez merenja u obe nedelje zna se samo ukupno, a to se ne poredi sa planom za jednu.
                Text(weight.change == nil ? L("od početka plana") : L("plan je \(WeekReview.kg(weight.planned))"))
                    .font(.app(.label))
                    .foregroundStyle(Theme.muted)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Kako je prošao dogovor od prošlog puta. Neispunjen nije crven: samo se kaže koliko je bilo.
    private func dealRow(_ deal: WeekReview.Deal) -> some View {
        let title = deal.kept == true ? L("Dogovor je ispunjen: \(deal.done) od \(deal.of)") : L("Dogovor: \(deal.done) od \(deal.of)")
        return HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: deal.kept == true ? "checkmark" : "flag")
                    .font(.symbol(14, .heavy))
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.app(.value))
                        .monospacedDigit()
                    Text(deal.text)
                        .font(.app(.note))
                        .foregroundStyle(Theme.peachInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            if canDrop {
                Button(action: onDrop) {
                    Image(systemName: "trash")
                        .font(.symbol(14, .bold))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Theme.card))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Poništi") + ": " + deal.text)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(deal.kept == true ? Theme.sage : deal.kept == false ? Theme.butter : Theme.ground))
    }

    // MARK: Dogovor

    private var offer: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pact.map { Self.when($0.change, hasStarted: hasStarted) } ?? (hasStarted ? L("Za ovu nedelju") : L("Za sledeću nedelju")))
                    .font(.app(.label))
                    .foregroundStyle(Theme.muted)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                ZStack(alignment: .topLeading) {
                    // Najduža ponuda drži visinu, da se kartica ne pomera dok se bira.
                    ForEach(Array(review.changes.enumerated()), id: \.offset) { _, change in
                        Text(change.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .hidden()
                            .accessibilityHidden(true)
                    }
                    Text(pact?.change.text ?? (review.changes.indices.contains(offered) ? review.changes[offered] : review.changes.first)?.text ?? "")
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
                .font(.app(.strong))
            }
            HStack(spacing: Space.row) {
                if pact != nil {
                    Label(L("Dogovoreno"), systemImage: "checkmark")
                        .font(.app(.value))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Capsule().fill(Theme.sage))
                    button(L("Poništi"), fill: Theme.ground, ink: Theme.ink, action: onUndo)
                } else {
                    button(L("Prihvatam"), fill: Theme.ink, ink: Theme.ground, action: onAccept)
                    if review.changes.count > 1 {
                        button(L("Nešto drugo"), fill: Theme.ground, ink: Theme.ink, action: onOther)
                    }
                }
            }
        }
    }

    /// Kad će korisnik ponovo videti dogovor.
    static func when(_ change: WeekReview.Change, hasStarted: Bool) -> String {
        if change.isPointed, change.days.count <= 3 {
            return Reminders.isOn
                ? L("Javljam se: \(WeekReview.names(change.days)) u \(Habit.clock(Reminders.dealMinute(change)))")
                : L("Videćeš ga na početnoj tih dana")
        }
        switch change.kind {
        case .habit: return hasStarted ? L("Važi do kraja ove nedelje") : L("Važi do kraja sledeće nedelje")
        case .sleep: return L("Videćeš ga na početnoj svake večeri")
        case .evening, .kcal: return L("Videćeš ga na početnoj svakog dana")
        default: return L("Videćeš ga na početnoj svakog jutra")
        }
    }

    private func button(_ title: String, fill: Color, ink: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.app(.value))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(ink)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: Svi brojevi

    private var numbers: some View {
        let good = review.items.filter(\.good).map(\.label)
        return VStack(spacing: 0) {
            Rectangle().fill(Theme.ground).frame(height: 1)
            Button {
                Haptics.tap()
                withAnimation(.snappy(duration: 0.3)) { expanded.toggle() }
            } label: {
                HStack(spacing: Space.row) {
                    Image(systemName: good.isEmpty ? "list.bullet" : "checkmark")
                        .font(.symbol(13, .heavy))
                        .frame(width: 18)
                    Text(good.isEmpty ? L("Svi brojevi") : L("U planu: \(good.joined(separator: ", "))"))
                        .font(.app(.body))
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.symbol(13, .bold))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? L("Sakrij brojeve") : L("Prikaži sve brojeve"))
            Unfold(open: expanded) {
                VStack(spacing: 0) {
                    ForEach(review.items) { item in
                        Rectangle().fill(Theme.ground).frame(height: 1)
                        row(item)
                    }
                }
            }
        }
        .padding(.bottom, -8)
    }

    private func row(_ item: WeekReview.Item) -> some View {
        HStack(spacing: Space.row) {
            Text(item.label)
                .font(.app(.body))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Text(item.value)
                .font(.app(.value))
            Text(item.last.map { L("prošle \($0)") } ?? "")
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 96, alignment: .trailing)
        }
        .monospacedDigit()
        .frame(minHeight: 36)
        .accessibilityElement(children: .combine)
    }
}

/// Šta je najviše kočilo: rečenica i sedam dana, gde se vidi u kojima je zapelo.
private struct FindingBox: View {
    let finding: WeekReview.Finding
    /// Visina na kojoj je cilj, kad nijedan dan nije preko njega.
    private static let plot: CGFloat = 56

    private var isFood: Bool { finding.key == "intake" || finding.key == "protein" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(finding.title)
                .font(.app(.strong))
                .fixedSize(horizontal: false, vertical: true)
            days
            if let detail = finding.detail {
                Text(detail)
                    .font(.app(.body))
                    .foregroundStyle(Theme.peachInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(isFood ? Theme.peachSoft : Theme.ground))
        .accessibilityElement(children: .combine)
    }

    private var days: some View {
        let top = max(1, finding.bars.compactMap(\.level).max() ?? 1)
        let height = { (level: Double) in max(3, Self.plot * CGFloat(level / top)) }
        // Dani su uvek od ponedeljka; koja je nedelja piše iznad.
        let monday = HabitStore.weekStart(.now)
        return HStack(alignment: .bottom, spacing: Space.row) {
            ForEach(Array(finding.bars.enumerated()), id: \.offset) { index, bar in
                VStack(spacing: 4) {
                    if finding.hasGoal {
                        RoundedRectangle(cornerRadius: Radius.bar, style: .continuous)
                            .fill(bar.hit ? Theme.ink : isFood ? Theme.peach : Theme.figureFloor)
                            .frame(height: height(bar.level ?? 0))
                            .opacity(bar.level == nil ? 0.4 : 1)
                    } else {
                        dot(bar)
                    }
                    Text(Fmt.dayLetter(WeekReview.day(monday, index)))
                        .font(.app(.micro))
                        .foregroundStyle(bar.hit ? Theme.ink : Theme.muted)
                        .frame(height: 14)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .overlay(alignment: .bottom) {
            if finding.hasGoal {
                GoalLine()
                    .stroke(Theme.navIdle, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(height: 1.5)
                    .padding(.bottom, 18 + height(1))
            }
        }
        .accessibilityHidden(true)
    }

    /// Urađen dan je pun, propušten je prazan krug, a dan za koji se ne zna je mala tačka.
    private func dot(_ bar: WeekReview.Finding.Bar) -> some View {
        ZStack {
            if let level = bar.level {
                Circle().strokeBorder(Theme.navIdle, lineWidth: 1.5)
                if level > 0 { Circle().fill(Theme.ink) }
            } else {
                Circle().fill(Theme.figureFloor).frame(width: 5, height: 5)
            }
        }
        .frame(width: 18, height: 18)
    }
}

private struct GoalLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

/// Tamna kartica na mestu predloga: spreman pregled nedelje, ili dogovor za danas. Dodir otvara razgovor.
struct NoticeCard<Marks: View>: View {
    let label: String
    let name: String
    let why: String
    let symbol: String
    let symbolLabel: String
    let hint: String
    @ViewBuilder var marks: Marks
    /// Dugme u uglu.
    var onSymbol: () -> Void
    var onOpen: () -> Void
    @Environment(SwipeLock.self) private var swipeLock

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Space.row) {
                Image(systemName: "sparkles")
                    .font(.symbol(15, .bold))
                    .foregroundStyle(Theme.accent)
                Text(label)
                    .font(.app(.label))
                    .foregroundStyle(Theme.suggestionMuted)
                    .lineLimit(1)
                marks
                Spacer(minLength: 0)
                Button {
                    swipeLock.tap { onSymbol() }
                } label: {
                    Image(systemName: symbol)
                        .font(.symbol(14, .bold))
                        .foregroundStyle(Theme.ground)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Theme.darkTile))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(symbolLabel)
            }
            Text(name)
                .font(.app(.card))
                .foregroundStyle(Color.white)
                .contentTransition(.numericText())
            Text(why)
                .font(.app(.body))
                .foregroundStyle(Theme.suggestionBody)
                .padding(.top, 4)
                .padding(.trailing, 6)
        }
        .monospacedDigit()
        .padding(.top, DetailCorner.top)
        .padding(.leading, 16)
        .padding(.trailing, DetailCorner.trailing)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).fill(Theme.ink).shadow(color: Theme.ink.opacity(0.3), radius: 15, y: 12))
        .contentShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
        .onTapGesture {
            swipeLock.tap {
                Haptics.tap()
                onOpen()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: hint) { onOpen() }
    }
}

/// Kako dogovor stoji po danima: kvačica je uspelo, prazan krug još nije.
struct DealMarks: View {
    let marks: [Bool?]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                Circle()
                    .fill(mark == true ? Theme.sage : Theme.darkTile)
                    .frame(width: marks.count > 3 ? 12 : 18, height: marks.count > 3 ? 12 : 18)
                    .overlay {
                        if mark == true {
                            Image(systemName: "checkmark")
                                .font(.symbol(marks.count > 3 ? 7 : 10, .heavy))
                                .foregroundStyle(Theme.ink)
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("\(marks.filter { $0 == true }.count) od \(marks.count)"))
    }
}
