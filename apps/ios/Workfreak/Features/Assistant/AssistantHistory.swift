import Foundation

/// Poslednje četiri nedelje za asistenta. Sve računa telefon, pa asistent dobija proseke po sedam dana, a ne pojedinačne dane.
/// Dan koji traje ne ulazi: njegovi brojevi tek stižu i već su u ostatku podataka.
struct AssistantHistory {
    static let weekCount = 4
    /// Manje merenja od ovoga ne pokazuje kuda težina ide, jer od jutra do jutra šeta i po kilogram.
    static let leastWeights = 4

    /// Završeni dani, od najstarijeg.
    let days: [Date]
    var kcal: [Date: Double] = [:]
    var protein: [Date: Double] = [:]
    var sleep: [Date: Double] = [:]
    var pulse: [Date: Double] = [:]
    var hrv: [Date: Double] = [:]
    var steps: [Date: Double] = [:]
    var weight: [Date: Double] = [:]
    var trained: Set<Date> = []
    /// Treninzi se vide i kad ih nema, pa nula nije nepoznato.
    var workoutsReadable = false
    /// Koliko bi težina po planu trebalo da se menja nedeljno; `nil` kad se čuva ili plana nema.
    var plannedKg: Double?
    var lifts: [(item: Exercise, sessions: [LiftSession])] = []

    /// `today` je dan ishrane koji traje.
    init(today: Date) {
        let calendar = Calendar.current
        days = (1...(7 * Self.weekCount)).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }

    init(health: HealthStore, meals: [Meal], logs: [ExerciseLog], now: Date) {
        self.init(today: FoodDay.start(of: now))
        let mine = Set(days)
        func values(_ list: [DayValue]?) -> [Date: Double] {
            Dictionary((list ?? []).compactMap { day in day.value.map { (day.date, $0) } }.filter { mine.contains($0.0) }, uniquingKeysWith: { first, _ in first })
        }
        let eaten = Dictionary(grouping: meals) { FoodDay.start(of: $0.date) }.filter { mine.contains($0.key) }
        kcal = eaten.mapValues { Double($0.totalKcal) }
        protein = eaten.mapValues { Double($0.totalProtein) }
        sleep = values(health.month[.sleep])
        pulse = values(health.month[.restingHR])
        steps = values(health.month[.steps])
        hrv = values(health.hrvMonth)
        weight = values(health.weightHistory)
        workoutsReadable = health.workoutsReadable
        let done = logs.filter { $0.setsDone > 0 && mine.contains($0.day) }
        trained = health.workoutMonth.intersection(mine).union(done.map(\.day))
        if let plan = PlanProgress.now(health: health.weightLatest, measuredAt: health.weightLatestDate), !plan.maintain, plan.startKg > plan.targetKg, plan.weeks > 0 {
            plannedKg = (plan.targetKg - plan.startKg) / Double(plan.weeks)
        }
        lifts = Set(done.map(\.exercise)).map { (TrainingPlan.exercise($0), Lifts.sessions($0, logs: done)) }
    }

    // MARK: Tekst

    /// Redovi za asistenta. Prazno dok nema nijednog podatka.
    var lines: [String] {
        let weeks = stride(from: 0, to: days.count, by: 7).compactMap { week(Array(days[$0..<min($0 + 7, days.count)])) }
        guard !weeks.isEmpty else { return [] }
        return ["Pregled poslednje četiri nedelje, bez dana koji traje. Prosek je samo od dana koji imaju podatak:"] + weeks + [weekdays, trend, stalled].compactMap { $0 }
    }

    private static func average(_ values: [Date: Double], _ days: [Date]) -> (value: Double, count: Int)? {
        let found = days.compactMap { values[$0] }
        return found.isEmpty ? nil : (found.reduce(0, +) / Double(found.count), found.count)
    }

    private func week(_ days: [Date]) -> String? {
        var parts: [String] = []
        if let food = Self.average(kcal, days), let grams = Self.average(protein, days) {
            parts.append("unos \(Fmt.number(food.value)) kcal i \(Fmt.number(grams.value)) g proteina dnevno (upisano \(food.count) od \(days.count) dana)")
        }
        if let night = Self.average(sleep, days) { parts.append("san \(Fmt.number(night.value, digits: 1)) h (noći: \(night.count))") }
        if let beats = Self.average(pulse, days) { parts.append("puls u mirovanju \(Fmt.number(beats.value))") }
        if let change = Self.average(hrv, days) { parts.append("HRV \(Fmt.number(change.value)) ms") }
        if let walked = Self.average(steps, days) { parts.append("koraci \(Fmt.number(walked.value))") }
        if let kg = Self.average(weight, days) { parts.append("težina \(Fmt.number(kg.value, digits: 1)) kg (merenja: \(kg.count))") }
        let count = days.filter(trained.contains).count
        // Bez vidljivih treninga nula ne znači da ih nije bilo, a sama nula ne pravi red.
        if count > 0 || (workoutsReadable && !parts.isEmpty) {
            parts.append("dana sa treningom: \(workoutsReadable ? "" : "bar ")\(count)")
        }
        guard !parts.isEmpty, let first = days.first, let last = days.last else { return nil }
        return "Od \(AssistantContext.isoDay.string(from: first)) do \(AssistantContext.isoDay.string(from: last)): " + parts.joined(separator: ", ") + "."
    }

    /// Unos po danu u nedelji, samo za dane upisane bar tri puta. Dva petka još nisu obrazac.
    private var weekdays: String? {
        let groups = Dictionary(grouping: days.filter { kcal[$0] != nil }, by: HabitStore.isoWeekday).filter { $0.value.count >= 3 }
        guard groups.count >= 3 else { return nil }
        let parts = groups.sorted { $0.key < $1.key }.compactMap { _, days -> String? in
            guard let day = days.first, let food = Self.average(kcal, days), let grams = Self.average(protein, days) else { return nil }
            return "\(day.formatted(.dateTime.weekday(.wide).locale(Fmt.locale))) \(Fmt.number(food.value)) kcal i \(Fmt.number(grams.value)) g"
        }
        return "Prosečan unos i proteini po danu u nedelji: " + parts.joined(separator: "; ") + "."
    }

    /// Kuda ide težina: prosek prvih prema proseku poslednjih sedam dana u kojima je mereno.
    private var trend: String? {
        guard !weight.isEmpty else { return nil }
        let weeks = stride(from: 0, to: days.count, by: 7).compactMap { start in
            Self.average(weight, Array(days[start..<min(start + 7, days.count)])).map { (index: start / 7, kg: $0.value) }
        }
        guard weight.count >= Self.leastWeights, let first = weeks.first, let last = weeks.last, last.index - first.index >= 2 else {
            return "Kuda ide težina se iz ovih merenja ne vidi: treba ih više, u bar tri različite nedelje."
        }
        let plan = plannedKg.map { ", a po planu \(WeekReview.kg($0)) nedeljno" } ?? ""
        return "Težina po ovim prosecima: \(WeekReview.kg((last.kg - first.kg) / Double(last.index - first.index))) nedeljno\(plan)."
    }

    /// Vežbe koje su i dalje u upotrebi, a bar dva treninga zaredom nisu nadmašile ranije najbolju seriju.
    private var stalled: String? {
        guard let end = days.last else { return nil }
        let found = lifts.compactMap { lift -> (demand: Int, text: String)? in
            guard let last = lift.sessions.last, let since = Self.stall(lift.sessions, lift.item), since >= 2,
                  (Calendar.current.dateComponents([.day], from: last.day, to: end).day ?? 99) < 14 else { return nil }
            return (lift.item.demand, "\(lift.item.name) (poslednji put \(Lifts.line(last, lift.item)); treninga bez napretka: \(since))")
        }
        guard !found.isEmpty else { return nil }
        let first = found.sorted { ($1.demand, $0.text) < ($0.demand, $1.text) }.prefix(4)
        return "Vežbe koje stoje: " + first.map(\.text).joined(separator: "; ") + "."
    }

    /// Koliko je treninga prošlo od onog u kom je prvi put postignuta najbolja serija.
    static func stall(_ sessions: [LiftSession], _ item: Exercise) -> Int? {
        let values = sessions.map { Lifts.strength($0.best, item) }
        guard let top = values.max(), let index = values.firstIndex(where: { $0 >= top - 0.01 }) else { return nil }
        return values.count - 1 - index
    }

    /// Pravilo za asistenta, isto u razgovoru i u predlogu na početnoj.
    static let rule = """
    Kad u podacima ima pregled poslednje četiri nedelje, po njemu objašnjavaš zašto nešto ide ili ne ide i biraš šta je sledeće: nađi jednu stvar koja najviše objašnjava stanje i navedi njen broj. \
    Poredi nedelje međusobno. Malu razliku ne zovi trendom, a za dve stvari koje su se desile zajedno ne tvrdi da je jedna uzrok druge. \
    Dan bez upisa nije dan bez hrane: kad je upisano malo dana, prosek ne pokazuje ceo unos, pa prvo traži upis. \
    Kraći san, viši puls u mirovanju i niži HRV zajedno mogu da znače slabiji oporavak: predloži lakši trening i ranije leganje, bez dijagnoze. HRV poredi samo sa njegovim ranijim. \
    Dok korisnik mršavi, snaga koja stoji je dobar znak. Vežbu koja stoji pomeni kad je reč o treningu.
    """
}
