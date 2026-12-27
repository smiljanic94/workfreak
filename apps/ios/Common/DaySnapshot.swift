import Foundation

/// Dan ishrane traje do 04:00. Ko večeru upiše posle ponoći, upisuje je u dan koji se završava, a ne u sutrašnji.
enum FoodDay {
    static let turn = 4

    /// Ponoć kojom je počeo dan kome trenutak pripada.
    static func start(of date: Date) -> Date {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        guard isLate(date) else { return day }
        return calendar.date(byAdding: .day, value: -1, to: day) ?? day.addingTimeInterval(-86400)
    }

    /// Posle ponoći, a dan ishrane još traje.
    static func isLate(_ date: Date) -> Bool {
        Calendar.current.component(.hour, from: date) < turn
    }

    /// Od kada do kada se obroci računaju u taj dan. `day` je njegova ponoć.
    static func range(_ day: Date) -> Range<Date> {
        let calendar = Calendar.current
        let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400)
        let turned = { (date: Date) in calendar.date(bySettingHour: turn, minute: 0, second: 0, of: date) ?? date.addingTimeInterval(Double(turn) * 3600) }
        return turned(day)..<turned(next)
    }

    /// Vreme koje se upisuje uz obrok za taj dan: sada ako dan još traje. Za raniji se vreme ne zna, pa stoji podne.
    static func moment(on day: Date, now: Date = .now) -> Date {
        guard day != start(of: now) else { return now }
        return Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day.addingTimeInterval(12 * 3600)
    }

    /// Kada počinje sledeći dan ishrane.
    static func next(after date: Date) -> Date { range(start(of: date)).upperBound }
}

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

    /// Isti cilj, a unos od nule: tako vidžet izgleda u novom danu ishrane dok se aplikacija ne otvori.
    func at(_ date: Date) -> DaySnapshot {
        let start = FoodDay.start(of: date).timeIntervalSince1970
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
