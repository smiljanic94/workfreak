import Foundation

/// Gde je korisnik na putu do ciljne težine. Računa telefon, a asistent dobija gotovu ocenu.
struct PlanProgress: Equatable {
    enum State: Equatable {
        /// Prvih deset dana: voda i so nose više od samog plana.
        case early
        /// Nema merenja u poslednjih deset dana.
        case unmeasured(days: Int)
        case onPlan
        /// Koliko je kilograma teži, odnosno lakši, nego što bi po planu danas bio.
        case behind(Double)
        case ahead(Double)
        case reached
        case expired
    }

    var startKg: Double
    var targetKg: Double
    var weeks: Int
    /// Dana od početka plana.
    var day: Int
    var currentKg: Double
    /// Dana od poslednjeg merenja; `nil` kad se ne zna kad je mereno.
    var measuredAgo: Int?

    /// Težina od jutra do jutra šeta i po kilogram, pa se manja razlika ne računa.
    static let tolerance = 1.0

    var week: Int { min(weeks, day / 7 + 1) }

    /// Koliko je po ravnoj putanji trebalo da bude na dan poslednjeg merenja. Staro merenje se ne poredi sa današnjim danom,
    /// jer bi onda i neko ko je tačno po planu izgledao kao da zaostaje.
    var plannedKg: Double {
        let measured = max(0, day - (measuredAgo ?? 0))
        let part = weeks > 0 ? min(1, Double(measured) / Double(weeks * 7)) : 1
        return startKg - (startKg - targetKg) * part
    }

    var state: State {
        if currentKg <= targetKg { return .reached }
        if day > weeks * 7 { return .expired }
        if let measuredAgo, measuredAgo > 10 { return .unmeasured(days: measuredAgo) }
        if day < 10 { return .early }
        // Kad se ne zna kad je mereno, težina je ona sa početka: po njoj se tempo ne može oceniti.
        guard measuredAgo != nil else { return .unmeasured(days: day) }
        let gap = currentKg - plannedKg
        if gap > Self.tolerance { return .behind(gap) }
        return gap < -Self.tolerance ? .ahead(-gap) : .onPlan
    }

    /// Red za asistenta.
    var line: String {
        let kg = { (value: Double) in Fmt.number(value, digits: 1) }
        var text = "Cilj: sa \(kg(startKg)) na \(kg(targetKg)) kg. Nedelja \(week) od \(weeks), sada \(kg(currentKg)) kg"
        if let measuredAgo { text += measuredAgo == 0 ? " (mereno danas)" : " (mereno pre \(measuredAgo) dana)" }
        text += ". "
        switch state {
        case .early: return text + "Prerano je za ocenu tempa."
        case .unmeasured(let days): return text + "Tempo se ne zna: nije se izmerio \(days) dana."
        case .onPlan: return text + "Tempo je po planu."
        case .behind(let gap): return text + "Po planu je na dan merenja trebalo da bude na \(kg(plannedKg)) kg: zaostaje \(kg(gap)) kg."
        case .ahead(let gap): return text + "Po planu je na dan merenja trebalo da bude na \(kg(plannedKg)) kg: ispred je \(kg(gap)) kg."
        case .reached: return text + "Cilj je dostignut: sada se težina čuva, a ne skida."
        case .expired: return text + "Rok je prošao. Predloži da u Nalogu postavi nov rok, bez prekora."
        }
    }

    /// Pravilo za asistenta, isto u razgovoru i u predlogu na početnoj.
    static let rule = """
    Glavni posao ti je da korisnika držiš na putu do cilja i do njegovih navika. U podacima piše koja je nedelja plana i da li je tempo dobar; tu ocenu ne izvodi sam. \
    Ako piše da je prerano ili da se tempo ne zna, ne tvrdi ni da zaostaje ni da je ispred. \
    Kad zaostaje, izaberi jednu stvar koja najviše drži plan: upis svakog obroka, protein, koraci ili san. Nikad manji unos od plana ni dodatan trening. \
    Kad je ispred, ne predlaži strože.
    """
}

extension PlanProgress {
    /// Početak plana. Čuva se odvojeno od težine u profilu, jer se ona menja sa svakim merenjem.
    private enum Key {
        static let day = "plan.begin.day"
        static let kg = "plan.begin.kg"
        static let target = "plan.begin.target"
        static let weeks = "plan.begin.weeks"
        /// Plan koji je važio pre današnje izmene, istim redom: dan, težina, cilj i rok.
        static let before = "plan.begin.before"
    }

    static let keys = [Key.day, Key.kg, Key.target, Key.weeks, Key.before]

    /// Kada je plan počeo; `nil` dok nije.
    static var began: Date? {
        let day = UserDefaults.standard.double(forKey: Key.day)
        return day > 0 ? Date(timeIntervalSince1970: day) : nil
    }

    static var beganKg: Double? { UserDefaults.standard.object(forKey: Key.kg) as? Double }

    /// Plan traje od ranije, pa manja težina znači napredak, a ne pogrešan cilj.
    static var isRunning: Bool { began.map { $0 < Calendar.current.startOfDay(for: .now) } ?? false }

    /// Nov cilj ili nov rok počinju nov plan, od danas i od sadašnje težine. Samo nova težina ga ne pomera,
    /// osim na dan kada je počeo: tada je to ispravka. Ko istog dana vrati stari cilj i rok, nastavlja stari plan.
    static func markStart() {
        let defaults = UserDefaults.standard
        let target = Plan.targetWeight, weeks = Plan.weeks
        let same = began != nil && defaults.double(forKey: Key.target) == target && defaults.integer(forKey: Key.weeks) == weeks
        if same {
            if !isRunning { defaults.set(Plan.startWeight, forKey: Key.kg) }
            return
        }
        if isRunning, let began, let beganKg {
            defaults.set([began.timeIntervalSince1970, beganKg, defaults.double(forKey: Key.target), Double(defaults.integer(forKey: Key.weeks))], forKey: Key.before)
        }
        var next = [Calendar.current.startOfDay(for: .now).timeIntervalSince1970, Plan.startWeight, target, Double(weeks)]
        if let before = defaults.array(forKey: Key.before) as? [Double], before.count == 4, before[2] == target, before[3] == Double(weeks), !isRunning {
            next = before
            defaults.removeObject(forKey: Key.before)
        }
        defaults.set(next[0], forKey: Key.day)
        defaults.set(next[1], forKey: Key.kg)
        defaults.set(target, forKey: Key.target)
        defaults.set(weeks, forKey: Key.weeks)
    }

    /// Današnje stanje. `measuredAt` je poslednje merenje iz Apple Health-a.
    static func now(health: Double?, measuredAt: Date?) -> PlanProgress? {
        guard let began, let beganKg else { return nil }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let days = { (date: Date) in max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? 0) }
        let setAt = UserDefaults.standard.double(forKey: WeightSync.dateKey)
        let entered = setAt > 0 ? Date(timeIntervalSince1970: setAt) : nil
        return PlanProgress(
            startKg: beganKg,
            targetKg: Plan.targetWeight,
            weeks: Plan.weeks,
            day: days(began),
            currentKg: WeightSync.current(health: health, measuredAt: measuredAt),
            measuredAgo: [entered, measuredAt].compactMap { $0 }.max().map(days)
        )
    }
}

/// Kada se veče zatvara. Ko je leganje izabrao kao naviku, ima svoje vreme; ostali 23:00.
enum Evening {
    /// Ekrani se gase pola sata pre leganja. U minutima od ponoći; posle ponoći je preko 1440.
    static var screensOff: Int {
        HabitStore.shared.habits.first { $0.kind == .bed }.map { $0.bedMinute - 30 } ?? 23 * 60
    }

    static var clock: String { Habit.clock(screensOff) }

    /// Dokle se traže slobodni termini: do gašenja ekrana, a najkasnije do 23:00.
    static var slotsEnd: Int { min(23 * 60, screensOff) }

    /// Od kada važi večernji predlog: sat i po pre gašenja ekrana, najkasnije u 21:30.
    static var begins: Int { min(21 * 60 + 30, screensOff - 90) }

    /// Podsetnik ide pola sata ranije, ali nikad posle 22:30: posle 23:00 je tišina.
    static var reminder: Int { min(22 * 60 + 30, screensOff - 30) }
}
