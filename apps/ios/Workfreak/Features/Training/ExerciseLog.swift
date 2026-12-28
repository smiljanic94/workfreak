import Foundation
import SwiftData

/// Jedna urađena serija: kilaža i ponavljanja. Kod sanki i plenka „ponavljanja“ su metri ili sekunde.
struct SetEntry: Equatable {
    var kg: Double
    var reps: Int
}

/// Šta je urađeno za jednu vežbu u jednom danu: koja vežba je na tom mestu i koliko serija je gotovo.
@Model
final class ExerciseLog {
    /// Početak dana kome zapis pripada.
    var day: Date = Date.now
    /// Tip treninga, na primer „donji".
    var type: String = ""
    /// Redni broj vežbe u tom tipu.
    var slot: Int = 0
    /// Ključ vežbe koja se radi na tom mestu; menja se kad se vežba zameni.
    var exercise: String = ""
    var setsDone: Int = 0
    /// Kilaža i ponavljanja po seriji, zapisano kao „100.0x5;102.5x4“; „-“ je serija za koju se kilaža ne zna.
    /// Broj serija je uvek `setsDone`: višak u ovom zapisu se ne čita, a manjak znači da se kilaža ne zna.
    var detail: String = ""

    /// Od ovog mesta naviše su vežbe koje su urađene, pa sklonjene iz sopstvenog treninga. Trening ih ne pokazuje, a istorija ih čuva.
    static let offPlan = 100

    /// Zapisi poslednjih pet nedelja. Starije kilaže čita `LiftBook`, po vežbi.
    static var recent: Predicate<ExerciseLog> {
        let from = Date.fiveWeeksAgo
        return #Predicate { $0.day >= from }
    }

    /// Današnji zapisi, sa dva dana zalihe: granica ostaje ista dok prikaz živi, a promena vremenske zone
    /// pomera početak dana unazad. Zato ko čita proverava i sam dan.
    static var today: Predicate<ExerciseLog> {
        let from = Calendar.current.startOfDay(for: .now).addingTimeInterval(-2 * 86400)
        return #Predicate { $0.day >= from }
    }

    /// Zapisi svih dana koji mogu da se menjaju rukom, sa istom zalihom kao `today`.
    static var editable: Predicate<ExerciseLog> {
        let from = Calendar.current.startOfDay(for: .now).addingTimeInterval(-Double(PastDays.back + 2) * 86400)
        return #Predicate { $0.day >= from }
    }

    /// Nova energija nudi nove vežbe: zapis bez ijedne serije bi zadržao staru, pa se sklanja. Urađeno ostaje.
    static func clearEmpty(in context: ModelContext) {
        let day = Calendar.current.startOfDay(for: .now)
        let rows = (try? context.fetch(FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.day == day && $0.setsDone == 0 }))) ?? []
        rows.filter { !$0.type.hasPrefix("own-") }.forEach(context.delete)
        try? context.save()
    }

    init(day: Date, type: String, slot: Int, exercise: String, setsDone: Int) {
        self.day = day
        self.type = type
        self.slot = slot
        self.exercise = exercise
        self.setsDone = setsDone
    }

    /// Urađene serije redom; `nil` je serija bez poznate kilaže (upisana na satu ili pre nego što se kilaža pamtila).
    var entries: [SetEntry?] {
        let parsed = detail.split(separator: ";").map(Self.parse)
        return (0..<max(0, setsDone)).map { $0 < parsed.count ? parsed[$0] : nil }
    }

    /// Upisuje serije i njihov broj zajedno, da se nikad ne raziđu.
    func write(_ list: [SetEntry?]) {
        setsDone = list.count
        detail = list.contains { $0 != nil } ? list.map { $0.map { "\($0.kg)x\($0.reps)" } ?? "-" }.joined(separator: ";") : ""
    }

    /// Postavlja broj serija: postojeće ostaju kakve jesu, a nove dobijaju `fill`.
    func setDone(_ count: Int, fill: SetEntry?) {
        var list = Array(entries.prefix(max(0, count)))
        while list.count < count {
            list.append(fill)
        }
        write(list)
    }

    private static func parse(_ text: Substring) -> SetEntry? {
        let parts = text.split(separator: "x")
        guard parts.count == 2, let kg = Double(parts[0]), let reps = Int(parts[1]) else { return nil }
        return SetEntry(kg: kg, reps: reps)
    }
}
