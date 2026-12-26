import Foundation

/// Današnji unos koji aplikacija ostavlja vidžetu. Samo zbirovi: bez naziva obroka i bez podataka iz Apple Health-a.
struct DaySnapshot: Codable, Equatable {
    /// Početak dana kome brojevi pripadaju, u sekundama od 1970.
    var day: Double
    var eaten: Int
    var goal: Int
    var protein: Int
    var proteinGoal: Int
    /// Jezik aplikacije, da vidžet piše isto.
    var language: String

    static let group = "group.me.workfreak.app"
    private static let key = "day.snapshot"

    static func read() -> DaySnapshot? {
        guard let data = UserDefaults(suiteName: group)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(DaySnapshot.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: Self.group)?.set(data, forKey: Self.key)
    }

    /// Isti cilj, a unos od nule: tako vidžet izgleda posle ponoći dok se aplikacija ne otvori.
    func at(_ date: Date) -> DaySnapshot {
        let start = Calendar.current.startOfDay(for: date).timeIntervalSince1970
        guard start != day else { return self }
        var next = self
        next.day = start
        next.eaten = 0
        next.protein = 0
        return next
    }

    /// Cilj još nije poznat: aplikacija ništa nije upisala, pa vidžet crta crtice umesto izmišljenih brojeva.
    var isEmpty: Bool { goal <= 0 }

    var left: Int { goal - eaten }
    var proteinLeft: Int { max(0, proteinGoal - protein) }
    var fraction: Double { goal > 0 ? min(1, max(0, Double(eaten) / Double(goal))) : 0 }
}
