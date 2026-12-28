import Foundation
import Observation
import WidgetKit

/// Navika koju korisnik smanjuje ili održava. Niko ne dobija nijednu unapred: svako bira svoje.
struct Habit: Codable, Identifiable, Equatable {
    /// Šta korisnik hoće sa navikom.
    enum Side: String, CaseIterable {
        case reduce, keep

        var name: String { self == .reduce ? L("Smanji") : L("Održi") }
        var symbol: String { self == .reduce ? "arrow.down" : "arrow.up" }
    }

    enum Kind: String, Codable, CaseIterable {
        case alcohol, sweets, snacks, fastFood, smoking, soda
        case training, walk, bed, stretch, water, greens, prep
        /// Svoja navika stoji na obe strane; koja je, piše u `Habit.up`.
        case custom

        static func all(_ side: Side) -> [Kind] {
            side == .reduce
                ? [.alcohol, .sweets, .snacks, .fastFood, .smoking, .soda, .custom]
                : [.training, .walk, .bed, .stretch, .water, .greens, .prep, .custom]
        }

        /// Prati se samo, iz Apple Health-a.
        var isAuto: Bool { self == .bed || self == .training || self == .walk }

        var symbol: String {
            switch self {
            case .alcohol: return "wineglass"
            case .sweets: return "birthday.cake"
            case .snacks: return "popcorn"
            case .fastFood: return "takeoutbag.and.cup.and.straw"
            case .smoking: return "smoke"
            case .soda: return "waterbottle"
            case .bed: return "bed.double"
            case .training: return "dumbbell"
            case .walk: return "figure.walk"
            case .stretch: return "figure.flexibility"
            case .water: return "drop"
            case .greens: return "carrot"
            case .prep: return "frying.pan"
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
            case .training: return L("Trening")
            case .walk: return L("Šetnja")
            case .stretch: return L("Istezanje")
            case .water: return L("Voda")
            case .greens: return L("Povrće")
            case .prep: return L("Priprema")
            case .custom: return L("Svoja")
            }
        }

        /// Polazni dogovor: koliko puta nedeljno, najviše ili najmanje. Nula znači da se navika prekida.
        var startLimit: Int {
            switch self {
            case .training, .stretch: return 3
            case .walk, .greens: return 5
            case .water: return 7
            case .prep: return 1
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
    /// Koliko puta nedeljno: najviše kod navike koja se smanjuje, najmanje kod one koja se održava.
    var limit: Int
    /// Samo za svoju naviku: `true` je održava. Opciono, jer ga ranije sačuvane navike nemaju; bez njega se smanjuje.
    var up: Bool?
    /// Do kada se leže, u minutima od ponoći; samo za leganje.
    var bedMinute = 23 * 60 + 30
    /// Dani u kojima je najteže, 1 je ponedeljak. Podsetnik stiže samo tim danima; prazno znači bez podsetnika.
    var riskDays: [Int] = []
    var riskMinute = 19 * 60
    var start = Calendar.current.startOfDay(for: .now)

    /// Prati se sama, iz Apple Health-a.
    var isAuto: Bool { kind.isAuto }
    var side: Side {
        switch kind {
        case .custom: return up == true ? .keep : .reduce
        case .training, .walk, .bed, .stretch, .water, .greens, .prep: return .keep
        default: return .reduce
        }
    }
    /// Broji se do dogovora za nedelju. Leganje je izuzetak: njemu se gleda svako veče posebno.
    var isKeep: Bool { side == .keep && kind != .bed }
    /// Koliki dogovor može da bude.
    var limits: ClosedRange<Int> { isKeep ? 1...7 : 0...6 }
    var symbol: String { kind.symbol }
    var name: String { title.isEmpty ? kind.name : title }

    /// Dogovor u jednom redu: „najviše 1× nedeljno“, „bez izuzetka“, „do 23:30“.
    var rule: String {
        if kind == .bed { return L("do \(Self.clock(bedMinute))") }
        if isKeep { return limit >= 7 ? L("svaki dan") : L("najmanje \(limit)× nedeljno") }
        return limit == 0 ? L("bez izuzetka") : L("najviše \(limit)× nedeljno")
    }

    static func clock(_ minute: Int) -> String {
        let value = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
}

/// Navike i ono što je o njima upisano. Upisuje se samo kad se desi. Kod navike koja se smanjuje dan bez upisa je
/// dan po dogovoru, a kod one koja se održava samo dan u kom još nije urađena.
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

    /// Dani sa treningom iz Apple Health-a. `nil` dok se ne pročita ili ako čitanje treninga nije dozvoljeno.
    private(set) var workoutDays: Set<Date>?
    /// Dani sa serijama upisanim u aplikaciji. `nil` dok se ne pročita.
    private(set) var loggedDays: Set<Date>?
    /// Dani sa bar jednom šetnjom od 20 minuta. `nil` dok se ne pročita ili ako koraci nisu vidljivi.
    private(set) var walkDays: Set<Date>?

    /// Apple Health je od pokretanja pročitan bar jednom.
    @ObservationIgnored private var healthRead = false

    /// Novo čitanje podataka koji se prate sami. Menja samo ono što se zaista promenilo.
    func adopt(workouts: Set<Date>?) {
        let first = !healthRead
        healthRead = true
        guard first || workouts != workoutDays else { return }
        workoutDays = workouts
        refreshAuto()
    }

    func adopt(logged: Set<Date>) {
        guard logged != loggedDays else { return }
        loggedDays = logged
        refreshAuto()
    }

    func adopt(walks: Set<Date>?) {
        guard walks != walkDays else { return }
        walkDays = walks
        refreshAuto()
    }

    private func refreshAuto() {
        streaks = [:]
        publish()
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

    private static func clean(_ title: String) -> String {
        String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
    }

    /// Ista vrsta ne stoji dvaput; svoje navike razlikuje naziv.
    func find(_ kind: Habit.Kind, title: String) -> Habit? {
        book.habits.first { $0.kind == kind && (kind != .custom || $0.title.lowercased() == Self.clean(title).lowercased()) }
    }

    // MARK: Izmene

    @discardableResult
    func add(_ kind: Habit.Kind, title: String = "", limit: Int? = nil, side: Habit.Side? = nil) -> Habit? {
        if var same = find(kind, title: title) {
            // Svoja navika može da pređe na drugu stranu. Dogovor je tada nov, pa se ranije nedelje po njemu ne ocenjuju.
            if kind == .custom, let side, side != same.side {
                same.up = side == .keep ? true : nil
                same.limit = min(same.limits.upperBound, max(same.limits.lowerBound, limit ?? (side == .keep ? 3 : 0)))
                same.start = Calendar.current.startOfDay(for: .now)
                update(same)
            }
            return same
        }
        let clean = Self.clean(title)
        guard !isFull, kind != .custom || !clean.isEmpty else { return nil }
        var habit = Habit(kind: kind, title: clean, limit: 0)
        if kind == .custom, side == .keep { habit.up = true }
        let range = habit.limits
        habit.limit = min(range.upperBound, max(range.lowerBound, limit ?? (habit.up == true ? 3 : kind.startLimit)))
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
        loggedDays = nil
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
            next.answers[answer.habit, default: [:]][Self.key(answer.noon)] = answer.value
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
                auto: habit.kind == .bed ? sleep(habit, days: days, old: old?.at(now)) : (habit.isAuto ? HabitGlance.noSleep : nil),
                keep: habit.isKeep ? true : nil,
                counted: habit.isKeep && habit.isAuto ? counted(habit, old: old?.at(now)) : nil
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

    /// Broj za vidžet. Dok Apple Health nije pročitan, znaju se samo serije iz aplikacije, pa broj ne sme da padne.
    private func counted(_ habit: Habit, old: HabitGlance?) -> Int? {
        let before = old?.rows.first { $0.id == habit.id.uuidString }?.counted
        guard isKnown(habit) else { return before }
        return healthRead ? used(habit) : max(used(habit), before ?? 0)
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

    /// Da li se tog dana desilo, odnosno da li je urađeno.
    func happened(_ habit: Habit, on day: Date) -> Bool {
        switch habit.kind {
        case .training:
            let day = Calendar.current.startOfDay(for: day)
            return workoutDays?.contains(day) == true || loggedDays?.contains(day) == true
        case .walk: return walkDays?.contains(Calendar.current.startOfDay(for: day)) == true
        default: return answer(habit.id, on: day) == true
        }
    }

    /// Ima li uopšte podataka po kojima se broji. Bez njih se piše crtica, ne nula.
    func isKnown(_ habit: Habit) -> Bool {
        switch habit.kind {
        case .bed: return !bedtimes.isEmpty
        case .training: return workoutDays != nil || loggedDays != nil
        case .walk: return walkDays != nil
        default: return true
        }
    }

    /// Da li je broj pouzdan toliko da se na osnovu njega nešto traži. Trening sa sata se bez dozvole ne vidi.
    private func isCertain(_ habit: Habit) -> Bool {
        habit.kind == .training ? workoutDays != nil : isKnown(habit)
    }

    /// Koliko puta se desilo u nedelji kojoj dan pripada, zaključno sa tim danom.
    func used(_ habit: Habit, through day: Date = .now) -> Int {
        let start = Self.weekStart(day)
        let last = Calendar.current.startOfDay(for: day)
        return (0..<7).compactMap { Self.week.date(byAdding: .day, value: $0, to: start) }
            .filter { $0 <= last && happened(habit, on: $0) }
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
        if habit.isKeep {
            if happened(habit, on: day) { return .ok }
            // Ono što Health broji ima istoriju i pre nego što je navika dodata.
            guard day < today, isKnown(habit), (habit.isAuto && isCertain(habit)) || day >= habit.start else { return .none }
            return .open
        }
        let happened = answer(habit.id, on: day)
        if happened == true {
            return used(habit, through: day) <= habit.limit ? .used : .miss
        }
        // Pre početka praćenja važi samo ono što je korisnik sam upisao.
        if day < habit.start { return happened == false ? .ok : .none }
        // Dobar dan se podrazumeva, i današnji, dok korisnik ne kaže drugačije.
        return .ok
    }

    // MARK: Nedelja navike koja se održava

    enum WeekState: Equatable {
        /// Dogovor za ovu nedelju je ispunjen.
        case met
        /// Fali još `need` puta, a dana ima više od toga.
        case open(need: Int, days: Int)
        /// Dana je ostalo taman koliko fali: danas mora.
        case tight(need: Int)
        /// Ove nedelje više ne može da se stigne.
        case lost
    }

    /// Taj dan se još računa: nije urađeno, a korisnik nije ni rekao da neće.
    private func isPending(_ habit: Habit, on date: Date) -> Bool {
        !happened(habit, on: date) && (habit.isAuto || answer(habit.id, on: date) == nil)
    }

    /// Navika dodata u toku ove nedelje: dani pre nje se ne računaju kao propušteni.
    func isNew(_ habit: Habit) -> Bool {
        habit.start > Self.weekStart(.now)
    }

    func weekState(_ habit: Habit, at date: Date = .now) -> WeekState {
        let need = habit.limit - used(habit, through: date)
        guard need > 0 else { return .met }
        let today = isPending(habit, on: date)
        let left = 7 - Self.isoWeekday(date) + (today ? 1 : 0)
        if need > left { return .lost }
        return need == left && today ? .tight(need: need) : .open(need: need, days: left)
    }

    /// Ispunjene nedelje od poslednje četiri. Tekuća se računa tek kad je ispunjena, a prva samo ako je navika tada već postojala.
    func weeks(_ habit: Habit) -> (met: Int, of: Int) {
        let now = Self.weekStart(.now)
        var met = 0, total = 0
        for back in 0..<4 {
            guard let start = Self.week.date(byAdding: .day, value: -7 * back, to: now), let end = Self.week.date(byAdding: .day, value: 6, to: start) else { continue }
            let done = used(habit, through: min(end, .now)) >= habit.limit
            guard done || (back > 0 && ((habit.isAuto && isCertain(habit)) || start >= habit.start)) else { continue }
            total += 1
            if done { met += 1 }
        }
        return (met, total)
    }

    /// Koliko je nedelja zaredom dogovor ispunjen. Tekuća nedelja koja još traje ne prekida niz.
    private func weekStreak(_ habit: Habit) -> Int {
        let now = Self.weekStart(.now)
        var count = 0
        // Health se čita četiri nedelje unazad.
        for back in 0..<(habit.isAuto ? 4 : 52) {
            guard let start = Self.week.date(byAdding: .day, value: -7 * back, to: now), let end = Self.week.date(byAdding: .day, value: 6, to: start) else { break }
            if used(habit, through: min(end, .now)) >= habit.limit {
                count += 1
            } else if back > 0 {
                break
            }
        }
        return count
    }

    /// Navika koju danas treba uraditi: ostalo je taman dana koliko fali, ili je korisnik sam izabrao ovaj trenutak.
    /// Traži se samo na osnovu pouzdanih podataka.
    func due(_ date: Date = .now) -> Habit? {
        let minute = Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
        let mine = book.habits.filter { $0.isKeep && isCertain($0) && isPending($0, on: date) }
        let chosen = mine.first { habit in
            habit.riskDays.contains(Self.isoWeekday(date)) && weekState(habit, at: date) != .met && minute >= habit.riskMinute - 90 && minute <= habit.riskMinute + 180
        }
        if let chosen { return chosen }
        // Prepodne i predveče; između se predlaže obrok. Navika za svaki dan se traži tek predveče.
        return mine.first { habit in
            guard case .tight = weekState(habit, at: date) else { return false }
            return minute >= 16 * 60 || (minute < 11 * 60 && habit.limit < 7)
        }
    }

    /// Koliko dana zaredom je po dogovoru, zaključno sa jučerašnjim ili današnjim; kod navike koja se održava, koliko nedelja.
    func streak(_ habit: Habit) -> Int {
        let today = Calendar.current.startOfDay(for: .now)
        // Prvi `mark` čita podatke navike, pa se prikaz osveži i kad niz dolazi iz memorije.
        let now = mark(habit, on: today)
        if let known = streaks[habit.id], known.day == today, find(habit.id) == habit { return known.count }
        if habit.isKeep {
            let count = weekStreak(habit)
            if find(habit.id) == habit { streaks[habit.id] = (today, count) }
            return count
        }
        var count = 0
        var day = today
        if now == .none { day = previous(day) }
        while count < 365, mark(habit, on: day).isKept {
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
            !habit.isKeep && habit.riskDays.contains(Self.isoWeekday(date)) && answer(habit.id, on: date) == nil
                && minute >= habit.riskMinute - 90 && minute <= habit.riskMinute + 180
        }
    }

    /// 1 je ponedeljak, 7 nedelja.
    static func isoWeekday(_ date: Date) -> Int {
        (Calendar.current.component(.weekday, from: date) + 5) % 7 + 1
    }

    /// Dogovori i ono što se od njih potrošilo. Kad se ovo promeni, stari predlog više ne važi.
    /// Odgovor „nije“ se ne računa: on ne menja šta ima smisla predložiti.
    var fingerprint: String {
        book.habits.map { "\($0.kind.rawValue)\($0.title)\($0.isKeep)\($0.limit)\($0.bedMinute)x\($0.kind == .bed ? 0 : used($0))" }.joined(separator: ",")
    }

    /// Navika čija je granica za ovu nedelju dostignuta; prva je ona gde je najviše pređena. Navika bez izuzetka važi tek kad se prekrši.
    func spent(_ kinds: [Habit.Kind]? = nil) -> Habit? {
        book.habits
            .filter { habit in habit.side == .reduce && used(habit) > 0 && used(habit) >= habit.limit && (kinds?.contains(habit.kind) ?? true) }
            .max { used($0) - $0.limit < used($1) - $1.limit }
    }

    // MARK: Za Claudea

    var line: String {
        guard !book.habits.isEmpty else {
            return "Navike: nije zadao nijednu. Ne pretpostavljaj da neku ima, ni alkohol."
        }
        let parts = book.habits.enumerated().map { index, habit -> String in
            var text = "\(index + 1). \(habit.name) (\(habit.side == .keep ? "održava" : "smanjuje")): \(habit.rule)"
            if habit.isKeep {
                guard isKnown(habit) else { return text + ", ne zna se koliko je urađeno: podaci iz Apple Health-a nisu vidljivi" }
                text += ", ove nedelje \(used(habit))×"
                switch weekState(habit) {
                case .met: text += ", dogovor za ovu nedelju je ispunjen"
                case .open(let need, let days):
                    text += ", fali još \(need)×, a dana \(isPending(habit, on: .now) ? "sa današnjim" : "posle današnjeg") ima \(days)"
                case .tight(let need): text += ", fali još \(need)× i ostalo je taman toliko dana, pa treba danas"
                case .lost: text += isNew(habit) ? ", dogovor je postavljen ove nedelje, pa se broji od ponedeljka" : ", ove nedelje više ne može da se stigne"
                }
                text += happened(habit, on: .now) ? ", danas urađeno" : isPending(habit, on: .now) ? ", danas još nije" : ", danas neće, pa je ne traži do sutra"
                text += ", ispunjenih nedelja zaredom \(streak(habit))"
                if !isCertain(habit) { text += "; treninzi sa sata nisu vidljivi, pa ne tvrdi da nije trenirao" }
            } else if habit.isAuto {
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
        return "Navike (sam ih je izabrao): " + parts.joined(separator: "; ") + "."
    }

    /// Pravilo za asistenta, isto u razgovoru i u predlogu na početnoj.
    static let rule = """
    Navike koje korisnik smanjuje i one koje održava su u podacima. Pominji samo njih: drugu mu ne pripisuj. Drži se dogovora koji je sam postavio. \
    Dozvoljena prilika u okviru granice nije promašaj. Kad pređe granicu, reci to kao činjenicu i vrati ga na dogovor, bez prekora. \
    Svaki predlog mora da bude u skladu sa tim dogovorima, i kad nije o njima: ono što smanjuje ili prekida ne predlaži, ni kao nagradu ni kao deo obroka. \
    Kad je granica za ovu nedelju iskorišćena, ponudi zamenu. \
    Kod navike koju održava dan bez upisa nije promašaj, gleda se cela nedelja. Traži je tek kad u podacima piše da treba danas, i tada daj konkretan termin: \
    danas u slobodnom terminu, inače najmanji oblik koji se računa. Kad je dogovor ispunjen, ne traži više; to je dozvoljeno samo pomenuti. \
    Neispunjena nedelja se ne prenosi i ne nadoknađuje: sledeća kreće od nule. Kad predlog direktno pomaže nekoj navici ili težini, reci to u obrazloženju; ako veze nema, ne izmišljaj je.
    """
}
