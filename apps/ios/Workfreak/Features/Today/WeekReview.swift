import SwiftUI

/// Nedelja u brojevima: šta je išlo, šta nije i jedna promena. Računa je telefon, iz onoga što već zna.
struct WeekReview: Equatable {
    struct Item: Equatable, Identifiable {
        let symbol: String
        let label: String
        let value: String
        let good: Bool
        var id: String { label }
    }

    let start: Date
    let items: [Item]
    /// Jedina promena za sledeću nedelju, izabrana po onome što je najviše falilo.
    let change: String

    /// Nedelja koja se sada gleda: tekuća od nedelje u 17 h, prethodna ponedeljkom do kraja dana. Inače ništa.
    static func week(at date: Date = .now) -> Date? {
        let calendar = Calendar.current
        let start = HabitStore.weekStart(date)
        switch HabitStore.isoWeekday(date) {
        case 7: return calendar.component(.hour, from: date) >= 17 ? start : nil
        case 1: return calendar.date(byAdding: .day, value: -7, to: start)
        default: return nil
        }
    }

    /// `nil` kad se zna premalo: bez bar tri podatka nema pregleda.
    static func make(start: Date, health: HealthStore, meals: [Meal], logs: [ExerciseLog]) -> WeekReview? {
        let calendar = Calendar.current
        guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { return nil }
        let inWeek = { (day: Date) in day >= start && day < end }
        var items: [Item] = []
        var gaps: [(weight: Double, text: String)] = []

        // Unos: samo dani u kojima je nešto upisano. Dan bez upisa nije dan sa nula kalorija.
        let byDay = Dictionary(grouping: meals.filter { inWeek($0.date) }) { calendar.startOfDay(for: $0.date) }
        let logged = byDay.values.map { Array($0) }
        if logged.isEmpty {
            gaps.append((3, L("Upiši svaki obrok. Bez toga se ne vidi šta treba menjati.")))
        } else {
            let within = logged.filter { $0.totalKcal <= Plan.kcalGoal + 100 }.count
            items.append(Item(symbol: "flame", label: L("Unos u cilju"), value: L("\(within) od \(logged.count) d."), good: within * 4 >= logged.count * 3))
            let protein = logged.map(\.totalProtein).reduce(0, +) / logged.count
            let enough = Double(protein) >= Double(Plan.proteinGoal) * 0.85
            items.append(Item(symbol: "drop", label: L("Proteini"), value: "\(protein) g", good: enough))
            if logged.count < 5 {
                gaps.append((2.5, L("Upiši svaki obrok. Upisano je \(logged.count) od 7 dana.")))
            } else if within * 4 < logged.count * 3 {
                gaps.append((2, L("Večeru smanji za trećinu. Tu se najlakše pređe cilj.")))
            }
            if !enough {
                gaps.append((1.5, L("Dodaj 30 g proteina u prvi obrok, svaki dan.")))
            }
        }

        // Trening: Health i ono što je upisano u aplikaciji, bez duplog brojanja istog dana.
        let trained = health.workoutDays.union(logs.filter { $0.setsDone > 0 }.map(\.day)).filter(inWeek).count
        // Ko je trening izabrao kao naviku, ima svoj dogovor; ostali četiri nedeljno.
        let trainingGoal = HabitStore.shared.habits.first { $0.kind == .training }?.limit ?? 4
        if trained > 0 || health.workoutsReadable {
            items.append(Item(symbol: "dumbbell", label: L("Trening"), value: L("\(trained) d."), good: trained >= trainingGoal))
            if trained < trainingGoal {
                gaps.append((trained < 2 ? 2.8 : 1.8, L("Zakaži jedan trening više, odmah za prvi slobodan dan.")))
            }
        }

        func average(_ metric: Metric) -> Double? {
            let values = (health.history[metric] ?? []).filter { inWeek($0.date) }.compactMap(\.value)
            return values.count < 3 ? nil : values.reduce(0, +) / Double(values.count)
        }
        if let steps = average(.steps) {
            items.append(Item(symbol: "shoeprints.fill", label: L("Koraci"), value: Fmt.number(steps), good: steps >= 7000))
            if steps < 7000 { gaps.append((1.2, L("Dodaj šetnju od 20 minuta posle ručka."))) }
        }
        if let sleep = average(.sleep) {
            items.append(Item(symbol: "moon", label: L("San"), value: Fmt.number(sleep, digits: 1) + " h", good: sleep >= 7))
            if sleep < 7 { gaps.append((sleep < 6.3 ? 2.6 : 1.6, L("Lezi pola sata ranije, svako veče."))) }
        }

        // Navike: računaju se samo one gde se za nedelju nešto zna.
        for habit in HabitStore.shared.habits where habit.kind != .training {
            if habit.isKeep {
                let store = HabitStore.shared
                let used = store.used(habit, through: calendar.date(byAdding: .day, value: 6, to: start) ?? start)
                // Nedelja u kojoj je navika tek dodata ne računa se protiv korisnika.
                guard store.isKnown(habit), used >= habit.limit || habit.isAuto || habit.start <= start else { continue }
                items.append(Item(symbol: habit.symbol, label: habit.name, value: "\(used) / \(habit.limit)", good: used >= habit.limit))
                let missing = habit.limit - used
                if missing > 0 { gaps.append((1.4 + Double(missing) * 0.3, L("\(habit.name): izaberi dane unapred, \(habit.rule)."))) }
                continue
            }
            let marks = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }.map { HabitStore.shared.mark(habit, on: $0) }
            let known = marks.filter { $0 != .none }.count
            guard known >= 3 else { continue }
            let missed = marks.filter { $0 == .miss }.count
            items.append(Item(symbol: habit.symbol, label: habit.name, value: "\(known - missed) / \(known)", good: missed == 0))
            if missed > 0 { gaps.append((1.4 + Double(missed) * 0.3, L("\(habit.name): vrati se na dogovor, \(habit.rule)."))) }
        }

        guard items.count >= 3 else { return nil }
        let change = gaps.max { $0.weight < $1.weight }?.text ?? L("Ništa ne menjaj. Ponovi istu nedelju.")
        return WeekReview(start: start, items: Array(items.prefix(6)), change: change)
    }
}

/// Kartica nedeljnog pregleda na početnoj. Zatvara se jednom i ne vraća se za tu nedelju.
struct WeekReviewCard: View {
    let review: WeekReview
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.sage))
                Text(L("Tvoja nedelja"))
                    .font(.system(size: 17, weight: .heavy))
                Spacer(minLength: 0)
                DetailRoundButton(symbol: "xmark", label: L("Zatvori"), fill: Theme.ground, action: onClose)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(review.items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 13, weight: .semibold))
                            Spacer(minLength: 0)
                            Image(systemName: item.good ? "checkmark" : "arrow.down")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(item.good ? Theme.ink : Theme.accent)
                        }
                        Text(item.value)
                            .font(.system(size: 16, weight: .heavy))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(item.label)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.ground))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.label): \(item.value), " + (item.good ? L("u planu") : L("ispod plana")))
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel(L("Jedna promena"))
                Text(review.change)
                    .font(.system(size: 15, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
            .padding(.trailing, 6)
        }
        .foregroundStyle(Theme.ink)
        .padding(.top, DetailCorner.top)
        .padding(.leading, 14)
        .padding(.trailing, DetailCorner.trailing)
        .padding(.bottom, 14)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Nedeljni pregled"))
    }
}
