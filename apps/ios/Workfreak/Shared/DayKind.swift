import Foundation

/// Radni dan ili vikend. Asistent po tome uklapa savet: radnim danom oko posla, vikendom bez njega.
/// Vikend se uzima iz kalendara telefona, pa važi i tamo gde nije subota i nedelja. Praznike ne poznaje.
enum DayKind {
    case workday, weekend

    static func of(_ date: Date = .now) -> DayKind {
        Calendar.current.isDateInWeekend(date) ? .weekend : .workday
    }

    static var tomorrow: DayKind {
        of(Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now)
    }

    var name: String {
        self == .weekend ? "vikend" : "radni dan"
    }

    /// Red za asistenta: koji je dan i sat, i da li su danas i sutra radni dani.
    static func line(at date: Date = .now) -> String {
        let next = Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date
        let today = date.formatted(.dateTime.weekday(.wide).hour().minute().locale(Fmt.locale))
        let nextName = next.formatted(.dateTime.weekday(.wide).locale(Fmt.locale))
        return "Sada je \(today), \(of(date).name). Sutra je \(nextName), \(of(next).name)."
    }

    /// Pravilo za asistenta, isto u razgovoru i u predlogu na početnoj.
    static let rule = """
    Vodi računa o danu u nedelji; u podacima piše da li je danas radni dan ili vikend, i šta je sutra. \
    Radnim danom savet uklapaš oko posla i zauzetih termina: trening pre posla, obrok koji se brzo spremi, šetnja u pauzi. \
    Vikendom posla nema: ima vremena za duži trening, dužu šetnju i pripremu hrane unapred, a rizik su pivo, kasno leganje i preskočen obrok. \
    Vikendom ne pominji posao ni sastanke ako ih nema u podacima. Petak uveče računaj kao početak vikenda, a nedelju uveče kao pripremu za radni dan.
    """
}
