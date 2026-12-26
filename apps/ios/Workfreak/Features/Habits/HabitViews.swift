import SwiftUI

extension HabitMark {
    var color: Color {
        switch self {
        case .ok: return Theme.ink
        case .miss: return Theme.accent
        case .none: return Theme.navIdle.opacity(0.35)
        }
    }

    var spoken: String {
        switch self {
        case .ok: return L("po dogovoru")
        case .miss: return L("preko granice")
        case .none: return "–"
        }
    }
}

extension Habit {
    var tintName: HabitTint {
        switch kind {
        case .alcohol: return .butter
        case .sweets, .snacks, .fastFood: return .peach
        case .smoking, .bed: return .lilac
        case .soda: return .sage
        case .custom: return .sky
        }
    }

    var tint: Color { tintName.color }
}

/// Lice pločice na početnoj: ikona, broj, naziv i sedam dana. Isto lice stoji i u uglu otvorene kartice.
struct HabitFace: View {
    let habit: Habit

    var body: some View {
        let store = HabitStore.shared
        // Granica se broji nedeljno, a prekid i leganje kao niz dana.
        let counted = !habit.isAuto && habit.limit > 0
        // Bez podataka o snu niz se ne zna, pa ne piše nula.
        let unknown = habit.isAuto && store.bedtimes.isEmpty

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: habit.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(habit.tint))
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(counted ? "\(store.used(habit)) / \(habit.limit)" : (unknown ? "–" : "\(store.streak(habit))"))
                        .font(.system(size: 19, weight: .heavy))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if !counted, !unknown {
                        Text(L("d."))
                            .font(.system(size: 12, weight: .bold))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            Text(habit.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            HStack(spacing: 4) {
                ForEach(store.thisWeek(), id: \.self) { day in
                    Circle()
                        .fill(store.mark(habit, on: day).color)
                        .frame(width: 8, height: 8)
                }
            }
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func spoken(_ habit: Habit) -> String {
        let store = HabitStore.shared
        if !habit.isAuto, habit.limit > 0 {
            return L("Navika \(habit.name): \(store.used(habit)) od \(habit.limit) ove nedelje. Prikaži detalje.")
        }
        return L("Navika \(habit.name): niz \(store.streak(habit)) dana. Prikaži detalje.")
    }
}

/// Otvorena navika: četiri nedelje, brojevi i odgovor za danas. Lice pločice ostaje levo gore.
struct HabitCard: View {
    let habit: Habit
    /// Mesto lica pločice u levom uglu.
    let tile: CGRect
    var onEdit: () -> Void
    var onClose: () -> Void

    private var store: HabitStore { .shared }

    var body: some View {
        let days = store.fourWeeks()
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: tile.height)
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: DetailCorner.gap) {
                        DetailRoundButton(symbol: "slider.horizontal.3", label: L("Izmeni naviku"), fill: Theme.ground, action: onEdit)
                        DetailRoundButton(symbol: "xmark", label: L("Zatvori"), fill: Theme.ground, action: onClose)
                    }
                    .padding(.top, DetailCorner.top)
                    .padding(.trailing, DetailCorner.trailing)
                }

            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 8) {
                    // Naslovi imaju svoje oznake: sa istim datumom kao tačke mreža bi preskočila prvi red.
                    ForEach(Array(["h0", "h1", "h2", "h3", "h4", "h5", "h6"].enumerated()), id: \.element) { index, _ in
                        Text(Fmt.dayLetter(days[index]))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.muted)
                    }
                    ForEach(days, id: \.self) { day in
                        dot(day)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary(days))

                DetailStats(items: stats(days), boxFill: Theme.ground)

                HStack(spacing: 8) {
                    Text(note)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if habit.isAuto {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 44, height: 44)
                            .accessibilityLabel(L("Prati se samo, iz Apple Health-a"))
                    } else {
                        today
                    }
                }
                .frame(minHeight: 48)
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .contain)
    }

    private func dot(_ day: Date) -> some View {
        let isToday = Calendar.current.isDateInToday(day)
        return Circle()
            .fill(store.mark(habit, on: day).color)
            .frame(width: 16, height: 16)
            .overlay {
                if isToday {
                    Circle().strokeBorder(Theme.accent, lineWidth: 2).frame(width: 24, height: 24)
                }
            }
            .frame(height: 24)
    }

    /// Odgovor za danas: levo nije, desno desilo se. Isti dodir ga i vraća.
    private var today: some View {
        let answer = store.answer(habit.id)
        return HStack(spacing: 2) {
            choice(false, on: answer == false, label: L("Danas nije"))
            choice(true, on: answer == true, label: L("Danas jeste"))
        }
        .padding(2)
        .background(Capsule().fill(Theme.ground))
    }

    private func choice(_ value: Bool, on: Bool, label: String) -> some View {
        Button {
            Haptics.select()
            withAnimation(.snappy(duration: 0.2)) {
                store.setAnswer(habit.id, on ? nil : value)
            }
        } label: {
            ZStack {
                Image(systemName: habit.symbol)
                    .font(.system(size: 16, weight: .semibold))
                if !value {
                    // Precrtana ikona znači „nije“.
                    Capsule()
                        .fill(on ? Theme.card : Theme.ink)
                        .frame(width: 26, height: 2.5)
                        .overlay(Capsule().stroke(on ? Theme.ink : Theme.ground, lineWidth: 1.5))
                        .rotationEffect(.degrees(45))
                }
            }
            .foregroundStyle(on ? Theme.card : Theme.ink)
            .frame(width: 44, height: 44)
            .background(Circle().fill(on ? Theme.ink : .clear))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var note: String {
        if habit.isAuto { return L("Cilj: \(habit.rule)") }
        if store.mark(habit, on: .now) == .miss { return L("Preko granice. Od sutra po dogovoru.") }
        if habit.limit == 0 { return L("Dogovor: \(habit.rule)") }
        let left = habit.limit - store.used(habit)
        return left > 0 ? L("Još \(left)× ove nedelje") : L("To je to za ovu nedelju")
    }

    private func stats(_ days: [Date]) -> [DetailStat] {
        let marks = days.map { store.mark(habit, on: $0) }
        let known = marks.filter { $0 != .none }
        let good = known.filter { $0 == .ok }.count
        var best = 0, run = 0
        for mark in marks {
            run = mark == .ok ? run + 1 : (mark == .miss ? 0 : run)
            best = max(best, run)
        }
        return [
            DetailStat(label: L("Niz"), value: known.isEmpty ? "–" : L("\(store.streak(habit)) d.")),
            DetailStat(label: L("Najduži"), value: known.isEmpty ? "–" : L("\(max(best, store.streak(habit))) d.")),
            DetailStat(label: L("Po dogovoru"), value: known.isEmpty ? "–" : "\(good * 100 / known.count)%"),
        ]
    }

    private func summary(_ days: [Date]) -> String {
        let marks = days.map { store.mark(habit, on: $0) }
        let good = marks.filter { $0 == .ok }.count, bad = marks.filter { $0 == .miss }.count
        return L("Četiri nedelje: \(good) dana po dogovoru, \(bad) preko granice")
    }
}
