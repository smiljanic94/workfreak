import Foundation

/// Loš dan: malo sna ili dan pun obaveza. Tada se ne traži ceo plan, nego najmanje što drži nedelju na mestu.
/// Prepoznaje se samo po onome što telefon zna, ili kad korisnik to sam kaže asistentu.
enum MinimalDay {
    enum Reason: Equatable {
        case declared
        case sleep(Double)
        case busy(Int)
    }

    private static let key = "minimal.day"
    static let walkMinutes = 20

    private static var today: Double { Calendar.current.startOfDay(for: .now).timeIntervalSince1970 }

    /// Korisnik je rekao da je danas loš dan. Važi do ponoći.
    static var declared: Bool {
        get { UserDefaults.standard.double(forKey: key) == today }
        set { UserDefaults.standard.set(newValue ? today : 0, forKey: key) }
    }

    /// `sleep` je san od sinoć u satima, `busyMinutes` zbir zauzetih termina danas; `nil` znači da se ne zna.
    static func reason(sleep: Double?, busyMinutes: Int?) -> Reason? {
        if declared { return .declared }
        if let sleep, sleep > 0, sleep < 6 { return .sleep(sleep) }
        if let busyMinutes, busyMinutes >= 7 * 60 { return .busy(busyMinutes) }
        return nil
    }

    /// Zašto je dan minimalan, kratko.
    static func text(_ reason: Reason) -> String {
        switch reason {
        case .declared: return L("dan nije po planu")
        case .sleep(let hours): return L("san \(Fmt.number(hours, digits: 1)) h")
        case .busy(let minutes): return L("\(minutes / 60) h sastanaka")
        }
    }

    /// Red za Claudea.
    static func line(_ reason: Reason?) -> String? {
        guard let reason else { return nil }
        let why: String
        switch reason {
        case .declared: why = "korisnik je rekao da mu je loš dan"
        case .sleep(let hours): why = "spavao je samo \(Fmt.number(hours, digits: 1)) h"
        case .busy(let minutes): why = "danas ima \(minutes / 60) h sastanaka"
        }
        return "Danas je minimalni dan (\(why)): traži se samo \(Plan.proteinGoal) g proteina, šetnja od \(walkMinutes) minuta i leganje na vreme. Trening i ostatak plana ne traži, osim ako korisnik sam hoće."
    }
}
