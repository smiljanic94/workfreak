import Foundation
import SwiftData

/// Jedan unet obrok. Vrednosti su za ono što je pojedeno: porcija je već uračunata.
@Model
final class Meal {
    var date: Date = Date.now
    var name: String = ""
    var kcal: Int = 0
    var protein: Int = 0
    var carbs: Int = 0
    var fat: Int = 0
    var fromPhoto: Bool = false
    /// Stalna oznaka obroka za agente na računaru. Prazna dok se obrok prvi put ne podeli.
    var uid: String = ""

    /// Obroci poslednjih pet nedelja. Početna, asistent i pratioci ne gledaju dalje, pa se cela istorija ne učitava pri svakom upisu.
    static var recent: Predicate<Meal> {
        let from = Date.fiveWeeksAgo
        return #Predicate { $0.date >= from }
    }

    init(date: Date = Date.now, name: String, kcal: Int, protein: Int, carbs: Int, fat: Int, fromPhoto: Bool) {
        self.date = date
        self.name = name
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.fromPhoto = fromPhoto
    }
}

/// Ciljevi i plan. Postavljaju se pri prvom pokretanju; dok ih nema, važe brojevi iz početnog plana.
enum Plan {
    /// Brojevi pre nego što korisnik unese svoje. `kcal` i `protein` su ono što `compute` da za ostale.
    enum Defaults {
        static let weight = 80.0
        static let height = 175
        static let target = 75.0
        static let weeks = 13
        static let kcal = 2200
        static let protein = 130
    }

    private static func stored(_ key: String, fallback: Double) -> Double {
        let value = UserDefaults.standard.double(forKey: key)
        return value > 0 ? value : fallback
    }

    static var kcalGoal: Int { Int(stored("plan.kcal", fallback: Double(Defaults.kcal))) }
    static var proteinGoal: Int { Int(stored("plan.protein", fallback: Double(Defaults.protein))) }
    static var startWeight: Double { stored("profile.weight", fallback: Defaults.weight) }
    static var targetWeight: Double { stored("profile.target", fallback: Defaults.target) }
    static var weeks: Int { Int(stored("profile.weeks", fallback: Double(Defaults.weeks))) }

    static let maintainKey = "profile.maintain"
    /// Korisnik ne mršavi, nego čuva težinu. Tada je `targetWeight` težina koju čuva, a rok ne važi.
    static var maintains: Bool { UserDefaults.standard.bool(forKey: maintainKey) }

    /// Kako se cilj kaže asistentu.
    static var goalLine: String {
        let kg = Fmt.number(targetWeight, digits: 1)
        return maintains ? "Korisnik čuva težinu oko \(kg) kg i ne mršavi." : "Korisnik skida kilažu do \(kg) kg."
    }

    static var height: Int { Int(stored("profile.height", fallback: Double(Defaults.height))) }
    /// „m“, „z“ ili prazno kad korisnik nije rekao.
    static var sex: String { UserDefaults.standard.string(forKey: "profile.sex") ?? "" }
    /// Godine, ako ih je korisnik uneo. Čuva se godina rođenja, da broj ne zastari.
    static var age: Int? {
        let born = UserDefaults.standard.integer(forKey: "profile.birthYear")
        return born > 0 ? Calendar.current.component(.year, from: .now) - born : nil
    }

    /// Brojevi koji slede iz profila i cilja.
    struct Numbers: Equatable {
        /// Unos na dan treninga; na dan odmora je `restCut` manji.
        var kcal: Int
        var protein: Int
        /// Kilograma nedeljno, po cilju i roku.
        var rate: Double
        /// Rok traži manje od `lowest`, pa je unos stao tu i rok se ne stiže.
        var capped: Bool
        /// Unos je ispod `least` bar na dan odmora. Plan ostaje takav, uz upozorenje.
        var low: Bool
        /// Dotle plan ide na dan odmora dok korisnik ne potvrdi da ga prati lekar.
        var safe: Int
        /// Rok traži manje od `safe`, a potvrde nema, pa je unos stao tu.
        var held: Bool
    }

    /// Koliko se manje jede na dan odmora.
    static let restCut = 200

    static let doctorKey = "profile.doctor"
    /// Korisnik je potvrdio da ga prati lekar, pa plan sme ispod `least`. To menja samo on, a ne asistent.
    static var withDoctor: Bool { UserDefaults.standard.bool(forKey: doctorKey) }

    /// Ispod ovoga se jede samo uz lekara, pa plan tu čeka potvrdu. Bez podatka o polu važi viša granica.
    static func least(sex: String) -> Int { sex == "z" ? 1200 : 1500 }

    /// Ispod ovoga računica ne ide ni uz potvrdu.
    static let lowest = 800

    /// Najmanja zdrava težina za visinu: indeks telesne mase 18,5.
    static func healthyKg(height: Int) -> Double { 18.5 * Double(height * height) / 10_000 }

    /// Potrošnja u mirovanju po Mifflinu i St. Jeoru, puta 1,55 za četiri treninga i oko 7.000 koraka, manje ono što rok traži.
    /// Kilogram nedeljno je 1.100 kcal na dan. Bez pola se uzima sredina, a bez godina 35.
    /// - Parameters:
    ///   - start: težina sa kojom je plan počeo. Tempo se računa od nje: kad bi se računao od sadašnje, plan bi popuštao sa svakim skinutim kilogramom.
    ///   - now: sadašnja težina, po kojoj se računa potrošnja.
    ///   - maintain: težina se čuva, pa manjka nema, a potrošnja se računa od težine koja se čuva.
    ///   - doctor: korisnik je potvrdio da ga prati lekar.
    static func compute(start: Double, now: Double, target: Double, weeks: Int, height: Int, sex: String, age: Int?, maintain: Bool = false, doctor: Bool) -> Numbers {
        let now = maintain ? target : now
        // Manjak ne vodi ispod zdrave težine, ni kad je cilj niži.
        let end = max(target, healthyKg(height: height))
        let drop = maintain || now <= end ? 0 : max(0, start - end)
        let rate = weeks > 0 ? drop / Double(weeks) : 0
        let resting = 10 * now + 6.25 * Double(height) - 5 * Double(age ?? 35) + (sex == "m" ? 5 : sex == "z" ? -161 : -78)
        // Prosek nedelje sa četiri dana treninga i tri dana odmora mora da bude ono što je izračunato.
        let need = resting * 1.55 + Double(restCut) * 3 / 7
        let raw = need - rate * 1100
        func rounded(_ kcal: Double) -> Int { Int((kcal / 50).rounded()) * 50 }
        // Ko i bez manjka troši manje od `least`, ne dobija više nego što troši.
        let safe = max(lowest, min(least(sex: sex), rounded(need) - restCut))
        let held = !doctor && rate > 0 && rounded(raw) - restCut < safe
        let floor = (held ? safe : lowest) + restCut
        // Gornja granica čuva mršavljenje od prevelikog plana. Ko čuva težinu, jede koliko troši.
        let kcal = min(maintain ? 4500 : 3200, max(floor, rounded(raw)))
        let protein = Int((target * 1.75 / 5).rounded()) * 5
        return Numbers(kcal: kcal, protein: protein, rate: rate, capped: raw < Double(lowest + restCut) - 25, low: kcal - restCut < least(sex: sex), safe: safe, held: held)
    }

    /// Plan iz onoga što je sačuvano.
    static var numbers: Numbers {
        compute(start: PlanProgress.beganKg ?? startWeight, now: startWeight, target: targetWeight, weeks: weeks, height: height, sex: sex, age: age, maintain: maintains, doctor: withDoctor)
    }

    /// Preračunava plan iz sačuvanog profila, cilja i roka. Početak se usklađuje prvi, jer se tempo računa od njega.
    static func refresh() {
        PlanProgress.markStart()
        let plan = numbers
        UserDefaults.standard.set(plan.kcal, forKey: "plan.kcal")
        UserDefaults.standard.set(plan.protein, forKey: "plan.protein")
        UserDefaults.standard.set(startWeight <= deficitEnd, forKey: reachedKey)
    }

    /// Pamti profil i kad je korisnik ostavio ponuđene brojeve, da kasnija promena `Defaults` ne promeni njegov plan.
    static func keep() {
        let defaults = UserDefaults.standard
        defaults.set(startWeight, forKey: WeightSync.weightKey)
        defaults.set(targetWeight, forKey: "profile.target")
        defaults.set(weeks, forKey: "profile.weeks")
        defaults.set(height, forKey: "profile.height")
    }

    static let reachedKey = "plan.reached"

    /// Težina na kojoj manjak prestaje: cilj, ili najmanja zdrava težina ako je cilj ispod nje.
    private static var deficitEnd: Double { max(targetWeight, healthyKg(height: height)) }

    /// Novo merenje ne menja kalorije, osim kad se cilj dostigne: tada manjak prestaje. Vraća se tek dva kilograma iznad cilja, da ga voda ne pali i gasi.
    static func follow() {
        // Ko čuva težinu, dobija plan po njoj, a ne po merenju: nema više hrane zato što se ugojio, a ispravka unosa važi odmah.
        guard !maintains else { return refresh() }
        let over = startWeight - deficitEnd
        guard UserDefaults.standard.bool(forKey: reachedKey) ? over > 2 : over <= 0 else { return }
        refresh()
    }

    /// Računica do verzije 2 nije gledala visinu, pol ni potrošnju, pa su lakši dobijali previše kalorija. Ko ima takav plan, dobija nov, jednom.
    /// Zove se pre čitanja Health-a i posle njega: `done` tek kad je i poslednje merenje uzeto u obzir.
    static func upgrade(done: Bool) {
        // Plan sačuvan pre nego što je potvrda uvedena ne ostaje ispod granice.
        if numbers.held, kcalGoal < numbers.kcal { refresh() }
        let key = "plan.formula"
        guard UserDefaults.standard.integer(forKey: key) < 2 else { return }
        refresh()
        if done { UserDefaults.standard.set(2, forKey: key) }
    }
}

extension Date {
    /// Početak dana pre pet nedelja: pokriva današnji dan, sedam dana i pregled prošle nedelje.
    static var fiveWeeksAgo: Date {
        let today = Calendar.current.startOfDay(for: .now)
        return Calendar.current.date(byAdding: .day, value: -35, to: today) ?? today.addingTimeInterval(-35 * 86400)
    }
}

extension Array where Element == Meal {
    /// Obroci uneti danas, od prvog ka poslednjem. Dan traje do 04:00.
    var eatenToday: [Meal] { eaten(on: FoodDay.start(of: .now)) }

    /// Obroci jednog dana ishrane; `day` je njegova ponoć.
    func eaten(on day: Date) -> [Meal] {
        // Granice dana se računaju jednom, ne za svaki obrok.
        let range = FoodDay.range(day)
        return filter { range.contains($0.date) }.sorted { $0.date < $1.date }
    }

    /// Obroci koje asistent menja po rednom broju: prvo današnji, pa prethodni dan.
    var numbered: (today: [Meal], before: [Meal]) {
        let day = FoodDay.start(of: .now)
        let before = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day.addingTimeInterval(-86400)
        return (eaten(on: day), eaten(on: before))
    }

    var totalKcal: Int { reduce(0) { $0 + $1.kcal } }
    var totalProtein: Int { reduce(0) { $0 + $1.protein } }
    var totalCarbs: Int { reduce(0) { $0 + $1.carbs } }
    var totalFat: Int { reduce(0) { $0 + $1.fat } }
}
