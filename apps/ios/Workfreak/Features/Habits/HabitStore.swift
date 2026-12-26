import Foundation
import Observation
import WidgetKit

/// Navika koju korisnik menja. Niko ne dobija nijednu unapred: svako bira svoje.
struct Habit: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case alcohol, sweets, snacks, fastFood, smoking, soda, bed, custom

        var symbol: String {
            switch self {
            case .alcohol: return "wineglass"
            case .sweets: return "birthday.cake"
            case .snacks: return "popcorn"
            case .fastFood: return "takeoutbag.and.cup.and.straw"
            case .smoking: return "smoke"
            case .soda: return "waterbottle"
            case .bed: return "bed.double"
            case .custom: return "star"
            }
        }

        var name: String {
            switch self {
            case .alcohol: return L("Alkohol")
            case .sweets: return L("Slatkiši")
            case .snacks: return L("Grickanje")
            case .fastFood: return L("Brza hrana")
            case .smoking: return L("Cigarete")
            case .soda: return L("Sokovi")
            case .bed: return L("Leganje")
            case .custom: return L("Svoja")
            }
        }

        /// Polazna granica: koliko puta nedeljno. Nula znači da se navika prekida.
        var startLimit: Int {
            switch self {
            case .alcohol, .fastFood: return 1
            case .sweets: return 2
            default: return 0
            }
        }
    }

    var id = UUID()
    var kind: Kind
    /// Naziv koji je korisnik dao; prazno kad važi naziv vrste.
    var title = ""
    /// Koliko puta nedeljno sme da se desi.
    var limit: Int
    /// Do kada se leže, u minutima od ponoći; samo za leganje.
    var bedMinute = 23 * 60 + 30
    /// Dani u kojima je najteže, 1 je ponedeljak. Podsetnik stiže samo tim danima; prazno znači bez podsetnika.
    var riskDays: [Int] = []
    var riskMinute = 19 * 60
    var start = Calendar.current.startOfDay(for: .now)

    /// Prati se sama, iz Apple Health-a.
    var isAuto: Bool { kind == .bed }
    var symbol: String { kind.symbol }
    var name: String { title.isEmpty ? kind.name : title }

    /// Dogovor u jednom redu: „najviše 1× nedeljno“, „bez izuzetka“, „do 23:30“.
    var rule: String {
        if kind == .bed { return L("do \(Self.clock(bedMinute))") }
        return limit == 0 ? L("bez izuzetka") : L("najviše \(limit)× nedeljno")
    }

    static func clock(_ minute: Int) -> String {
        let value = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
}

/// Navike i ono što je o njima upisano. Upisuje se samo kad se desi: dan bez upisa je dan po dogovoru.
@Observable
final class HabitStore {
    static let shared = HabitStore()
    static let limit = 3
    private static let key = "habits.v1"

    struct Book: Codable {
        var habits: [Habit] = []
        /// Odgovori po navici i danu: `true` je desilo se, `false` je izričito nije.
        var answers: [String: [String: Bool]] = [:]
    }

    private(set) var book = Book() {
        didSet { streaks = [:] }
    }
    /// Izračunati nizovi, dok se ne promeni navika, odgovor ili dan.
    @ObservationIgnored private var streaks: [UUID: (day: Date, count: Int)] = [:]
    /// Kada je korisnik zaspao, po večeri kojoj leganje pripada; stiže iz Apple Health-a.
    var bedtimes: [Date: Date] = [:] {
        didSet {
            streaks = [:]
            publish()
        }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Book.self, from: data) {
            book = saved
        }
    }

    var habits: [Habit] { book.habits }
    var isFull: Bool { book.habits.count >= Self.limit }

    func find(_ id: UUID) -> Habit? { book.habits.first { $0.id == id } }

    // MARK: Izmene

    @discardableResult
    func add(_ kind: Habit.Kind, title: String = "", limit: Int? = nil) -> Habit? {
        guard !isFull else { return nil }
        let clean = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        // Ista vrsta ne stoji dvaput; svoje navike razlikuje naziv.
        if let same = book.habits.first(where: { $0.kind == kind && (kind != .custom || $0.title.lowercased() == clean.lowercased()) }) {
            return same
        }
        guard kind != .custom || !clean.isEmpty else { return nil }
        let habit = Habit(kind: kind, title: clean, limit: min(6, max(0, limit ?? kind.startLimit)))
        book.habits.append(habit)
        save()
        return habit
    }

    func update(_ habit: Habit) {
        guard let index = book.habits.firstIndex(where: { $0.id == habit.id }) else { return }
        book.habits[index] = habit
        save()
    }

    /// Sklanja naviku. Upisano ostaje, da vraćanje vrati i istoriju.
    func remove(_ id: UUID) {
        book.habits.removeAll { $0.id == id }
        save()
    }

    func restore(_ habit: Habit, at index: Int) {
        guard !isFull, find(habit.id) == nil else { return }
        book.habits.insert(habit, at: min(index, book.habits.count))
        save()
    }

    func removeAll() {
        _ = HabitAnswer.take()
        book = Book()
        bedtimes = [:]
        save()
    }

    // MARK: Upis

    private static func key(_ day: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
        let two = { (value: Int) in value < 10 ? "0\(value)" : "\(value)" }
        // Godina uvek ima četiri cifre, kao u ranije sačuvanim odgovorima: po japanskom kalendaru je sada 8.
        let year = String(parts.year ?? 0)
        return "\(String(repeating: "0", count: max(0, 4 - year.count)))\(year)-\(two(parts.month ?? 0))-\(two(parts.day ?? 0))"
    }

    /// Odgovor za dan: desilo se, nije, ili još nije upisano.
    func answer(_ id: UUID, on day: Date = .now) -> Bool? {
        book.answers[id.uuidString]?[Self.key(day)]
    }

    func setAnswer(_ id: UUID, _ value: Bool?, on day: Date = .now) {
        // Ono što je na vidžetu upisano ranije ne sme da pregazi ovaj odgovor.
        takeWaiting()
        // Odgovor sa starog obaveštenja može da stigne i kad navike više nema.
        guard book.habits.contains(where: { $0.id == id }) else { return }
        book.answers[id.uuidString, default: [:]][Self.key(day)] = value
        save()
    }

    private func save() {
        takeWaiting()
        if let data = try? JSONEncoder().encode(book) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
        publish()
    }

    // MARK: Vidžet

    /// Prenosi odgovore sa vidžeta u knjigu. Vraća da li je bilo šta za prenos.
    @discardableResult
    private func takeWaiting() -> Bool {
        let waiting = HabitAnswer.take().filter { answer in book.habits.contains { $0.id.uuidString == answer.habit } }
        guard !waiting.isEmpty else { return false }
        var next = book
        for answer in waiting {
            next.answers[answer.habit, default: [:]][Self.key(Date(timeIntervalSince1970: answer.day))] = answer.value
        }
        book = next
        return true
    }

    /// Usklađuje se sa vidžetom: preuzme odgovore koji čekaju i ostavi mu sveže stanje.
    func sync() {
        if takeWaiting() { save() } else { publish() }
    }

    /// Ostavlja vidžetu tekuću nedelju, i osveži ga samo ako se nešto zaista promenilo.
    private func publish() {
        let old = GlanceStore.read(HabitGlance.self, HabitGlance.key)
        let now = Date.now
        let days = thisWeek()
        let rows = book.habits.map { habit -> HabitGlance.Row in
            HabitGlance.Row(
                id: habit.id.uuidString,
                name: habit.name,
                symbol: habit.symbol,
                tint: habit.tintName,
                limit: habit.limit,
                start: habit.start.timeIntervalSince1970,
                happened: habit.isAuto ? [] : days.indices.filter { answer(habit.id, on: days[$0]) == true },
                answer: habit.isAuto ? nil : answer(habit.id),
                auto: habit.isAuto ? sleep(habit, days: days, old: old?.at(now)) : nil
            )
        }
        let glance = HabitGlance(
            week: Self.weekStart(now).timeIntervalSince1970,
            day: Calendar.current.startOfDay(for: now).timeIntervalSince1970,
            rows: rows
        )
        guard glance != old else { return }
        GlanceStore.save(glance, HabitGlance.key)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.habits)
    }

    /// Oznake leganja i sinoćno vreme. Dok Apple Health nije pročitan, važi ono što vidžet već pokazuje.
    private func sleep(_ habit: Habit, days: [Date], old: HabitGlance?) -> HabitGlance.Auto {
        guard !bedtimes.isEmpty else {
            return old?.rows.first { $0.id == habit.id.uuidString }?.auto ?? HabitGlance.noSleep
        }
        let last = bedtimes[previous(Calendar.current.startOfDay(for: .now))]
        return HabitGlance.Auto(marks: days.map { mark(habit, on: $0) }, text: last.map(Fmt.time) ?? "–")
    }

    // MARK: Računica

    /// Nedelja uvek počinje ponedeljkom, da se granica ne lomi usred vikenda.
    static let week: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar
    }()

    static func weekStart(_ day: Date) -> Date {
        week.dateInterval(of: .weekOfYear, for: day)?.start ?? Calendar.current.startOfDay(for: day)
    }

    /// Koliko puta se desilo u nedelji kojoj dan pripada, zaključno sa tim danom.
    func used(_ habit: Habit, through day: Date = .now) -> Int {
        let start = Self.weekStart(day)
        let last = Calendar.current.startOfDay(for: day)
        return (0..<7).compactMap { Self.week.date(byAdding: .day, value: $0, to: start) }
            .filter { $0 <= last && answer(habit.id, on: $0) == true }
            .count
    }

    func mark(_ habit: Habit, on day: Date) -> HabitMark {
        let day = Calendar.current.startOfDay(for: day)
        let today = Calendar.current.startOfDay(for: .now)
        guard day <= today else { return .none }
        if habit.kind == .bed {
            // Leganje ima istoriju i pre nego što je navika dodata.
            guard let slept = bedtimes[day] else { return .none }
            return slept.timeIntervalSince(day) / 60 <= Double(habit.bedMinute) ? .ok : .miss
        }
        let happened = answer(habit.id, on: day)
        if happened == true {
            return used(habit, through: day) <= habit.limit ? .ok : .miss
        }
        if day < habit.start { return .none }
        // Današnji dan bez odgovora još traje.
        return day == today && happened == nil ? .none : .ok
    }

    /// Koliko dana zaredom je po dogovoru, zaključno sa jučerašnjim ili današnjim.
    func streak(_ habit: Habit) -> Int {
        let today = Calendar.current.startOfDay(for: .now)
        // Prvi `mark` čita podatke navike, pa se prikaz osveži i kad niz dolazi iz memorije.
        let now = mark(habit, on: today)
        if let known = streaks[habit.id], known.day == today, find(habit.id) == habit { return known.count }
        var count = 0
        var day = today
        if now == .none { day = previous(day) }
        while count < 365, mark(habit, on: day) == .ok {
            count += 1
            day = previous(day)
        }
        if find(habit.id) == habit { streaks[habit.id] = (today, count) }
        return count
    }

    private func previous(_ day: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day.addingTimeInterval(-86400)
    }

    /// Sedam dana tekuće nedelje, od ponedeljka.
    func thisWeek() -> [Date] {
        days(from: Self.weekStart(.now), count: 7)
    }

    /// Četiri nedelje, poslednja je tekuća.
    func fourWeeks() -> [Date] {
        let start = Self.week.date(byAdding: .day, value: -21, to: Self.weekStart(.now)) ?? .now
        return days(from: start, count: 28)
    }

    private func days(from start: Date, count: Int) -> [Date] {
        (0..<count).compactMap { Self.week.date(byAdding: .day, value: $0, to: start) }
    }

    // MARK: Rizičan trenutak

    /// Navika za koju je veče upravo ono koje je korisnik označio kao teško, a još nije odgovorio.
    func atRisk(_ date: Date = .now) -> Habit? {
        let minute = Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
        return book.habits.first { habit in
            habit.riskDays.contains(Self.isoWeekday(date)) && answer(habit.id, on: date) == nil
                && minute >= habit.riskMinute - 90 && minute <= habit.riskMinute + 180
        }
    }

    /// 1 je ponedeljak, 7 nedelja.
    static func isoWeekday(_ date: Date) -> Int {
        (Calendar.current.component(.weekday, from: date) + 5) % 7 + 1
    }

    // MARK: Za Claudea

    var line: String {
        guard !book.habits.isEmpty else {
            return "Navike koje menja: nije zadao nijednu. Ne pretpostavljaj da neku ima, ni alkohol."
        }
        let parts = book.habits.enumerated().map { index, habit -> String in
            var text = "\(index + 1). \(habit.name): \(habit.rule)"
            if habit.isAuto {
                text += ", niz \(streak(habit)) dana, prati se samo"
            } else {
                text += ", ove nedelje \(used(habit))×, niz \(streak(habit)) dana"
                switch answer(habit.id) {
                case .some(true): text += ", danas se desilo"
                case .some(false): text += ", danas nije"
                case nil: text += ", danas još nije odgovorio"
                }
            }
            return text
        }
        return "Navike koje menja (sam ih je izabrao): " + parts.joined(separator: "; ") + "."
    }

    /// Pravilo za asistenta, isto u razgovoru i u predlogu na početnoj.
    static let rule = """
    Navike koje korisnik menja su u podacima. Pominji samo njih: drugu lošu naviku mu ne pripisuj. Drži se granice koju je sam postavio. \
    Dozvoljena prilika u okviru granice nije promašaj. Kad pređe granicu, reci to kao činjenicu i vrati ga na dogovor, bez prekora.
    """
}
