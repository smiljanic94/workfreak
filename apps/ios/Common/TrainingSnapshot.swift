import Foundation

/// Stanje današnjeg treninga koje telefon i sat razmenjuju: tip, vežba na svakom mestu i urađene serije.
/// Važi novije stanje (po `stamp`), bez obzira na to sa koje strane je stiglo.
struct TrainingSnapshot: Codable, Equatable {
    /// Početak dana kome stanje pripada, u sekundama od 1970.
    var day: Double
    /// Tip treninga, na primer „donji".
    var type: String
    /// Ključ vežbe na svakom mestu; menja se kad se vežba zameni.
    var exercises: [String]
    /// Urađene serije na svakom mestu.
    var done: [Int]
    /// Kilaža i ponavljanja urađenih serija na svakom mestu, u zapisu iz `SetEntry.text`; `nil` šalje verzija koja za njih ne zna.
    var detail: [String]?
    /// Na satu: mesta na kojima je vežba zamenjena posle poslednjeg stanja preuzetog od telefona.
    var swapped: [Int]?
    /// Mesta redom kojim se rade; `nil` ih ostavlja kako jesu.
    var order: [Int]?
    /// Kada je stanje nastalo.
    var stamp: Double
    /// Na satu: `stamp` poslednjeg stanja preuzetog od telefona, ili 0 ako takvog nema (nov dan, tip izabran na satu).
    /// Telefon po tome zna da li sat menja baš ono što mu je poslednje poslato.
    var seen: Double = 0
    /// Kada su na telefonu obrisani svi podaci. Ništa starije od toga sat više ne sme da vrati.
    var erased: Double?

    static var today: Double {
        Calendar.current.startOfDay(for: Date.now).timeIntervalSince1970
    }

    /// Nov dan ili nov tip: vežbe iz plana, nijedna serija.
    /// `stamp` je 0 dok korisnik nešto ne uradi, da prazno stanje nikad ne pobedi ono sa telefona.
    static func fresh(type: String) -> TrainingSnapshot {
        // Obrisan trening se zamenjuje prvim iz plana, pa stanje mora da nosi njegov ključ.
        let type = TrainingPlan.type(type)
        return TrainingSnapshot(day: today, type: type.key, exercises: type.list, done: Array(repeating: 0, count: type.list.count), detail: Array(repeating: "", count: type.list.count), stamp: 0, order: type.order)
    }

    /// Mesta redom kojim se rade. Nepotpun redosled ne sme da sakrije vežbu.
    var slots: [Int] {
        let all = Array(exercises.indices)
        guard let order, order.sorted() == all else { return all }
        return order
    }

    /// Urađene serije na mestu; `nil` je serija bez poznate kilaže.
    func entries(_ slot: Int) -> [SetEntry?] {
        SetEntry.list(note(slot), count: done[slot])
    }

    /// Upisuje serije i njihov broj zajedno, da se nikad ne raziđu.
    mutating func write(_ list: [SetEntry?], at slot: Int) {
        var notes = exercises.indices.map(note)
        notes[slot] = SetEntry.text(list)
        detail = notes
        done[slot] = list.count
    }

    private func note(_ slot: Int) -> String {
        guard let detail, detail.count == exercises.count else { return "" }
        return detail[slot]
    }

    var isToday: Bool { abs(day - Self.today) < 1 }

    /// Na satu: ima izmena posle poslednjeg stanja preuzetog od telefona.
    var changedOnWatch: Bool { stamp != seen }

    /// Isto stanje, bez obzira na to kada je nastalo.
    func sameContent(as other: TrainingSnapshot?) -> Bool {
        guard let other else { return false }
        return day == other.day && type == other.type && exercises == other.exercises && done == other.done && slots == other.slots
            && exercises.indices.map(note) == other.exercises.indices.map(other.note)
    }

    // MARK: Zapis za WatchConnectivity

    var dictionary: [String: Any] {
        var values: [String: Any] = ["day": day, "type": type, "exercises": exercises, "done": done, "stamp": stamp, "seen": seen]
        values["erased"] = erased
        values["order"] = order
        values["detail"] = detail
        values["swapped"] = swapped
        return values
    }

    init(day: Double, type: String, exercises: [String], done: [Int], detail: [String]? = nil, swapped: [Int]? = nil, stamp: Double, seen: Double = 0, erased: Double? = nil, order: [Int]? = nil) {
        self.day = day
        self.type = type
        self.exercises = exercises
        self.done = done
        self.detail = detail
        self.swapped = swapped
        self.stamp = stamp
        self.seen = seen
        self.erased = erased
        self.order = order
    }

    init?(dictionary: [String: Any]) {
        guard let day = dictionary["day"] as? Double,
              let type = dictionary["type"] as? String,
              let exercises = dictionary["exercises"] as? [String],
              let done = dictionary["done"] as? [Int],
              let stamp = dictionary["stamp"] as? Double,
              exercises.count == done.count
        else { return nil }
        self.init(day: day, type: type, exercises: exercises, done: done, detail: dictionary["detail"] as? [String], swapped: dictionary["swapped"] as? [Int], stamp: stamp, seen: dictionary["seen"] as? Double ?? 0, erased: dictionary["erased"] as? Double, order: dictionary["order"] as? [Int])
    }
}
