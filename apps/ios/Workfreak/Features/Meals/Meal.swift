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
    private static func stored(_ key: String, fallback: Double) -> Double {
        let value = UserDefaults.standard.double(forKey: key)
        return value > 0 ? value : fallback
    }

    static var kcalGoal: Int { Int(stored("plan.kcal", fallback: 2300)) }
    static var proteinGoal: Int { Int(stored("plan.protein", fallback: 200)) }
    static var startWeight: Double { stored("profile.weight", fallback: 130) }
    static var targetWeight: Double { stored("profile.target", fallback: 115) }
    static var weeks: Int { Int(stored("profile.weeks", fallback: 13)) }

    /// Računica sa platna: 2.300 kcal odgovara tempu od 15 kg za 13 nedelja, a svaki kilogram nedeljno više ili manje pomera unos za 1.100 kcal.
    static func compute(start: Double, target: Double, weeks: Int) -> (kcal: Int, protein: Int, rate: Double) {
        let drop = max(0, start - target)
        let rate = weeks > 0 ? drop / Double(weeks) : 0
        let raw = 2300 + (15.0 / 13.0 - rate) * 1100
        let kcal = min(3200, max(1500, Int((raw / 50).rounded()) * 50))
        let protein = Int((target * 1.75 / 5).rounded()) * 5
        return (kcal, protein, rate)
    }

    /// Preračunava plan iz sačuvane težine, cilja i roka.
    static func refresh() {
        save(start: startWeight, target: targetWeight, weeks: weeks)
        PlanProgress.markStart()
    }

    static func save(start: Double, target: Double, weeks: Int) {
        let plan = compute(start: start, target: target, weeks: weeks)
        UserDefaults.standard.set(plan.kcal, forKey: "plan.kcal")
        UserDefaults.standard.set(plan.protein, forKey: "plan.protein")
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
