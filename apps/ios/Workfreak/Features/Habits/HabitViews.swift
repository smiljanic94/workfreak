import SwiftUI

extension HabitMark {
    var color: Color {
        switch self {
        case .ok: return Theme.good
        case .used, .miss: return Theme.bad
        case .open: return .clear
        case .none: return Theme.navIdle.opacity(0.35)
        }
    }

    var spoken: String {
        switch self {
        case .ok: return L("po dogovoru")
        case .used: return L("desilo se, po dogovoru")
        case .miss: return L("preko granice")
        case .open: return L("nije urađeno")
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
        case .training: return .sky
        case .walk: return .butter
        case .stretch: return .sage
        case .water: return .sky
        case .greens: return .sage
        case .prep: return .peach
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
        let counted = habit.isKeep || (!habit.isAuto && habit.limit > 0)
        // Bez podataka iz Health-a broj se ne zna, pa ne piše nula.
        let unknown = !store.isKnown(habit)
        let used = counted && !unknown ? store.used(habit) : 0

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: habit.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(habit.tint))
                    // Ispunjena nedelja: ista kvačica kao na gotovoj vežbi.
                    .overlay(alignment: .bottomTrailing) {
                        if habit.isKeep, !unknown, used >= habit.limit {
                            Image(systemName: "checkmark")
                                .font(.system(size: 7, weight: .black))
                                .foregroundStyle(Color.white)
                                .frame(width: 14, height: 14)
                                .background(Circle().fill(Theme.good))
                                .overlay(Circle().stroke(Theme.card, lineWidth: 1.5))
                                .offset(x: 4, y: 3)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(unknown ? "–" : (counted ? "\(used) / \(habit.limit)" : "\(store.streak(habit))"))
                        .font(.system(size: 19, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(!habit.isKeep && counted && used > habit.limit ? Theme.bad : Theme.ink)
                        .contentTransition(.numericText())
                    if !counted, !unknown {
                        Text(L("d."))
                            .font(.system(size: 12, weight: .bold))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            HStack(spacing: 3) {
                Image(systemName: habit.side.symbol)
                    .font(.system(size: 9, weight: .black))
                Text(habit.name)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.muted)
            // „Smanji“ su dani, a „održi“ polja koja se pune: 1 / 1 i 1 / 3 ne smeju da liče.
            HStack(spacing: 4) {
                if habit.isKeep {
                    ForEach(0..<habit.limit, id: \.self) { index in
                        Capsule()
                            .fill(index < used ? Theme.good : Theme.navIdle.opacity(0.35))
                            .frame(height: 8)
                    }
                } else {
                    ForEach(store.thisWeek(), id: \.self) { day in
                        Circle()
                            .fill(store.mark(habit, on: day).color)
                            .frame(width: 8, height: 8)
                    }
                }
            }
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func spoken(_ habit: Habit) -> String {
        let store = HabitStore.shared
        if habit.isKeep {
            guard store.isKnown(habit) else { return L("Navika \(habit.name): još nema podataka. Prikaži detalje.") }
            return L("Navika \(habit.name): \(store.used(habit)) od najmanje \(habit.limit) ove nedelje. Prikaži detalje.")
        }
        if !habit.isAuto, habit.limit > 0 {
            return L("Navika \(habit.name): \(store.used(habit)) od \(habit.limit) ove nedelje. Prikaži detalje.")
        }
        return L("Navika \(habit.name): niz \(store.streak(habit)) dana. Prikaži detalje.")
    }
}

/// Otvorena navika: četiri nedelje, brojevi i odgovor za danas ili za raniji dan izabran na mreži. Lice pločice ostaje levo gore.
struct HabitCard: View {
    let habit: Habit
    /// Mesto lica pločice u levom uglu.
    let tile: CGRect
    var onEdit: () -> Void
    var onClose: () -> Void

    /// Raniji dan izabran na mreži; `nil` je današnji.
    @State private var picked: Date?

    private var store: HabitStore { .shared }

    private var today: Date { Calendar.current.startOfDay(for: .now) }
    /// Dan na koji se odgovor odnosi.
    private var day: Date { canPick(picked) ? picked ?? today : today }

    /// Rukom se menja svaki dan koji mreža pokazuje. Ono što broji Health se ne menja.
    private func canPick(_ day: Date?) -> Bool {
        guard let day, !habit.isAuto else { return false }
        return day <= today && day >= store.fourWeeks()[0]
    }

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
                            .accessibilityHidden(true)
                    }
                    ForEach(days, id: \.self) { day in
                        if canPick(day) {
                            Button {
                                Haptics.select()
                                withAnimation(.snappy(duration: 0.2)) { picked = day == today ? nil : day }
                            } label: {
                                dot(day)
                                    .frame(maxWidth: .infinity)
                                    // Dodir hvata i razmak između redova.
                                    .contentShape(Rectangle().inset(by: -4))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(day == today ? L("Danas") : PastDays.name(day))
                            .accessibilityValue(store.mark(habit, on: day).spoken)
                            .accessibilityAddTraits(day == self.day ? .isSelected : [])
                        } else {
                            dot(day)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(summary(days))

                DetailStats(items: habit.isKeep ? store.weekStats(habit) : stats(days), boxFill: Theme.ground)

                if habit.isAuto {
                    HStack(spacing: 8) {
                        noteText
                        Spacer(minLength: 0)
                        Image(systemName: "heart.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 44, height: 44)
                            .accessibilityLabel(L("Prati se samo, iz Apple Health-a"))
                    }
                    .frame(minHeight: 48)
                } else {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(question)
                                .font(.system(size: 17, weight: .heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .contentTransition(.opacity)
                            noteText
                        }
                        Spacer(minLength: 8)
                        // Isti izbor dana kao dodir na mrežu, samo vidljiv.
                        step(-1, symbol: "chevron.left", label: L("Prethodni dan"))
                        step(1, symbol: "chevron.right", label: L("Sledeći dan"))
                    }
                    if habit.isKeep { done } else { answers }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .contain)
    }

    private func dot(_ day: Date) -> some View {
        let chosen = day == self.day
        let mark = store.mark(habit, on: day)
        return Circle()
            .fill(mark.color)
            .frame(width: 16, height: 16)
            .overlay {
                if mark == .open {
                    Circle().strokeBorder(Theme.navIdle.opacity(0.6), lineWidth: 1.5)
                }
            }
            .overlay {
                if chosen {
                    Circle().strokeBorder(Theme.ink, lineWidth: 2).frame(width: 24, height: 24)
                }
            }
            .frame(height: 24)
    }

    /// Pitanje iznad dugmadi. Za raniji dan kaže koji je to dan.
    private var question: String {
        if day == today { return L("\(habit.name) danas?") }
        if Calendar.current.isDateInYesterday(day) { return L("\(habit.name) juče?") }
        return "\(habit.name) · \(PastDays.short(day))"
    }

    /// Dugme za susedni dan. Na kraju mreže ostaje na mestu, samo bledo.
    private func step(_ offset: Int, symbol: String, label: String) -> some View {
        let next = Calendar.current.date(byAdding: .day, value: offset, to: day)
        let open = canPick(next)
        return DetailRoundButton(symbol: symbol, label: label, fill: Theme.ground) {
            guard let next else { return }
            Haptics.select()
            withAnimation(.snappy(duration: 0.2)) { picked = next == today ? nil : next }
        }
        .opacity(open ? 1 : 0.35)
        .disabled(!open)
    }

    private var noteText: some View {
        Text(note)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Jedno dugme: urađeno tog dana. Isti dodir ga i vraća.
    private var done: some View {
        let on = store.answer(habit.id, on: day) == true
        return answerButton(L("Urađeno"), on: on, color: Theme.good) {
            if on { Haptics.select() } else { Haptics.success() }
            store.setAnswer(habit.id, on ? nil : true, on: day)
        }
    }

    /// Odgovor za izabrani dan: levo nije, desno desilo se. „Ne“ je izabrano i dok korisnik ništa ne upiše.
    private var answers: some View {
        let mark = store.mark(habit, on: day)
        return HStack(spacing: 8) {
            answerButton(L("Ne"), on: mark == .ok, color: Theme.good) {
                Haptics.select()
                store.setAnswer(habit.id, false, on: day)
            }
            answerButton(L("Da"), on: mark == .used || mark == .miss, color: Theme.bad) {
                Haptics.select()
                store.setAnswer(habit.id, true, on: day)
            }
        }
    }

    /// Dugme ima boju tačke koju ostavlja: bledu dok čeka, punu sa kvačicom kad je izabrano.
    private func answerButton(_ title: String, on: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { action() }
        } label: {
            Text(title)
                .font(.system(size: 17, weight: .heavy))
                .lineLimit(1)
                // Kvačica stoji pored teksta, pa se tekst ne pomera kad se ona pojavi.
                .overlay(alignment: .leading) {
                    if on {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .black))
                            .offset(x: -24)
                            .transition(.opacity)
                    }
                }
                .foregroundStyle(on ? Color.white : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Capsule().fill(color.opacity(on ? 1 : 0.16)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(question)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var note: String {
        if habit.isKeep {
            guard store.isKnown(habit) else { return L("Još nema podataka.") }
            switch store.weekState(habit) {
            case .met: return L("Dogovor za ovu nedelju je ispunjen")
            case .open(let need, _): return L("Još \(need)× ove nedelje")
            case .tight(let need): return need == 1 ? L("Danas zatvara nedelju") : L("Još \(need)×, svaki dan do kraja nedelje")
            case .lost: return store.isNew(habit) ? L("Puna nedelja kreće od ponedeljka") : L("Ponedeljak kreće od nule")
            }
        }
        if habit.isAuto { return L("Cilj: \(habit.rule)") }
        if store.mark(habit, on: .now) == .miss { return L("Preko granice. Od sutra po dogovoru.") }
        if habit.limit == 0 { return L("Dogovor: \(habit.rule)") }
        let left = habit.limit - store.used(habit)
        return left > 0 ? L("Još \(left)× ove nedelje") : L("To je to za ovu nedelju")
    }

    private func stats(_ days: [Date]) -> [DetailStat] {
        let marks = days.map { store.mark(habit, on: $0) }
        let known = marks.filter { $0 != .none }
        let good = known.filter(\.isKept).count
        var best = 0, run = 0
        for mark in marks {
            run = mark.isKept ? run + 1 : (mark == .miss ? 0 : run)
            best = max(best, run)
        }
        // Dogovor je prvi: crven dan u okviru granice ne prekida niz.
        return [
            DetailStat(label: L("Po dogovoru"), value: known.isEmpty ? "–" : "\(good * 100 / known.count)%"),
            DetailStat(label: L("Niz"), value: known.isEmpty ? "–" : L("\(store.streak(habit)) d.")),
            DetailStat(label: L("Najduži"), value: known.isEmpty ? "–" : L("\(max(best, store.streak(habit))) d.")),
        ]
    }

    private func summary(_ days: [Date]) -> String {
        let marks = days.map { store.mark(habit, on: $0) }
        if habit.isKeep { return L("Četiri nedelje: urađeno \(marks.filter { $0 == .ok }.count) dana") }
        let good = marks.filter(\.isKept).count, bad = marks.filter { $0 == .miss }.count
        return L("Četiri nedelje: \(good) dana po dogovoru, \(bad) preko granice")
    }
}

extension HabitStore {
    /// Tri broja za naviku koja se održava: tekuća nedelja, niz nedelja i ispunjene od poslednje četiri.
    func weekStats(_ habit: Habit) -> [DetailStat] {
        let known = isKnown(habit)
        let four = weeks(habit)
        let run = streak(habit)
        // Health se čita četiri nedelje unazad, pa duži niz piše sa plusom.
        let row = habit.isAuto && run >= 4 ? "4+" : "\(run)"
        return [
            DetailStat(label: L("Ove nedelje"), value: known ? "\(used(habit)) / \(habit.limit)" : "–"),
            DetailStat(label: L("Ned. zaredom"), value: known ? row : "–"),
            DetailStat(label: L("Ispunjeno"), value: known && four.of > 0 ? "\(four.met) / \(four.of)" : "–"),
        ]
    }
}
