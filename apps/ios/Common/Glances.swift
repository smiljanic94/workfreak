import SwiftUI

/// Sažeci koje aplikacija ostavlja vidžetima u zajedničkoj grupi, uz `DaySnapshot`. Ostaju na telefonu i nikud se ne šalju.
/// Vidžet ih čita i kad aplikacija danima nije otvorena, pa svaki ume sam da pređe u nov dan.
enum GlanceStore {
    private static var defaults: UserDefaults? { UserDefaults(suiteName: DaySnapshot.group) }

    static func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    /// `nil` briše sačuvano.
    static func save<T: Encodable>(_ value: T?, _ key: String) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            defaults?.removeObject(forKey: key)
            return
        }
        defaults?.set(data, forKey: key)
    }
}

/// Oznake vidžeta, da aplikacija osveži samo onaj kome su se podaci promenili.
enum WidgetKind {
    static let intake = "me.workfreak.app.unos"
    static let habits = "me.workfreak.app.navike"
    static let training = "me.workfreak.app.trening"
    static let day = "me.workfreak.app.dan"
}

/// Mesto u aplikaciji koje vidžet otvara dodirom.
enum AppLink: String {
    case camera, training, assistant, today, week
    /// Samo sa obaveštenja: ručni unos obroka i razgovor spreman za kucanje.
    case meal, write

    var url: URL { URL(string: "workfreak://\(rawValue)")! }

    init?(_ url: URL) {
        guard url.scheme == "workfreak", let link = url.host().flatMap(AppLink.init(rawValue:)) else { return nil }
        self = link
    }
}

// MARK: Navike

/// Kako je dan prošao u odnosu na dogovor.
enum HabitMark: String, Codable {
    /// Dobar dan: nije se desilo, a kod navike koja se održava urađeno je.
    case ok
    /// Desilo se, u okviru granice. Boja je ista kao preko granice, a dogovor i dalje važi.
    case used
    /// Preko granice.
    case miss
    /// Navika koja se održava, a tog dana nije urađena. Nije promašaj: gleda se cela nedelja.
    case open
    /// Još se ne zna: dan je u toku, u budućnosti, pre početka ili bez podatka.
    case none

    /// Dan je po dogovoru.
    var isKept: Bool { self == .ok || self == .used }
}

/// Boja kruga iza ikone navike.
enum HabitTint: String, Codable {
    case butter, peach, lilac, sage, sky

    var color: Color {
        switch self {
        case .butter: return Theme.butter
        case .peach: return Theme.peach
        case .lilac: return Theme.lilac
        case .sage: return Theme.sage
        case .sky: return Theme.sky
        }
    }
}

/// Navike za vidžet: tekuća nedelja i današnji odgovor. Računa isto kao `HabitStore.mark`, samo bez cele istorije.
struct HabitGlance: Codable, Equatable {
    struct Row: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var symbol: String
        var tint: HabitTint
        /// Koliko puta nedeljno sme da se desi, a kod navike koja se održava koliko puta treba.
        var limit: Int
        /// Početak praćenja, u sekundama od 1970.
        var start: Double
        /// Dani tekuće nedelje u kojima se desilo; 0 je ponedeljak.
        var happened: [Int]
        /// Današnji odgovor: desilo se, nije, ili još nije upisano.
        var answer: Bool?
        /// Leganje se prati samo iz Apple Health-a: gotove oznake i sinoćno vreme. Kod ostalih je `nil`.
        var auto: Auto?
        /// Navika koja se održava: broji se do dogovora, a ne do granice.
        var keep: Bool?
        /// Koliko je puta urađeno ove nedelje kad to broji Apple Health; `nil` kad se ne zna.
        var counted: Int?

        /// Koliko je puta urađeno ove nedelje.
        var used: Int? { auto == nil ? happened.count : counted }
    }

    struct Auto: Codable, Equatable {
        var marks: [HabitMark]
        var text: String
    }

    /// Početak nedelje i dana kojima podaci pripadaju, u sekundama od 1970.
    var week: Double
    var day: Double
    var rows: [Row]

    static let key = "habits.glance"

    /// Leganje bez ijednog podatka.
    static let noSleep = Auto(marks: Array(repeating: .none, count: 7), text: "–")

    static func weekStart(_ date: Date) -> Date {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? Calendar.current.startOfDay(for: date)
    }

    /// Redni broj dana u nedelji, od ponedeljka kao nule.
    var today: Int {
        Calendar.current.dateComponents([.day], from: Date(timeIntervalSince1970: week), to: Date(timeIntervalSince1970: day)).day ?? 0
    }

    /// Isto stanje viđeno datog dana: nov dan nema odgovor, a nova nedelja ni dane.
    func at(_ date: Date) -> HabitGlance {
        let day = Calendar.current.startOfDay(for: date).timeIntervalSince1970
        let week = Self.weekStart(date).timeIntervalSince1970
        guard day != self.day else { return self }
        var next = self
        next.day = day
        next.week = week
        for index in next.rows.indices {
            next.rows[index].answer = nil
            next.rows[index].auto?.text = "–"
            if week != self.week {
                next.rows[index].happened = []
                if next.rows[index].counted != nil { next.rows[index].counted = 0 }
                next.rows[index].auto?.marks = Array(repeating: .none, count: 7)
            }
        }
        return next
    }

    /// Sedam oznaka, od ponedeljka.
    func marks(_ row: Row) -> [HabitMark] {
        if let auto = row.auto { return auto.marks }
        let first = Date(timeIntervalSince1970: week)
        return (0..<7).map { index in
            guard index <= today else { return .none }
            if row.happened.contains(index) {
                if row.keep == true { return .ok }
                return row.happened.filter { $0 <= index }.count <= row.limit ? .used : .miss
            }
            let date = Calendar.current.date(byAdding: .day, value: index, to: first) ?? first
            if date.timeIntervalSince1970 < row.start { return .none }
            // Navika koja se održava danas još može da se uradi. Kod one koja se smanjuje dobar dan se podrazumeva.
            if index == today, row.keep == true { return .none }
            return row.keep == true ? .open : .ok
        }
    }

    mutating func set(_ id: String, _ answer: Bool?) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        let today = self.today
        rows[index].answer = answer
        rows[index].happened.removeAll { $0 == today }
        if answer == true { rows[index].happened.append(today) }
    }
}

/// Odgovor dat na vidžetu. Čeka u grupi dok ga aplikacija ne prenese u svoje navike.
struct HabitAnswer: Codable, Equatable {
    var habit: String
    /// Početak dana na koji se odnosi, u sekundama od 1970.
    var day: Double
    var value: Bool?

    private static let key = "habits.answers"

    /// Aplikacija ovde upiše šta radi sa odgovorom koji stigne dok je pokrenuta. U vidžetu ostaje prazno.
    static var received: (@MainActor (HabitAnswer) async -> Void)?

    /// Podne tog dana: i posle leta u drugu vremensku zonu pada u isti datum.
    var noon: Date { Date(timeIntervalSince1970: day + 12 * 3600) }

    /// Vidžet pokaže odgovor odmah, a aplikacija ga preuzme kad se sledeći put pokrene.
    /// Na glavnoj niti, kao i `take`: dva brza dodira inače čitaju isti red i jedan odgovor nestane.
    @MainActor
    static func record(_ habit: String, _ value: Bool?, day: Double) async {
        guard var glance = GlanceStore.read(HabitGlance.self, HabitGlance.key) else { return }
        // Vidžet je možda već prešao u nov dan; tada odgovor za juče samo čeka aplikaciju.
        if day >= glance.day {
            glance = glance.at(Date(timeIntervalSince1970: day))
            glance.set(habit, value)
            GlanceStore.save(glance, HabitGlance.key)
        }

        var waiting = GlanceStore.read([HabitAnswer].self, key) ?? []
        waiting.removeAll { $0.habit == habit && $0.day == day }
        let answer = HabitAnswer(habit: habit, day: day, value: value)
        waiting.append(answer)
        GlanceStore.save(waiting, key)
        await received?(answer)
    }

    /// Uzima sve što čeka i prazni red. Zove se samo sa glavne niti.
    static func take() -> [HabitAnswer] {
        guard let waiting = GlanceStore.read([HabitAnswer].self, key) else { return [] }
        GlanceStore.save([HabitAnswer]?.none, key)
        return waiting
    }
}

// MARK: Trening

/// Današnji trening za vidžet: vežbe, urađene serije i kilaža sa kojom se nastavlja.
struct TrainingGlance: Codable, Equatable {
    /// Početak dana kome serije pripadaju, u sekundama od 1970.
    var day: Double
    var type: String
    var exercises: [String]
    var done: [Int]
    var kg: [Double]
    /// Vežbe i kilaže od sutra: zamena vežbe važi samo za dan u kome je napravljena.
    var plan: [String]
    var planKg: [Double]

    static let key = "training.glance"

    /// Nov dan počinje od nule, sa vežbama iz plana.
    func at(_ date: Date) -> TrainingGlance {
        let start = Calendar.current.startOfDay(for: date).timeIntervalSince1970
        guard start != day else { return self }
        var next = self
        next.day = start
        next.exercises = plan
        next.kg = planKg
        next.done = Array(repeating: 0, count: plan.count)
        return next
    }

    var items: [Exercise] { exercises.map(TrainingPlan.exercise) }
    var total: Int { items.reduce(0) { $0 + $1.setCount } }
    var finished: Int { zip(items, done).reduce(0) { $0 + min($1.0.setCount, $1.1) } }
    /// Prva vežba koja nije gotova; `nil` kad je ceo trening odrađen.
    var next: Int? { zip(items, done).enumerated().first { $0.element.1 < $0.element.0.setCount }?.offset }
}

// MARK: Slobodan termin

/// Današnji slobodni termini iz kalendara: samo vremena, bez ijednog naziva.
struct SlotGlance: Codable, Equatable {
    struct Slot: Codable, Equatable {
        var start: Double
        var end: Double
    }

    /// Početak dana kome termini pripadaju, u sekundama od 1970.
    var day: Double
    var slots: [Slot]

    static let key = "slots.glance"
    /// Kraći ostatak termina nije dovoljan ni za trening ni za šetnju.
    private static let least = 45.0 * 60

    func isFor(_ date: Date) -> Bool {
        day == Calendar.current.startOfDay(for: date).timeIntervalSince1970
    }

    private func next(_ date: Date) -> Slot? {
        slots.first { $0.end - date.timeIntervalSince1970 >= Self.least }
    }

    /// „17:00–18:30“, a dok termin traje „još do 18:30“. Crtica kad ga danas više nema.
    func label(_ date: Date) -> String {
        guard let slot = next(date) else { return "–" }
        let end = Fmt.time(Date(timeIntervalSince1970: slot.end))
        return slot.start <= date.timeIntervalSince1970 ? L("još do \(end)") : Fmt.time(Date(timeIntervalSince1970: slot.start)) + "–" + end
    }

    /// Trenuci u kojima se tekst menja, da se vidžet tada sam osveži.
    func changes(after date: Date) -> [Date] {
        slots.flatMap { [$0.start, $0.end - Self.least + 1] }
            .map { Date(timeIntervalSince1970: $0) }
            .filter { $0 > date }
    }
}
