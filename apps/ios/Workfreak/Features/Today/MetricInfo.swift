import SwiftUI

/// Kako se svaki broj zove, crta i ispisuje.
extension Metric {
    var title: String {
        switch self {
        case .steps: return L("Koraci")
        case .burn: return L("Potrošnja")
        case .weight: return L("Težina")
        case .restingHR: return L("Puls u mirovanju")
        case .sleep: return L("San")
        case .walk: return L("Šetnja")
        }
    }

    var symbol: String {
        switch self {
        case .steps: return "shoeprints.fill"
        case .burn: return "bolt.fill"
        case .weight: return "scalemass"
        case .restingHR: return "heart"
        case .sleep: return "moon"
        case .walk: return "figure.walk"
        }
    }

    var tint: Color {
        switch self {
        case .steps, .burn: return Theme.peach
        case .weight: return Theme.sky
        case .restingHR: return Theme.card
        case .sleep: return Theme.sage
        case .walk: return Theme.butter
        }
    }

    /// Boja stubića i značke. Bela kockica na beloj kartici se ne bi videla.
    var barTint: Color {
        self == .restingHR ? Theme.peach : tint
    }

    var unit: String {
        switch self {
        case .steps: return ""
        case .walk: return "min"
        case .burn: return "kcal"
        case .weight: return "kg"
        case .restingHR: return L("otk/min")
        case .sleep: return "h"
        }
    }

    /// Jedinica na kockici, gde nema mesta za „otk/min“.
    var shortUnit: String { self == .restingHR ? L("otk") : unit }

    /// Broj decimala u prikazu.
    var digits: Int {
        switch self {
        case .weight, .sleep: return 1
        default: return 0
        }
    }

    /// Stubići kreću od nule za zbirove, a od donje granice za težinu, puls i san,
    /// da se male razlike vide.
    var startsAtZero: Bool {
        switch self {
        case .weight, .restingHR, .sleep: return false
        default: return true
        }
    }

    /// Odakle podatak stiže, u jednoj rečenici.
    var source: String {
        switch self {
        case .steps: return L("Stižu sami iz Apple Health-a, sa telefona i sata.")
        case .burn: return L("Aktivne kalorije iz Apple Health-a. Ne podižu cilj unosa.")
        case .weight: return L("Važi najnovije: merenje sa vage preko Apple Health-a ili tvoj unos u Nalogu.")
        case .restingHR: return L("Prosek za dan, izmeren satom dok miruješ. To nije trenutni puls. Skok od 5 i više znači: lakši dan. HRV i kondicija su poslednja merenja.")
        case .sleep: return L("Ukupan san od prošle noći, bez budnih delova. Meri ga sat.")
        case .walk: return L("Minuti hoda za ceo dan. Računa se svaka šetnja od bar 20 minuta, prepoznata po koracima.")
        }
    }

    /// Na šta se broj sa kockice odnosi, jednom rečju: „danas“, „juče“, „sinoć“. `day` je dan merenja, ako se zna.
    func when(_ day: Date?) -> String {
        switch self {
        case .sleep: return L("sinoć")
        case .weight, .restingHR: return day.map(Self.dayWord) ?? ""
        default: return L("danas")
        }
    }

    /// Vrsta broja, u otvorenoj kartici: prosek, zbir ili jedno merenje. Dan se ne ponavlja, već stoji ispod broja.
    func meaning(_ day: Date?) -> String {
        switch self {
        case .weight: return day == nil ? L("Iz tvog profila") : L("Poslednje merenje")
        case .restingHR: return day == nil ? L("Još nije izmeren") : L("Prosek dana")
        default: return L("Ukupno")
        }
    }

    private static func dayWord(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return L("danas") }
        if calendar.isDateInYesterday(day) { return L("juče") }
        return day.formatted(.dateTime.day().month(.defaultDigits).locale(Fmt.locale))
    }

    func text(_ value: Double?) -> String {
        guard let value else { return "–" }
        return Fmt.number(value, digits: digits)
    }

    func textWithUnit(_ value: Double?) -> String {
        guard value != nil else { return "–" }
        return unit.isEmpty ? text(value) : text(value) + " " + unit
    }
}
