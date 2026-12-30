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
        /// Cilj nije ispod težine sa kojom je plan počeo, pa nema šta da se skida.
        case noGoal
        /// Korisnik čuva težinu i ona stoji.
        case holding
        /// Čuva težinu, a za toliko je teži, odnosno lakši kad je broj manji od nule.
        case drifted(Double)
    }

    var startKg: Double
    var targetKg: Double
    var weeks: Int
    /// Dana od početka plana.
    var day: Int
    var currentKg: Double
    /// Dana od poslednjeg merenja; `nil` kad se ne zna kad je mereno.
    var measuredAgo: Int?
    /// Težina se čuva; `targetKg` je onda ta težina.
    var maintain = false

    /// Težina od jutra do jutra šeta i po kilogram, pa se manja razlika ne računa.
    static let tolerance = 1.0
    /// Kad se težina čuva, tek ovolika razlika nešto znači.
    static let drift = 2.0

    var week: Int { min(weeks, day / 7 + 1) }

    /// Koliko je po ravnoj putanji trebalo da bude na dan poslednjeg merenja. Staro merenje se ne poredi sa današnjim danom,
    /// jer bi onda i neko ko je tačno po planu izgledao kao da zaostaje.
    var plannedKg: Double {
        let measured = max(0, day - (measuredAgo ?? 0))
        let part = weeks > 0 ? min(1, Double(measured) / Double(weeks * 7)) : 1
        return startKg - (startKg - targetKg) * part
    }

    var state: State {
        if maintain {
            if let measuredAgo, measuredAgo > 30 { return .unmeasured(days: measuredAgo) }
            let gap = currentKg - targetKg
            return abs(gap) > Self.drift ? .drifted(gap) : .holding
        }
        if startKg <= targetKg { return .noGoal }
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
        var text = maintain
            ? "Cilj: čuva težinu oko \(kg(targetKg)) kg. Sada \(kg(currentKg)) kg"
            : "Cilj: sa \(kg(startKg)) na \(kg(targetKg)) kg. Nedelja \(week) od \(weeks), sada \(kg(currentKg)) kg"
        if let measuredAgo { text += measuredAgo == 0 ? " (mereno danas)" : " (mereno pre \(measuredAgo) dana)" }
        text += ". "
        switch state {
        case .holding: return text + "Težina stoji."
        case .drifted(let gap): return text + "Od težine koju čuva je \(gap > 0 ? "teži" : "lakši") \(kg(abs(gap))) kg."
        case .early: return text + "Prerano je za ocenu tempa."
        case .unmeasured(let days): return text + "Tempo se ne zna: nije se izmerio \(days) dana."
        case .onPlan: return text + "Tempo je po planu."
        case .behind(let gap): return text + "Po planu je na dan merenja trebalo da bude na \(kg(plannedKg)) kg: zaostaje \(kg(gap)) kg."
        case .ahead(let gap): return text + "Po planu je na dan merenja trebalo da bude na \(kg(plannedKg)) kg: ispred je \(kg(gap)) kg."
        case .reached: return text + "Cilj je dostignut: sada se težina čuva, a ne skida."
        case .noGoal: return text + "Cilj nije ispod težine sa kojom je plan počeo, pa se tempo ne ocenjuje. Predloži da u Nalogu proveri težinu i cilj."
        case .expired: return text + "Rok je prošao. Predloži da u Nalogu postavi nov rok, bez prekora."
        }
    }

    /// Pravilo za asistenta, isto u razgovoru i u predlogu na početnoj.
    static let rule = """
    Glavni posao ti je da korisnika držiš na putu do cilja i do njegovih navika. U podacima piše koja je nedelja plana i da li je tempo dobar; tu ocenu ne izvodi sam. \
    Ako piše da je prerano ili da se tempo ne zna, ne tvrdi ni da zaostaje ni da je ispred. \
    Kad zaostaje, izaberi jednu stvar koja najviše drži plan: upis svakog obroka, protein, koraci ili san. Nikad manji unos od plana ni dodatan trening. \
    Kad je ispred, ne predlaži strože. Kad čuva težinu, ne predlaži mršavljenje ni manji unos od plana, osim ako to sam traži.
    """
}

extension PlanProgress {
    /// Početak plana. Čuva se odvojeno od težine u profilu, jer se ona menja sa svakim merenjem.
    private enum Key {
        static let day = "plan.begin.day"
        static let kg = PlanProgress.beganKgKey
        static let target = "plan.begin.target"
        static let weeks = "plan.begin.weeks"
        /// Plan koji je važio pre današnje izmene, istim redom: dan, težina, cilj i rok.
        static let before = "plan.begin.before"
    }

    /// Čita ga i ekran cilja, da se brojevi osveže kad počne nov plan.
    static let beganKgKey = "plan.begin.kg"

    static let keys = [Key.day, Key.kg, Key.target, Key.weeks, Key.before]

    /// Kada je plan počeo; `nil` dok nije.
    static var began: Date? {
        let day = UserDefaults.standard.double(forKey: Key.day)
        return day > 0 ? Date(timeIntervalSince1970: day) : nil
    }

    static var beganKg: Double? { UserDefaults.standard.object(forKey: Key.kg) as? Double }

    private static var today: Double { Calendar.current.startOfDay(for: .now).timeIntervalSince1970 }

    /// Može li se od početne težine za toliko dana stići do ove: tri kilograma zbog vode i još 1,75 kg nedeljno.
    /// Veća razlika je ispravka pogrešnog unosa, a ne napredak.
    private static func fits(_ kg: Double, day: Double, from start: Double) -> Bool {
        let days = max(0, (today - day) / 86400)
        return abs(kg - start) <= 3 + 0.25 * days
    }

    /// Plan traje od ranije i ova težina je na njegovom putu. Tada ni težina ispod cilja ne pomera cilj: on je dostignut.
    static func isProgress(_ kg: Double) -> Bool {
        guard let began, let beganKg, began.timeIntervalSince1970 < today else { return false }
        return fits(kg, day: began.timeIntervalSince1970, from: beganKg)
    }

    /// Usklađuje početak plana sa sačuvanom težinom, ciljem i rokom. Zove se posle svake njihove promene.
    /// - Nov cilj ili rok, i težina do koje se nije moglo stići, počinju nov plan od danas.
    /// - Na dan početka nova težina ispravlja početnu.
    /// - Ko istog dana vrati staro, nastavlja plan koji je pre toga trajao.
    static func markStart() {
        let defaults = UserDefaults.standard
        // Ko čuva težinu sa kojom je počeo, tome ispravka pogrešnog unosa pomera i nju. Težina koju je sam naveo ostaje.
        if Plan.maintains, Plan.targetWeight == beganKg, !isProgress(Plan.startWeight) { defaults.set(Plan.startWeight, forKey: "profile.target") }
        let kg = Plan.startWeight, target = Plan.targetWeight, weeks = Double(Plan.weeks)
        func save(_ plan: [Double]) {
            defaults.set(plan[0], forKey: Key.day)
            defaults.set(plan[1], forKey: Key.kg)
            defaults.set(plan[2], forKey: Key.target)
            defaults.set(Int(plan[3]), forKey: Key.weeks)
        }
        guard let began, let beganKg else { return save([today, kg, target, weeks]) }
        let now = [began.timeIntervalSince1970, beganKg, defaults.double(forKey: Key.target), Double(defaults.integer(forKey: Key.weeks))]
        if now[0] < today {
            if now[2] == target, now[3] == weeks, fits(kg, day: now[0], from: now[1]) { return }
            defaults.set(now, forKey: Key.before)
        } else if let before = defaults.array(forKey: Key.before) as? [Double], before.count == 4,
                  before[2] == target, before[3] == weeks, fits(kg, day: before[0], from: before[1]) {
            defaults.removeObject(forKey: Key.before)
            return save(before)
        }
        save([today, kg, target, weeks])
    }

    /// Ranije se ponuđeni brojevi nisu čuvali ako ih korisnik ne promeni. Vraća ih iz zapisa o početku plana, da njegov plan ostane isti.
    /// Zove se pre svega što čita profil. Visina se u tom zapisu ne čuva.
    static func restoreProfile() {
        let defaults = UserDefaults.standard
        guard began != nil else { return }
        for (key, saved) in [(WeightSync.weightKey, Key.kg), ("profile.target", Key.target), ("profile.weeks", Key.weeks)]
        where defaults.object(forKey: key) == nil {
            if let value = defaults.object(forKey: saved) { defaults.set(value, forKey: key) }
        }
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
            measuredAgo: [entered, measuredAt].compactMap { $0 }.max().map(days),
            maintain: Plan.maintains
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
