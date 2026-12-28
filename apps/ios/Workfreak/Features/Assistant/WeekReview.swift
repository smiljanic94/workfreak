import Foundation
import Observation

/// Pregled nedelje odgovara na tri pitanja: koliko je otišlo, šta je najviše kočilo i šta sad. Računa ga telefon, iz onoga što već zna,
/// pa radi i bez veze sa asistentom. Stoji u razgovoru kao kartica, a početna samo javi da je spreman.
struct WeekReview: Codable, Equatable {
    struct Item: Codable, Equatable, Identifiable {
        let key: String
        let label: String
        let value: String
        let good: Bool
        /// Ista stavka nedelju pre.
        var last: String?
        var id: String { key }
    }

    struct Weight: Codable, Equatable {
        /// Prosek ove nedelje prema proseku prošle.
        let change: Double?
        /// Od početka plana.
        let total: Double?
        /// Koliko je po planu za jednu nedelju.
        let planned: Double
    }

    /// Ono što je najviše kočilo, sa danima u kojima se to vidi.
    struct Finding: Codable, Equatable {
        struct Bar: Codable, Equatable {
            /// Deo cilja: 1 je tačno cilj. `nil` kad se za dan ne zna.
            let level: Double?
            /// Dan u kome je zapelo.
            let hit: Bool
        }

        let key: String
        let title: String
        let detail: String?
        let bars: [Bar]
        /// Bez cilja po danu su to tačke: urađeno ili nije.
        let hasGoal: Bool
    }

    struct Change: Codable, Equatable {
        enum Kind: String, Codable {
            /// Kalorije od 17 h do kraja dana.
            case evening
            /// Kalorije celog dana.
            case kcal
            case protein, steps, sleep, training, log, habit
        }

        let key: String
        let kind: Kind
        let text: String
        /// Dani za koje važi: 1 je ponedeljak.
        let days: [Int]
        /// Granica ili cilj, u jedinici te stavke.
        let amount: Double
        /// Koliko je bilo kad je dogovor predložen.
        let was: Double

        /// Važi za nekoliko dana, pa tih dana ima prednost nad predlogom.
        var isPointed: Bool { kind == .evening || kind == .kcal }
    }

    /// Kako je prošao dogovor koji je važio za ovu nedelju.
    struct Deal: Codable, Equatable {
        let text: String
        let done: Int
        let of: Int
        /// `nil` dok nedelja traje ili kad se ne zna.
        let kept: Bool?
    }

    let start: Date
    /// Nedelja je gotova; tek tada se nudi promena.
    let isOver: Bool
    let items: [Item]
    let weight: Weight?
    let finding: Finding?
    /// Ponude za dogovor; prva je ona koja najviše menja.
    let changes: [Change]
    let deal: Deal?

    /// Početak nedelje čiji je pregled već pogledan.
    static let seenKey = "week.review.closed"

    /// „21. dec – 27. dec“
    var range: String {
        let text = { (date: Date) in date.formatted(.dateTime.day().month(.abbreviated).locale(Fmt.locale)) }
        return text(start) + " – " + text(Self.day(start, 6))
    }

    static func kg(_ value: Double) -> String { TrainingProgress.signed(value, digits: 1) + " kg" }

    /// Prva rečenica pregleda.
    var headline: String? {
        weight.map { $0.change.map(Self.kg) ?? L("\(Self.kg($0.total ?? 0)) od početka plana") }
    }

    // MARK: Koja nedelja

    /// Nedelja koju početna javlja: tekuća od nedelje u 17 h, prethodna ponedeljkom do kraja dana. Inače ništa.
    static func ready(at date: Date = .now) -> Date? {
        let start = HabitStore.weekStart(date)
        switch HabitStore.isoWeekday(date) {
        case 7: return isOver(start, at: date) ? start : nil
        case 1: return day(start, -7)
        default: return nil
        }
    }

    /// Nedelja o kojoj se govori kad korisnik sam pita: do srede prethodna, jer tekuća još nema šta da pokaže.
    static func subject(at date: Date = .now) -> Date {
        let start = HabitStore.weekStart(date)
        return HabitStore.isoWeekday(date) <= 3 ? day(start, -7) : start
    }

    /// Nedelja se završava u nedelju u 17 h, kad stiže i obaveštenje.
    private static func isOver(_ start: Date, at date: Date) -> Bool {
        date >= Calendar.current.date(byAdding: .hour, value: 17, to: day(start, 6)) ?? .distantFuture
    }

    static func day(_ start: Date, _ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: start) ?? start
    }

    // MARK: Pregled

    /// `nil` kad se zna premalo: bez bar tri podatka nema pregleda.
    static func make(start: Date, health: HealthStore, meals: [Meal], logs: [ExerciseLog], now: Date = .now) -> WeekReview? {
        let this = WeekMeasure(start, health: health, meals: meals, logs: logs, now: now)
        guard this.items.count >= 3 else { return nil }
        let last = WeekMeasure(day(start, -7), health: health, meals: meals, logs: logs, now: now)
        let over = isOver(start, at: now)
        let gaps = this.gaps.sorted { $0.weight > $1.weight }
        return WeekReview(
            start: start,
            isOver: over,
            items: this.items.map { item in
                var item = item
                item.last = last.items.first { $0.key == item.key }?.value
                return item
            },
            weight: weight(start, health: health),
            finding: gaps.first?.finding,
            changes: over ? gaps.flatMap(\.changes) : [],
            deal: WeekPacts.shared.pact(for: start).map { pact in
                let marks = this.marks(pact.change)
                let done = marks.filter { $0 == true }.count
                // Za dogovor koji važi svaki dan dva dana mogu da promaknu.
                let need = pact.change.days.count > 3 ? marks.count - 2 : marks.count
                let known = marks.contains { $0 != nil }
                return Deal(text: pact.change.text, done: done, of: marks.count, kept: over && known ? done >= need : nil)
            }
        )
    }

    private static func weight(_ start: Date, health: HealthStore) -> Weight? {
        func average(_ from: Date) -> Double? {
            let values = health.weightHistory.filter { $0.date >= from && $0.date < day(from, 7) }.compactMap(\.value)
            return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        guard let plan = PlanProgress.now(health: health.weightLatest, measuredAt: health.weightLatestDate), plan.startKg > plan.targetKg, plan.weeks > 0 else { return nil }
        let this = average(start), last = average(day(start, -7))
        let change = this.flatMap { now in last.map { now - $0 } }
        // Ukupno se zna tek kad je posle početka plana bar jednom mereno.
        let total = plan.measuredAgo.map { $0 < plan.day } == true ? plan.currentKg - plan.startKg : nil
        guard change != nil || total != nil else { return nil }
        return Weight(change: change, total: total, planned: (plan.targetKg - plan.startKg) / Double(plan.weeks))
    }

    // MARK: Tekst

    /// Red za asistenta.
    var line: String {
        var parts = items.map { "\($0.label) \($0.value) (\($0.good ? "u planu" : "ispod plana")\($0.last.map { ", nedelju pre \($0)" } ?? ""))" }
        if let weight {
            parts.append("težina " + [weight.change.map { "\(Self.kg($0)) prema nedelji pre" }, weight.total.map { "\(Self.kg($0)) od početka plana" }, "po planu \(Self.kg(weight.planned)) nedeljno"].compactMap { $0 }.joined(separator: ", "))
        }
        var text = "Nedelja \(range), \(isOver ? "gotova" : "još traje"): " + parts.joined(separator: "; ") + "."
        if let finding { text += " Najviše je kočilo: \(finding.title) \(finding.detail ?? "")" }
        return text
    }

    /// Za kopiranje.
    var plainText: String {
        ([L("Tvoja nedelja") + ", " + range, headline, finding?.title, finding?.detail].compactMap { $0 } + items.map { "\($0.label): \($0.value)" }).joined(separator: "\n")
    }

    /// „Petak i subota“, a za više od tri dana „Svaki dan“.
    static func names(_ days: [Int]) -> String {
        guard days.count <= 3 else { return L("Svaki dan") }
        let monday = HabitStore.weekStart(.now)
        let names = days.map { day(monday, $0 - 1).formatted(.dateTime.weekday(.wide).locale(Fmt.locale)) }
        let text = names.formatted(.list(type: .and).locale(Fmt.locale))
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// Jedna nedelja, izmerena: stavke, ono što koči i ponude za dogovor.
struct WeekMeasure {
    private(set) var items: [WeekReview.Item] = []
    private(set) var gaps: [(weight: Double, finding: WeekReview.Finding, changes: [WeekReview.Change])] = []

    private let days: [Date]
    private let now: Date
    private let meals: [Date: [Meal]]
    private let trained: Set<Date>
    private let steps: [Date: Double]
    private let sleep: [Date: Double]

    /// Ono što je pojedeno od 17 h do kraja dana ishrane.
    static func evening(_ meals: [Meal]) -> Int {
        meals.filter { FoodDay.isLate($0.date) || Calendar.current.component(.hour, from: $0.date) >= 17 }.totalKcal
    }

    init(_ start: Date, health: HealthStore, meals: [Meal], logs: [ExerciseLog], now: Date) {
        let end = WeekReview.day(start, 7)
        let inWeek = { (date: Date) in date >= start && date < end }
        func values(_ metric: Metric) -> [Date: Double] {
            Dictionary((health.history[metric] ?? []).filter { inWeek($0.date) }.compactMap { day in day.value.map { (day.date, $0) } }, uniquingKeysWith: { first, _ in first })
        }
        days = (0..<7).map { WeekReview.day(start, $0) }
        self.now = now
        // Dan bez upisa nije dan sa nula kalorija, pa se računaju samo dani u kojima je nešto upisano.
        self.meals = Dictionary(grouping: meals) { FoodDay.start(of: $0.date) }.filter { inWeek($0.key) }
        // Health i ono što je upisano u aplikaciji, bez duplog brojanja istog dana.
        trained = health.workoutDays.union(logs.filter { $0.setsDone > 0 }.map(\.day)).filter(inWeek)
        steps = values(.steps)
        sleep = values(.sleep)

        measureFood()
        measureTraining(readable: health.workoutsReadable)
        measureSteps()
        measureSleep()
        measureHabits(start: start)
    }

    private func bars(_ level: (Date) -> Double?, hit: (Date) -> Bool) -> [WeekReview.Finding.Bar] {
        days.map { .init(level: level($0), hit: hit($0)) }
    }

    private static func round(_ value: Double, to step: Double) -> Double { (value / step).rounded() * step }

    private static let everyDay = Array(1...7)

    // MARK: Unos

    private mutating func measureFood() {
        guard !meals.isEmpty else {
            gap(3, "log", L("Nijedan obrok nije upisan, pa se ne vidi šta koči."), nil, bars({ _ in 0 }, hit: { _ in true }), goal: false, [logChange])
            return
        }
        let goal = Double(Plan.kcalGoal)
        let kcal = meals.mapValues { Double($0.totalKcal) }
        // Sto kalorija gore-dole je u granici procene.
        let over = days.filter { (kcal[$0] ?? 0) > goal + 100 }
        items.append(.init(key: "intake", label: L("Unos u cilju"), value: "\(kcal.count - over.count) / \(kcal.count)", good: (kcal.count - over.count) * 4 >= kcal.count * 3))
        let proteinGoal = Double(Plan.proteinGoal)
        let protein = meals.mapValues { Double($0.totalProtein) }
        let average = protein.values.reduce(0, +) / Double(protein.count)
        items.append(.init(key: "protein", label: L("Proteini"), value: "\(Fmt.number(average)) g", good: average >= proteinGoal * 0.85))

        if kcal.count < 5 {
            let title = L("Obroci su upisani \(kcal.count) od 7 dana, pa se ne vidi šta koči.")
            gap(2.5, "log", title, nil, bars({ kcal[$0] == nil ? 0 : 1 }, hit: { kcal[$0] == nil }), goal: false, [logChange])
        }
        let excess = over.reduce(0) { $0 + (kcal[$1] ?? 0) - goal }
        if kcal.count >= 3, excess >= 400 {
            measureExcess(over, excess: excess, kcal: kcal, goal: goal)
        }
        if average < proteinGoal * 0.85 {
            let amount = min(proteinGoal, Self.round(average + 30, to: 10))
            gap(1.5, "protein", L("Proteina je bilo \(Fmt.number(average)) g dnevno, a cilj je \(Plan.proteinGoal)."), nil,
                bars({ day in protein[day].map { $0 / proteinGoal } }, hit: { day in protein[day].map { $0 < proteinGoal * 0.85 } ?? false }), goal: true,
                [change("protein", .protein, L("Svaki dan: bar \(Fmt.number(amount)) g proteina."), Self.everyDay, amount, was: average)])
        }
    }

    private var logChange: WeekReview.Change {
        change("log", .log, L("Svaki dan: upiši svaki obrok."), Self.everyDay, 1, was: Double(meals.count))
    }

    /// Dani preko cilja, i da li se višak vidi uveče.
    private mutating func measureExcess(_ over: [Date], excess: Double, kcal: [Date: Double], goal: Double) {
        let numbers = over.compactMap { day in days.firstIndex(of: day).map { $0 + 1 } }
        let title = over.count <= 3
            ? L("\(WeekReview.names(numbers)): \(Fmt.number(excess)) kcal preko cilja.")
            : L("Preko cilja \(over.count) od \(kcal.count) dana, ukupno \(Fmt.number(excess)) kcal.")
        let evenings = meals.mapValues { Double(Self.evening($0)) }
        func mean(_ days: [Date], _ values: [Date: Double]) -> Double? {
            let known = days.compactMap { values[$0] }
            return known.isEmpty ? nil : known.reduce(0, +) / Double(known.count)
        }
        let rest = days.filter { kcal[$0] != nil && !over.contains($0) }
        let bad = mean(over, evenings) ?? 0
        let usual = rest.count >= 2 ? mean(rest, evenings) : nil
        let average = excess / Double(over.count)
        let where_ = over.count <= 3 ? numbers : Self.everyDay

        var changes: [WeekReview.Change] = []
        var detail: String?
        // Obrazac postoji samo kad je uveče bar pola viška. Inače se ne pogađa.
        if let usual, bad - usual >= max(200, average / 2) {
            detail = L("Uveče je tada bilo oko \(Fmt.number(Self.round(bad, to: 50))) kcal, ostalim danima \(Fmt.number(Self.round(usual, to: 50))).")
            // Dovoljno malo da dan stane u cilj, ali ne ispod onoga što je ostalim danima uobičajeno, ako i to staje.
            let limit = max(400, Self.round(min(max(usual, bad - average), bad - average + 100), to: 50))
            changes.append(change("intake", .evening, L("\(WeekReview.names(where_)): uveče do \(Fmt.number(limit)) kcal."), where_, limit, was: Self.round(bad, to: 50)))
        } else {
            detail = L("Višak nije samo uveče, nego kroz ceo dan.")
        }
        changes.append(change("intake", .kcal, L("\(WeekReview.names(where_)): ceo dan do \(Fmt.number(goal)) kcal."), where_, goal, was: goal + average))
        gap(1.8 + min(1.4, excess / 1500), "intake", title, detail, bars({ day in kcal[day].map { $0 / goal } }, hit: over.contains), goal: true, changes)
    }

    // MARK: Trening, koraci, san

    private mutating func measureTraining(readable: Bool) {
        guard !trained.isEmpty || readable else { return }
        // Ko je trening izabrao kao naviku, ima svoj dogovor; ostali četiri nedeljno.
        let goal = HabitStore.shared.habits.first { $0.kind == .training }?.limit ?? 4
        items.append(.init(key: "training", label: L("Trening"), value: "\(trained.count) / \(goal)", good: trained.count >= goal))
        guard trained.count < goal else { return }
        let count = trained.count
        gap(count == 0 ? 2.9 : count == 1 ? 2.6 : 1.6, "training", L("Treninga je bilo \(count), a cilj je \(goal)."), nil,
            bars({ day in trained.contains(day) ? 1 : day > now ? nil : 0 }, hit: { !trained.contains($0) }), goal: false,
            [change("training", .training, L("Treninga bar \(count + 1), prvi do srede."), Self.everyDay, Double(count + 1), was: Double(count))])
    }

    private func average(_ values: [Date: Double]) -> Double? {
        values.count >= 3 ? values.values.reduce(0, +) / Double(values.count) : nil
    }

    private mutating func measureSteps() {
        guard let value = average(steps) else { return }
        let steps = steps
        items.append(.init(key: "steps", label: L("Koraci"), value: Fmt.number(value), good: value >= 7000))
        guard value < 7000 else { return }
        let amount = min(7000, Self.round(value + 1000, to: 500))
        gap(1.2, "steps", L("Koraka je bilo \(Fmt.number(value)) dnevno, a cilj je \(Fmt.number(7000))."), nil,
            bars({ day in steps[day].map { $0 / 7000 } }, hit: { day in steps[day].map { $0 < 7000 } ?? false }), goal: true,
            [change("steps", .steps, L("Svaki dan: bar \(Fmt.number(amount)) koraka."), Self.everyDay, amount, was: value)])
    }

    private mutating func measureSleep() {
        guard let value = average(sleep) else { return }
        let sleep = sleep
        items.append(.init(key: "sleep", label: L("San"), value: Fmt.number(value, digits: 1) + " h", good: value >= 7))
        guard value < 7 else { return }
        let amount = min(7, Self.round(value + 0.5, to: 0.5))
        gap(value < 6.3 ? 2.4 : 1.4, "sleep", L("Spavanje je bilo \(Fmt.number(value, digits: 1)) h po noći, a cilj je 7."), nil,
            bars({ day in sleep[day].map { $0 / 7 } }, hit: { day in sleep[day].map { $0 < 7 } ?? false }), goal: true,
            [change("sleep", .sleep, L("Svake noći: bar \(Fmt.number(amount, digits: 1)) h sna. Lezi pola sata ranije."), Self.everyDay, amount, was: value)])
    }

    // MARK: Navike

    /// Računaju se samo one gde se za nedelju nešto zna.
    private mutating func measureHabits(start: Date) {
        let store = HabitStore.shared
        for habit in store.habits where habit.kind != .training {
            let key = "habit:" + habit.id.uuidString
            let marks = Dictionary(uniqueKeysWithValues: days.map { ($0, store.mark(habit, on: $0)) })
            let short: Int
            let count: Int
            if habit.isKeep {
                count = store.used(habit, through: days[6])
                // Nedelja u kojoj je navika tek dodata ne računa se protiv korisnika.
                guard store.isKnown(habit), count >= habit.limit || habit.isAuto || habit.start <= start else { continue }
                items.append(.init(key: key, label: habit.name, value: "\(count) / \(habit.limit)", good: count >= habit.limit))
                short = habit.limit - count
            } else {
                let known = marks.values.filter { $0 != .none }.count
                guard known >= 3 else { continue }
                short = marks.values.filter { $0 == .miss }.count
                count = known - short
                items.append(.init(key: key, label: habit.name, value: "\(count) / \(known)", good: short == 0))
            }
            guard short > 0 else { continue }
            let title = habit.isKeep ? L("\(habit.name): \(count) od \(habit.limit) za nedelju.") : L("\(habit.name): preko dogovora, dana \(short).")
            gap(1.3 + Double(short) * 0.3, key, title, nil,
                bars({ day in
                    switch marks[day] ?? .none {
                    case .none: return nil
                    case .ok, .used: return 1
                    case .miss, .open: return 0
                    }
                }, hit: { day in marks[day] == .miss || marks[day] == .open }), goal: false,
                [change(key, .habit, L("\(habit.name): \(habit.rule)."), Self.everyDay, Double(habit.limit), was: Double(count))])
        }
    }

    // MARK: Pomoćno

    private func change(_ key: String, _ kind: WeekReview.Change.Kind, _ text: String, _ days: [Int], _ amount: Double, was: Double) -> WeekReview.Change {
        .init(key: key, kind: kind, text: text, days: days, amount: amount, was: was)
    }

    private mutating func gap(_ weight: Double, _ key: String, _ title: String, _ detail: String?, _ bars: [WeekReview.Finding.Bar], goal: Bool, _ changes: [WeekReview.Change]) {
        gaps.append((weight, .init(key: key, title: title, detail: detail, bars: bars, hasGoal: goal), changes))
    }

    /// Kako dogovor stoji po danima za koje važi. `nil` je dan koji još traje, ili za koji se ne zna.
    /// Kod broja treninga mesta ima koliko i treninga, a ne koliko i dana.
    func marks(_ change: WeekReview.Change) -> [Bool?] {
        if change.kind == .training {
            return (0..<Int(change.amount)).map { $0 < trained.count ? true : nil }
        }
        let habit = HabitStore.shared.habits.first { "habit:" + $0.id.uuidString == change.key }
        return change.days.map { number in
            let day = days[number - 1]
            // Dan ishrane traje do 04:00.
            let isDone = now >= WeekReview.day(day, 1).addingTimeInterval(Double(FoodDay.turn) * 3600)
            switch change.kind {
            case .evening, .kcal:
                guard let eaten = meals[day] else { return nil }
                let value = change.kind == .evening ? Self.evening(eaten) : eaten.totalKcal
                // Ista tolerancija kao za dan u cilju, srazmerno manja za veče.
                if Double(value) > change.amount + (change.kind == .evening ? 50 : 100) { return false }
                return isDone ? true : nil
            case .protein:
                guard let eaten = meals[day] else { return nil }
                return Double(eaten.totalProtein) >= change.amount ? true : isDone ? false : nil
            case .log:
                return meals[day] != nil ? true : isDone ? false : nil
            case .steps:
                return steps[day].flatMap { $0 >= change.amount ? true : isDone ? false : nil }
            case .sleep:
                return sleep[day].map { $0 >= change.amount - 0.1 }
            case .habit:
                switch habit.map({ HabitStore.shared.mark($0, on: day) }) ?? .none {
                case .ok, .used: return true
                case .miss, .open: return false
                case .none: return nil
                }
            case .training:
                return nil
            }
        }
    }
}

/// Dogovor za jednu nedelju: promena koju je korisnik prihvatio. Čuva se na telefonu, prati se iz onoga što je već upisano,
/// a sledeći pregled počinje time kako je prošao.
@Observable
final class WeekPacts {
    static let shared = WeekPacts()

    struct Pact: Codable, Equatable {
        /// Početak nedelje za koju dogovor važi.
        let week: Date
        let change: WeekReview.Change
        /// Šta je kočilo kad je dogovor sklopljen.
        let reason: String
    }

    private static let storeKey = "week.pacts"
    private(set) var list: [Pact] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.storeKey), let saved = try? JSONDecoder().decode([Pact].self, from: data) {
            list = saved
        }
    }

    func pact(for week: Date) -> Pact? {
        list.last { Calendar.current.isDate($0.week, inSameDayAs: week) }
    }

    /// Dogovor koji važi za dan ishrane kome trenutak pripada.
    func today(_ date: Date = .now) -> Pact? {
        let day = FoodDay.start(of: date)
        return pact(for: HabitStore.weekStart(day)).flatMap { $0.change.days.contains(HabitStore.isoWeekday(day)) ? $0 : nil }
    }

    func accept(_ pact: Pact) {
        list.removeAll { Calendar.current.isDate($0.week, inSameDayAs: pact.week) }
        list = Array((list + [pact]).suffix(12))
        save()
    }

    func remove(week: Date) {
        list.removeAll { Calendar.current.isDate($0.week, inSameDayAs: week) }
        save()
    }

    func removeAll() {
        list = []
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: Self.storeKey)
    }

    /// Red za asistenta: dogovor koji važi ove nedelje, ili onaj koji počinje u ponedeljak.
    var line: String? {
        let week = HabitStore.weekStart(.now)
        if let pact = pact(for: week) {
            return "Dogovor koji je korisnik prihvatio za ovu nedelju: \(pact.change.text) Razlog: \(pact.reason) Predlog za dan na koji se odnosi mora da stane u taj dogovor. U razgovoru ga pomeni najviše jednom dnevno, bez prekora."
        }
        return pact(for: WeekReview.day(week, 7)).map { "Dogovor koji je korisnik prihvatio od ponedeljka: \($0.change.text)" }
    }
}

/// Dogovor za danas na početnoj: šta je granica, koliko još staje i kako je išlo do sada.
struct DealNow: Equatable {
    let name: String
    let why: String
    let marks: [Bool?]

    /// Dogovor za nekoliko dana ima prednost pred predlogom tih dana. Dogovor za svaki dan javi se samo ujutru, a za san uveče.
    @MainActor
    static func current(health: HealthStore, meals: [Meal], logs: [ExerciseLog], now: Date = .now) -> DealNow? {
        guard let pact = WeekPacts.shared.today(now) else { return nil }
        let change = pact.change
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        let minute = (parts.hour ?? 12) * 60 + (parts.minute ?? 0)
        let isMorning = minute >= 5 * 60 && minute < 11 * 60
        let isLate = minute >= Evening.begins || minute < 5 * 60
        let day = FoodDay.start(of: now)
        let eaten = meals.filter { FoodDay.start(of: $0.date) == day }
        let marks = WeekMeasure(pact.week, health: health, meals: meals, logs: logs, now: now).marks(change)
        let left = max(0, Plan.kcalGoal - eaten.totalKcal)

        switch change.kind {
        case .evening:
            // Od podneva se vidi šta večeras staje, da i ručak može da se uklopi.
            guard minute >= 12 * 60, !isLate else { return nil }
            let evening = WeekMeasure.evening(eaten)
            // Kad je do cilja za danas ostalo manje od dogovora, važi taj manji broj, ali nikad ispod 400: preskočena večera nije cilj.
            let isTight = evening == 0 && Double(left) < change.amount
            let limit = isTight ? max(400, (Double(left) / 50).rounded(.down) * 50) : change.amount
            let room = Int(limit) - evening
            // Kad je preko, nema prekora: vraća se običan predlog, a dan ostaje prazan u pregledu.
            guard room > -50 else { return nil }
            let name = evening == 0 ? L("Večeras: do \(Fmt.number(limit)) kcal") : room > 0 ? L("Večeras još \(Fmt.number(room)) kcal") : L("Dogovor za večeras je popunjen")
            return DealNow(name: name, why: isTight ? L("Toliko ostaje za danas. Prošle nedelje je uveče bilo oko \(Fmt.number(change.was)).") : L("Prošle nedelje je uveče bilo oko \(Fmt.number(change.was)). Za danas ostaje \(Fmt.number(left)) kcal."), marks: marks)
        case .kcal:
            guard !isLate, eaten.totalKcal <= Plan.kcalGoal + 100 else { return nil }
            return DealNow(name: L("Danas: do \(Fmt.number(change.amount)) kcal"), why: L("Prošle nedelje je bilo oko \(Fmt.number((change.was / 50).rounded() * 50)). Za danas ostaje \(Fmt.number(left)) kcal."), marks: marks)
        case .sleep:
            guard isLate else { return nil }
        case .training:
            guard isMorning, marks.contains(where: { $0 != true }) else { return nil }
        case .habit:
            // Navika već ima svoju pločicu i svoj podsetnik.
            return nil
        case .protein, .steps, .log:
            guard isMorning else { return nil }
        }
        return DealNow(name: change.text, why: pact.reason, marks: marks)
    }
}
