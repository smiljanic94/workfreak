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
        case .morningWalk: return L("Šetnja pre posla")
        }
    }

    var symbol: String {
        switch self {
        case .steps: return "shoeprints.fill"
        case .burn: return "bolt.fill"
        case .weight: return "scalemass"
        case .restingHR: return "heart"
        case .sleep: return "moon"
        case .morningWalk: return "figure.walk"
        }
    }

    var tint: Color {
        switch self {
        case .steps, .burn: return Theme.peach
        case .weight: return Theme.sky
        case .restingHR: return Theme.card
        case .sleep: return Theme.sage
        case .morningWalk: return Theme.butter
        }
    }

    /// Boja stubića i značke. Bela kockica na beloj kartici se ne bi videla.
    var barTint: Color {
        self == .restingHR ? Theme.peach : tint
    }

    var unit: String {
        switch self {
        case .steps, .morningWalk: return ""
        case .burn: return "kcal"
        case .weight: return "kg"
        case .restingHR: return L("otk/min")
        case .sleep: return "h"
        }
    }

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
        case .restingHR: return L("Meri ga Apple Watch. Skok od 5 i više znači: lakši dan.")
        case .sleep: return L("San od sinoć, izmeren satom.")
        case .morningWalk: return L("Koraci pre 10:00, prepoznati sami.")
        }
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
