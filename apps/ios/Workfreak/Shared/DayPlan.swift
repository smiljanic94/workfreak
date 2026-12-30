import Foundation

/// Kad korisnik ustaje i kad trenira. Oba podatka unosi sam, na stranici Raspored. Dok ih nema, aplikacija i asistent
/// ništa ne pretpostavljaju: neko radi noću, a nekome je svaki dan drugačiji.
enum DayPlan {
    enum Training: String, CaseIterable, Identifiable {
        case beforeWork, afterWork, morning, evening

        var id: String { rawValue }

        var name: String {
            switch self {
            case .beforeWork: return L("pre posla")
            case .afterWork: return L("posle posla")
            case .morning: return L("pre podne")
            case .evening: return L("uveče")
            }
        }

        /// Za podsetnik na propušten trening: doba posle kog se zna da ga nije bilo.
        var part: DayPart {
            switch self {
            case .beforeWork, .morning: return .jutro
            case .afterWork, .evening: return .vece
            }
        }

        fileprivate var forAssistant: String {
            switch self {
            case .beforeWork: return "pre posla"
            case .afterWork: return "posle posla"
            case .morning: return "pre podne"
            case .evening: return "uveče"
            }
        }
    }

    static let wakeKey = "day.wake"
    static let trainingKey = "day.training"

    /// Odakle kreće podešavanje kad vreme još nije uneto.
    static let firstWake = 7 * 60

    /// Minuti od ponoći. Nula je „nije uneto“, pa se ponoć čuva kao 1440.
    static var wake: Int? {
        let saved = UserDefaults.standard.integer(forKey: wakeKey)
        return saved > 0 ? saved % 1440 : nil
    }

    static var training: Training? {
        UserDefaults.standard.string(forKey: trainingKey).flatMap(Training.init)
    }

    static func stored(_ minute: Int) -> Int {
        let day = ((minute % 1440) + 1440) % 1440
        return day == 0 ? 1440 : day
    }

    /// Red za asistenta. Kaže i ono što se ne zna, da ga ne bi izmislio.
    static var rule: String {
        let up = wake.map { "Ustaje u \(Habit.clock($0))." } ?? "Kad ustaje nije uneo, pa to vreme ne pretpostavljaj."
        let train = training.map { "Trenira \($0.forAssistant)." } ?? "Kad trenira nije uneo, pa ne pretpostavljaj ni to ni kad radi."
        return up + " " + train
    }
}
