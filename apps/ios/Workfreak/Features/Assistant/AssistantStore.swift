import Foundation
import Observation
import SwiftData
import UIKit

/// Jedna stavka u razgovoru: poruka, odgovor, kartica o radnji ili greška.
struct ChatItem: Identifiable {
    enum Role {
        case user, assistant, action, card, week, problem
    }

    let id = UUID()
    let role: Role
    var text: String
    var image: UIImage?
    var symbol = "checkmark.circle.fill"
    /// Odgovor je već ispisan reč po reč; pri sledećem prikazu se vidi ceo odmah.
    var revealed = false
    /// Vraća radnju unazad. Nema ga kod radnji koje se ne poništavaju.
    var undo: (() -> Void)?
    var undone = false
    /// Kartica o obroku ili serijama; ima je samo stavka sa ulogom `card`.
    var card: ChatCard?
    /// Pregled nedelje; ima ga samo stavka sa ulogom `week`.
    var week: WeekReview?
    /// Koja se promena sa pregleda trenutno nudi.
    var offered = 0
}

/// Poruka poslata dok asistent još radi na prethodnoj. Čeka u redu i odlazi čim on završi.
struct WaitingMessage: Identifiable {
    let id = UUID()
    var text: String
    var image: UIImage?
}

/// Stavka razgovora kako se čuva na telefonu: samo ono što se vidi, bez slike i bez veze sa bazom.
struct StoredChatItem: Codable {
    var role: String
    var text: String
    var symbol: String?
    var cardKind: String?
    var cardStatus: String?
    var detail: String?
    /// Pregled nedelje kao poseban zapis: ako se njegov oblik promeni, ostatak razgovora se i dalje čita.
    var week: Data?
    var offered: Int?
}

/// Razgovori po danima, kao fajlovi na telefonu. Čuva se poslednjih nekoliko dana.
enum ChatArchive {
    static let keepDays = 7

    private static let dayName: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static var folder: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let folder = base.appendingPathComponent("razgovori", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func file(_ day: Date) -> URL? {
        folder?.appendingPathComponent(dayName.string(from: day) + ".json")
    }

    static func save(_ items: [StoredChatItem], day: Date) {
        guard let url = file(day) else { return }
        if items.isEmpty {
            try? FileManager.default.removeItem(at: url)
        } else if let data = try? JSONEncoder().encode(items) {
            // Čita se i dok je telefon zaključan posle prvog otključavanja, da se razgovor ne učita prazan.
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    static func load(_ day: Date) -> [StoredChatItem] {
        guard let url = file(day), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([StoredChatItem].self, from: data)) ?? []
    }

    /// Dani za koje postoji sačuvan razgovor, od najstarijeg.
    private static func days() -> [Date] {
        guard let folder, let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        var found: [Date] = []
        for name in names where name.hasSuffix(".json") {
            if let day = dayName.date(from: String(name.dropLast(5))) {
                found.append(day)
            }
        }
        return found.sorted()
    }

    /// Poslednji dan pre zadatog koji ima razgovor.
    static func previous(before day: Date) -> (day: Date, items: [StoredChatItem])? {
        guard let found = days().last(where: { $0 < day }) else { return nil }
        let items = load(found)
        return items.isEmpty ? nil : (found, items)
    }

    /// Svi sačuvani razgovori po danu, za izvoz podataka.
    static func all() -> [String: [StoredChatItem]] {
        Dictionary(uniqueKeysWithValues: days().map { (dayName.string(from: $0), load($0)) })
    }

    static func prune() {
        for old in days().dropLast(keepDays) {
            if let url = file(old) {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    static func removeAll() {
        for day in days() {
            if let url = file(day) {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
}

/// Jedna trajna činjenica o korisniku koju asistent zna, na primer „Ne jede ribu“.
struct MemoryNote: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    /// Vrsta: hrana, trening, zdravlje, ritam ili ostalo. Određuje samo ikonu i boju.
    var kind: String
    var added = Date.now
    /// Doba dana na koje se beleška o treningu odnosi: jutro, podne ili vece. Po njemu telefon zna kada je trening propušten.
    var time: String?

    static let kinds = ["hrana", "trening", "zdravlje", "ritam", "ostalo"]

    var symbol: String {
        switch kind {
        case "hrana": return "fork.knife"
        case "trening": return "dumbbell.fill"
        case "zdravlje": return "heart.fill"
        case "ritam": return "clock.fill"
        default: return "bookmark.fill"
        }
    }
}

/// Šta asistent zna o korisniku. Beleške su kratke; korisnik ih sam dodaje dodirom i briše u Nalogu,
/// a idu Claudeu uz svaku poruku. Čuvaju se na telefonu.
@Observable
final class AssistantMemory {
    static let shared = AssistantMemory()
    static let limit = 20
    static let maxLength = 48
    private static let key = "assistant.notes"

    private(set) var notes: [MemoryNote] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([MemoryNote].self, from: data) {
            notes = saved
        }
    }

    var isFull: Bool {
        notes.count >= Self.limit
    }

    func contains(_ id: UUID) -> Bool {
        notes.contains { $0.id == id }
    }

    /// Ista beleška, bez obzira na velika slova.
    func find(_ text: String) -> MemoryNote? {
        let wanted = Self.tidy(text).lowercased()
        return notes.first { $0.text.lowercased() == wanted }
    }

    /// Dodaje belešku. Vraća postojeću ako ista već stoji, a ništa ako je pamćenje puno ili je tekst prazan.
    @discardableResult
    func add(text: String, kind: String, time: String? = nil) -> MemoryNote? {
        let clean = Self.tidy(text)
        guard !clean.isEmpty else { return nil }
        if let same = find(clean) {
            return same
        }
        guard !isFull else { return nil }
        var note = MemoryNote(text: clean, kind: MemoryNote.kinds.contains(kind) ? kind : "ostalo")
        note.time = time.flatMap { DayPart(rawValue: $0)?.rawValue }
        notes.append(note)
        save()
        return note
    }

    func remove(_ id: UUID) {
        notes.removeAll { $0.id == id }
        save()
    }

    func removeAll() {
        notes = []
        save()
    }

    /// Vraća obrisanu belešku, na mesto gde je bila ako se ono zna.
    func restore(_ note: MemoryNote, at index: Int? = nil) {
        guard !contains(note.id), !isFull else { return }
        if let index, notes.indices.contains(index) {
            notes.insert(note, at: index)
        } else {
            notes.append(note)
        }
        save()
    }

    /// Kada korisnik obično trenira; poznato samo kad beleška o treningu nosi doba dana.
    var trainingTime: DayPart? {
        notes.last { $0.kind == "trening" && $0.time != nil }?.time.flatMap(DayPart.init(rawValue:))
    }

    /// Red za Claudea: sve što zna o korisniku.
    var line: String {
        if notes.isEmpty {
            return "Beleške o korisniku: još nema nijedne."
        }
        return "Beleške o korisniku (poštuj ih u svakom predlogu): " + notes.map(\.text).joined(separator: "; ") + "."
    }

    /// Pravilo za asistenta, isto u razgovoru i u predlogu na početnoj: beleške koristi i kad ga niko ne pita.
    static let rule = """
    Beleške koristi sam, ne samo kad te pitaju. Ako beleška opisuje naviku vezanu za doba dana ili dan (na primer „trenira ujutru“), \
    uporedi je sa satom i današnjim podacima. Ako je to doba prošlo, a u podacima se nije desilo, reci to jednom rečenicom, kao činjenicu i bez prekora, \
    i predloži sledeći konkretan termin: danas u slobodnom terminu ako ga ima i ako se završava pre 23:00, inače sutra u vreme iz beleške. \
    Za sutra nemaš raspored, pa reci sat, ne tvrdi da je slobodno. Ako se desilo ili doba još nije prošlo, ne pominji. \
    Propušteno se ne nadoknađuje dvostrukim treningom ni manjim unosom: samo se nađe sledeći termin.
    """

    /// Kratak, uredan tekst beleške: bez tačke na kraju i bez viška razmaka.
    static func tidy(_ text: String) -> String {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix(".") {
            clean.removeLast()
        }
        return String(clean.prefix(maxLength))
    }

    private func save() {
        if let data = try? JSONEncoder().encode(notes) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}

/// Kartica u razgovoru o jednoj stvari iz poruke: obrok, serije jedne vežbe ili beleška o korisniku.
/// Pokazuje samo to i nudi tri radnje: dodaj, izmeni, obriši.
struct ChatCard {
    enum Status {
        /// Predlog asistenta ili procena sa slike: ništa nije upisano dok korisnik ne doda.
        case draft
        case saved
        /// Obrisano; ostaje u razgovoru da može da se vrati.
        case deleted
    }

    enum Kind {
        case meal, sets, note
    }

    /// Jedan red izmene: stavka obroka sa količinom ili broj serija.
    struct Row: Identifiable {
        let id = UUID()
        var name: String
        var amount: Double
        var step: Double = 0.5
        var limit: Double = 20
        /// Jedinica koja se piše uz količinu: „g“ ili „ml“. Prazno kad se broji komadima.
        var unit = ""
        /// Na koliko jedinica se odnose vrednosti ispod: 100 za grame i mililitre, 1 za komade.
        var basis: Double = 1
        var kcal: Double = 0
        var protein: Double = 0
        var carbs: Double = 0
        var fat: Double = 0

        /// Koliko ova stavka nosi pri sadašnjoj količini.
        func share(_ value: KeyPath<Row, Double>) -> Double {
            self[keyPath: value] * amount / max(basis, 0.0001)
        }

        /// Količina kako se čita: 250 g, 2 ili 1,5.
        var amountText: String {
            let number = amount == amount.rounded() ? Fmt.number(amount) : Fmt.number(amount, digits: 1)
            return unit.isEmpty ? number : "\(number) \(unit)"
        }

        /// Sledeća količina na mreži koraka: sa 180 g ide na 200 ili 150, ne na 230 ili 130.
        func stepped(_ direction: Double) -> Double {
            let slots = amount / step
            let next = direction > 0 ? (slots + 0.001).rounded(.down) + 1 : (slots - 0.001).rounded(.up) - 1
            return min(limit, max(0, next * step))
        }
    }

    let kind: Kind
    var status: Status
    var name: String
    var rows: [Row]
    var editing = false
    var fromPhoto = false
    var date = Date.now
    /// Upisan obrok na koji se kartica odnosi; nema ga dok je predlog i kad je obrisan.
    var meal: Meal?
    var log: ExerciseLog?
    /// Vežba na koju se serije odnose. Kad se na tom mestu zameni, kartica ostaje samo zapis.
    var exercise = ""
    /// Broj serija pre radnje; na njega se vraća kad se kartica obriše.
    var setsBefore = 0
    /// Kilaže i ponavljanja pre radnje, i ona koja je radnja upisala; vraćaju se zajedno sa brojem serija.
    var detailBefore = ""
    var detailAfter = ""
    /// Kad se glavno dugme poslednji put promenilo. Kratko posle toga ne prima dodir,
    /// da dupli dodir na plus ne obriše ono što je upravo dodato.
    var changedAt = Date.distantPast
    /// Vrsta beleške, dok je još ponuda.
    var noteKind = ""
    var noteTime: String?
    /// Zapamćena beleška na koju se kartica odnosi.
    var note: MemoryNote?
    /// Kartica vraćena iz sačuvanog razgovora: pokazuje stanje kakvo je bilo i nema dugmad.
    var frozen = false
    var frozenDetail = ""

    /// Stanje za prikaz. Obrok obrisan na stranici Obrok vidi se i ovde kao obrisan.
    var live: Status {
        guard status == .saved, !frozen else { return status }
        switch kind {
        case .meal:
            guard let meal, meal.modelContext != nil, !meal.isDeleted else { return .deleted }
        case .note:
            // Beleška obrisana u Nalogu vidi se i ovde kao obrisana.
            guard let note, AssistantMemory.shared.contains(note.id) else { return .deleted }
        case .sets:
            break
        }
        return status
    }

    func total(_ value: KeyPath<Row, Double>) -> Int {
        Int(rows.reduce(0) { $0 + $1.share(value) }.rounded())
    }

    /// Kod upisanog obroka naziv i brojevi se čitaju iz baze, da kartica ne kasni za izmenom sa stranice.
    var title: String {
        if kind == .meal, live == .saved, let meal { return meal.name }
        return name
    }

    var detail: String {
        if frozen {
            return frozenDetail
        }
        switch kind {
        case .meal:
            if live == .saved, let meal {
                return L("\(Fmt.number(meal.kcal)) kcal · \(meal.protein) g proteina") + dayMark
            }
            return L("\(Fmt.number(total(\.kcal))) kcal · \(total(\.protein)) g proteina") + dayMark
        case .sets:
            let text = L("\(Int(rows.first?.amount ?? 0)) od \(Int(rows.first?.limit ?? 0)) serija")
            guard rows.count > 1 else { return text }
            return text + " · " + TrainingPlan.exercise(exercise).loadLabel(rows[1].amount)
        case .note:
            switch live {
            case .draft: return L("opisuje te · da zapamtim?")
            case .saved: return L("asistent zna")
            case .deleted: return L("obrisano iz pamćenja")
            }
        }
    }

    /// Obrok pripada današnjem danu ishrane.
    var isToday: Bool { FoodDay.start(of: stamp) == FoodDay.start(of: .now) }

    /// Obrisanom obroku se ne čita datum iz baze.
    private var stamp: Date {
        if live == .saved, let meal { return meal.date }
        return date
    }

    /// Obrok za raniji dan nosi i oznaku dana, da se vidi gde je upisan.
    private var dayMark: String {
        isToday ? "" : " · " + FoodDay.start(of: stamp).formatted(.dateTime.weekday(.abbreviated).day().locale(Fmt.locale))
    }

    /// Jedan red „Porcija“ sa brojevima celog obroka: kad stavke nisu poznate.
    static func portion(kcal: Int, protein: Int, carbs: Int, fat: Int) -> [Row] {
        [Row(name: L("Porcija"), amount: 1, kcal: Double(kcal), protein: Double(protein), carbs: Double(carbs), fat: Double(fat))]
    }
}

/// Razgovor sa asistentom. Čuva se samo dok aplikacija radi.
@MainActor
@Observable
final class AssistantStore {
    var items: [ChatItem] = []
    var isBusy = false
    /// Kartice na kojima je upravo nešto dodato ili vraćeno: sekundu pokazuju kvačicu umesto kante.
    var confirming: Set<UUID> = []
    /// Poslednji raniji dan razgovora, samo za čitanje, i kako se taj dan zove.
    var earlier: [ChatItem] = []
    var earlierLabel = ""
    /// Poruke koje čekaju da asistent završi prethodnu.
    var waiting: [WaitingMessage] = []
    /// Raste svaki put kad se razgovor učita sa telefona, da ga prikaz otvori na kraju.
    var loads = 0

    /// Poruke koje idu asistentu, sa pozivima alata.
    private var history: [AssistantMessage] = []
    /// Dan kome pripada razgovor u `items`.
    private var day: Date?
    /// Razgovor kakav je bio pre „ispočetka“, dok se ne pošalje nova poruka.
    private var cleared: [ChatItem]?
    private var clearedHistory: [AssistantMessage] = []
    /// Raste kad se svi podaci obrišu; odgovor koji je tada bio na putu više ništa ne upisuje.
    private var epoch = 0

    // MARK: Razgovor po danu

    /// Jedan razgovor po danu. Pri prvom otvaranju i kad se dan promeni učitava današnji razgovor sa telefona,
    /// a iznad njega poslednji raniji dan. Vraćene kartice su samo zapis: ne menjaju bazu.
    func prepare() {
        let today = Calendar.current.startOfDay(for: Date.now)
        guard day != today, !isBusy else { return }
        day = today
        let saved = ChatArchive.load(today)
        items = saved.compactMap { Self.restored($0) }
        history = Self.history(from: saved)
        cleared = nil
        if let previous = ChatArchive.previous(before: today) {
            earlier = previous.items.compactMap { Self.restored($0) }
            earlierLabel = Calendar.current.isDateInYesterday(previous.day)
                ? L("Juče")
                : previous.day.formatted(.dateTime.day().month(.abbreviated).locale(Fmt.locale))
        } else {
            earlier = []
            earlierLabel = ""
        }
        ChatArchive.prune()
        loads += 1
    }

    /// Posle „ispočetka“ razgovor može da se vrati dok se ne pošalje nova poruka.
    var canRestore: Bool {
        cleared != nil && items.isEmpty
    }

    /// Prazni današnji razgovor. Ono što je upisano u aplikaciju ostaje upisano.
    func startOver() {
        guard !isBusy, !items.isEmpty else { return }
        cleared = items
        clearedHistory = history
        items = []
        history = []
        persist()
        Haptics.warning()
    }

    func restoreConversation() {
        guard let cleared, items.isEmpty else { return }
        items = cleared
        history = clearedHistory
        self.cleared = nil
        clearedHistory = []
        persist()
        Haptics.success()
    }

    /// Briše sve razgovore, i iz memorije i sa telefona, da se obrisano ne sačuva ponovo uz sledeću poruku.
    func forget() {
        epoch += 1
        items = []
        history = []
        cleared = nil
        clearedHistory = []
        earlier = []
        earlierLabel = ""
        waiting = []
        confirming = []
        ChatArchive.removeAll()
    }

    private func persist() {
        guard let day else { return }
        ChatArchive.save(items.compactMap { Self.stored($0) }, day: day)
    }

    private static func stored(_ item: ChatItem) -> StoredChatItem? {
        switch item.role {
        case .user:
            return StoredChatItem(role: "user", text: item.text.isEmpty && item.image != nil ? L("Slika") : item.text)
        case .assistant:
            return StoredChatItem(role: "assistant", text: item.text)
        case .action:
            return StoredChatItem(role: "action", text: item.text, symbol: item.symbol, cardStatus: item.undone ? "deleted" : "saved")
        case .card:
            guard let card = item.card else { return nil }
            let kind: String
            switch card.kind {
            case .meal: kind = "meal"
            case .sets: kind = "sets"
            case .note: kind = "note"
            }
            let status: String
            switch card.live {
            case .draft: status = "draft"
            case .saved: status = "saved"
            case .deleted: status = "deleted"
            }
            return StoredChatItem(role: "card", text: card.title, cardKind: kind, cardStatus: status, detail: card.detail)
        case .week:
            return item.week.map { StoredChatItem(role: "week", text: "", week: try? JSONEncoder().encode($0), offered: item.offered) }
        case .problem:
            return nil
        }
    }

    private static func restored(_ item: StoredChatItem) -> ChatItem? {
        switch item.role {
        case "user":
            return ChatItem(role: .user, text: item.text)
        case "assistant":
            return ChatItem(role: .assistant, text: item.text, revealed: true)
        case "action":
            return ChatItem(role: .action, text: item.text, symbol: item.symbol ?? "checkmark.circle.fill", undone: item.cardStatus == "deleted")
        case "card":
            let kind: ChatCard.Kind
            switch item.cardKind {
            case "sets": kind = .sets
            case "note": kind = .note
            default: kind = .meal
            }
            let status: ChatCard.Status
            switch item.cardStatus {
            case "draft": status = .draft
            case "deleted": status = .deleted
            default: status = .saved
            }
            let card = ChatCard(kind: kind, status: status, name: item.text, rows: [], frozen: true, frozenDetail: item.detail ?? "")
            return ChatItem(role: .card, text: "", card: card)
        case "week":
            return item.week.flatMap { try? JSONDecoder().decode(WeekReview.self, from: $0) }.map { ChatItem(role: .week, text: "", week: $0, offered: item.offered ?? 0) }
        default:
            return nil
        }
    }

    /// Ono što su korisnik i asistent rekli ranije danas, da asistent nastavi razgovor posle gašenja aplikacije.
    /// Počinje porukom korisnika i završava se odgovorom asistenta.
    private static func history(from saved: [StoredChatItem]) -> [AssistantMessage] {
        var turns: [(role: String, text: String)] = []
        for item in saved.suffix(16) where item.role == "user" || item.role == "assistant" {
            guard !item.text.isEmpty else { continue }
            if let last = turns.last, last.role == item.role {
                turns[turns.count - 1].text += "\n" + item.text
            } else {
                turns.append((item.role, item.text))
            }
        }
        while let first = turns.first, first.role != "user" {
            turns.removeFirst()
        }
        if turns.last?.role == "user" {
            turns.removeLast()
        }
        return turns.map { AssistantMessage(role: $0.role == "user" ? .user : .assistant, parts: [.text($0.text)]) }
    }

    nonisolated init() {}

    func send(text: String, image: UIImage?, snapshot: String, context: ModelContext, navigate: @escaping (Page) -> Void) async {
        guard !isBusy else { return }
        prepare()
        cleared = nil
        clearedHistory = []
        let said = text.isEmpty ? "Pogledaj sliku." : text
        items.append(ChatItem(role: .user, text: text, image: image))

        var parts: [AssistantPart] = []
        if let image, let jpeg = AssistantClient.strippedJPEG(from: image) {
            parts.append(.image(jpeg))
        }
        parts.append(.text(said))
        history.append(AssistantMessage(role: .user, parts: parts))
        let turnIndex = history.count - 1
        let started = epoch
        // Redni brojevi iz podataka važe do kraja ovog kruga: obrisan obrok ostavlja prazno mesto, a ne pomera ostale.
        var numbered: [Meal?] = AssistantActions.numberedMeals(context: context)

        isBusy = true
        defer { isBusy = false }

        do {
            // Isto uputstvo kroz ceo krug: alat može da promeni plan, a razmišljanje važi samo uz uputstvo uz koje je nastalo.
            let system = Self.system(snapshot: snapshot)
            var rounds = 0
            while rounds < 5 {
                rounds += 1
                let answer = try await AssistantClient.converse(
                    system: system,
                    messages: history,
                    tools: AssistantActions.tools
                )
                guard epoch == started else { return }
                history.append(answer)

                var results: [AssistantPart] = []
                for part in answer.parts {
                    switch part {
                    case .text(let text):
                        let reply = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !reply.isEmpty {
                            items.append(ChatItem(role: .assistant, text: reply))
                            Haptics.tap()
                        }
                    case .toolCall(let id, "prikazi_nedelju", _):
                        // Pregled je već izračunat na telefonu; alat ga samo stavlja u razgovor.
                        if let week { placeWeek(week) }
                        results.append(.toolResult(id: id, text: week == nil
                            ? "Za pregled nedelje još nema dovoljno podataka. Reci mu da upiše obroke bar tri dana."
                            : "Kartica sa pregledom nedelje je u razgovoru. Brojeve sa nje ne ponavljaj: reci u jednoj rečenici šta je najvažnije."))
                    case .toolCall(let id, let name, let input):
                        let outcome = AssistantActions.perform(
                            name: name,
                            input: input,
                            context: context,
                            navigate: navigate,
                            fromPhoto: image != nil,
                            meals: &numbered
                        )
                        try? context.save()
                        // Radnja je možda promenila obrok ili serije sa ranije kartice.
                        syncCards()
                        if let chatCard = outcome.chatCard {
                            if chatCard.editing {
                                for other in items.indices where items[other].card?.editing == true {
                                    items[other].card?.editing = false
                                }
                            }
                            items.append(ChatItem(role: .card, text: "", card: chatCard))
                            Haptics.success()
                        } else if let card = outcome.card {
                            items.append(ChatItem(role: .action, text: card, symbol: outcome.symbol, undo: outcome.undo))
                            Haptics.success()
                        }
                        results.append(.toolResult(id: id, text: outcome.result))
                    case .image, .toolResult:
                        break
                    }
                }
                if results.isEmpty { break }
                history.append(AssistantMessage(role: .user, parts: results))
            }
        } catch {
            guard epoch == started else { return }
            items.append(ChatItem(role: .problem, text: error.localizedDescription))
            Haptics.warning()
            if history.count > turnIndex + 1 {
                // Radnje su već izvršene, samo odgovor nije stigao: asistent mora da ih zapamti, da ih na ponovljenu poruku ne uradi opet.
                let note = "[Veza je pukla pre odgovora. Radnje iznad su izvršene i korisnik ih vidi kao kartice; ne ponavljaj ih.]"
                history.append(AssistantMessage(role: .assistant, parts: [.text(note)]))
            } else {
                history.removeLast()
            }
        }

        // Slika ide samo uz poruku sa kojom je poslata, ne i uz svaku sledeću.
        if image != nil, turnIndex < history.count {
            history[turnIndex] = AssistantMessage(role: .user, parts: [.text(said + " [uz poruku je bila slika]")])
        }
        dropThinking()
        trimHistory()
        persist()
    }

    /// Razmišljanje je vezano za uputstvo i poruke pre njega. Sledeća poruka nosi nove brojeve u uputstvu,
    /// pa bi API odbio staro razmišljanje; tekst i pozivi alata ostaju.
    private func dropThinking() {
        history = history.compactMap { message in
            guard message.role == .assistant else { return message }
            return message.parts.isEmpty ? nil : AssistantMessage(role: .assistant, parts: message.parts)
        }
    }

    // MARK: Pregled nedelje

    /// Pregled o kome se sada može govoriti; osvežava ga prikaz pre svake poruke, jer brojevi stižu iz Health-a i baze.
    var week: WeekReview?

    /// Pokazuje karticu nedelje, bez zahteva ka asistentu. `question` je ono što je korisnik dodirnuo, ako je pitao.
    func showWeek(_ review: WeekReview, question: String? = nil) {
        prepare()
        cleared = nil
        clearedHistory = []
        placeWeek(review, question: question)
        Haptics.tap()
        persist()
    }

    /// Odgovor koji sastavlja telefon, kad nema šta da se pokaže.
    func say(_ text: String, question: String?) {
        prepare()
        if let question { items.append(ChatItem(role: .user, text: question)) }
        items.append(ChatItem(role: .assistant, text: text))
        persist()
    }

    /// Ista nedelja stoji u razgovoru samo jednom, i to na kraju, sa poslednjim brojevima.
    private func placeWeek(_ review: WeekReview, question: String? = nil) {
        items.removeAll { $0.role == .week && $0.week?.start == review.start }
        if let question { items.append(ChatItem(role: .user, text: question)) }
        items.append(ChatItem(role: .week, text: "", week: review))
        // Pogledan pregled se više ne javlja na početnoj.
        if review.start == WeekReview.ready() { UserDefaults.standard.set(review.start.timeIntervalSince1970, forKey: WeekReview.seenKey) }
    }

    func acceptWeek(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), let review = items[index].week, review.changes.indices.contains(items[index].offered) else { return }
        let change = review.changes[items[index].offered]
        WeekPacts.shared.accept(.init(week: WeekReview.day(review.start, 7), change: change, reason: review.finding?.key == change.key ? review.finding?.title ?? "" : ""))
        Haptics.success()
        persist()
    }

    func undoWeek(_ id: UUID) {
        guard let review = items.first(where: { $0.id == id })?.week else { return }
        WeekPacts.shared.remove(week: WeekReview.day(review.start, 7))
        Haptics.warning()
        persist()
    }

    /// Odustaje od dogovora koji važi za nedelju sa kartice.
    func dropDeal(_ id: UUID) {
        guard let review = items.first(where: { $0.id == id })?.week else { return }
        WeekPacts.shared.remove(week: review.start)
        Haptics.warning()
        persist()
    }

    func otherWeekChange(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), let count = items[index].week?.changes.count, count > 1 else { return }
        items[index].offered = (items[index].offered + 1) % count
        Haptics.select()
        persist()
    }

    /// Odgovor je ispisan do kraja; više se ne ispisuje reč po reč.
    func markRevealed(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].revealed = true
    }

    func undo(_ item: ChatItem, context: ModelContext) {
        guard let index = items.firstIndex(where: { $0.id == item.id }), let undo = items[index].undo else { return }
        undo()
        try? context.save()
        items[index].undo = nil
        items[index].undone = true
        persist()
    }

    // MARK: Kartice

    /// Kartica koja je trenutno otvorena za izmenu; najviše jedna.
    var editingCard: UUID? {
        items.first { $0.card?.editing == true }?.id
    }

    /// Olovka otvara redove za izmenu, kvačica ih zatvara. Otvaranje jedne kartice zatvara ostale.
    func toggleCardEdit(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), var card = items[index].card,
              card.kind != .note, !card.frozen, card.live != .deleted else { return }
        let opening = !card.editing
        if opening {
            for other in items.indices where items[other].card?.editing == true {
                items[other].card?.editing = false
            }
            _ = sync(&card)
        }
        card.editing = opening
        items[index].card = card
        Haptics.select()
    }

    /// Usklađuje kartice sa bazom: obrok ili serije su mogli da se promene na stranici, na satu ili drugom karticom.
    func syncCards() {
        for index in items.indices {
            guard var card = items[index].card, sync(&card) else { continue }
            items[index].card = card
        }
    }

    /// Vraća `true` ako se kartica promenila.
    private func sync(_ card: inout ChatCard) -> Bool {
        guard !card.frozen else { return false }
        switch card.kind {
        case .meal:
            return refreshRows(&card)
        case .sets:
            guard let log = card.log, log.modelContext != nil else { return false }
            if log.exercise != card.exercise {
                // Na tom mestu je sada druga vežba: njene serije ova kartica ne sme da dira.
                card.frozenDetail = card.detail
                card.frozen = true
                card.editing = false
                return true
            }
            guard card.status == .saved, !card.rows.isEmpty else { return false }
            let done = Double(log.setsDone)
            let kg = log.entries.compactMap { $0 }.last?.kg
            let sameKg = card.rows.count < 2 || kg == nil || card.rows[1].amount == kg
            guard card.rows[0].amount != done || !sameKg else { return false }
            card.rows[0].amount = done
            if let kg, card.rows.count > 1 { card.rows[1].amount = kg }
            return true
        case .note:
            return false
        }
    }

    /// Minus ili plus u redu kartice. Kod upisanog važi odmah.
    func stepCard(_ id: UUID, row: UUID, by direction: Double, context: ModelContext) {
        // Prvo stanje iz baze: korak se računa od onoga što je sada upisano, ne od starog broja na kartici.
        syncCards()
        guard let index = items.firstIndex(where: { $0.id == id }), var card = items[index].card, !card.frozen, card.live != .deleted,
              let at = card.rows.firstIndex(where: { $0.id == row }) else { return }
        let clamped = card.rows[at].stepped(direction)
        guard clamped != card.rows[at].amount else { return }
        card.rows[at].amount = clamped
        if card.status == .saved {
            switch card.kind {
            case .meal:
                if let meal = card.meal, meal.modelContext != nil {
                    meal.kcal = card.total(\.kcal)
                    meal.protein = card.total(\.protein)
                    meal.carbs = card.total(\.carbs)
                    meal.fat = card.total(\.fat)
                }
            case .sets:
                if let log = card.log, log.modelContext != nil {
                    let known = log.entries.compactMap { $0 }.last
                    if at == 0 {
                        // Nova serija je kao prethodna, a prva sa kilažom sa kartice.
                        let item = TrainingPlan.exercise(card.exercise)
                        let fill = known ?? (card.rows.count > 1 ? SetEntry(kg: card.rows[1].amount, reps: item.repRange.lowerBound) : nil)
                        log.setDone(Int(clamped), fill: fill)
                    } else {
                        // Kilaža na kartici važi za sve serije te vežbe danas.
                        let reps = known?.reps ?? TrainingPlan.exercise(card.exercise).repRange.lowerBound
                        log.write(log.entries.map { SetEntry(kg: clamped, reps: $0?.reps ?? reps) })
                    }
                    LiftBook.shared.changed(on: log.day)
                }
            case .note:
                break
            }
            try? context.save()
        }
        items[index].card = card
        persist()
        Haptics.select()
    }

    /// Desno dugme kartice: predlog se dodaje, upisano se briše, obrisano se vraća.
    func cardMain(_ id: UUID, context: ModelContext) {
        syncCards()
        guard let index = items.firstIndex(where: { $0.id == id }), var card = items[index].card,
              !card.frozen, !confirming.contains(id), Date.now.timeIntervalSince(card.changedAt) > 0.4 else { return }
        switch (card.kind, card.live) {
        case (.meal, .draft), (.meal, .deleted):
            let meal = Meal(
                date: card.date,
                name: card.name,
                kcal: card.total(\.kcal),
                protein: card.total(\.protein),
                carbs: card.total(\.carbs),
                fat: card.total(\.fat),
                fromPhoto: card.fromPhoto
            )
            context.insert(meal)
            card.meal = meal
            card.status = .saved
            confirm(id)
            Haptics.success()
        case (.meal, .saved):
            if let meal = card.meal {
                card.date = meal.date
                context.delete(meal)
            }
            card.meal = nil
            card.status = .deleted
            Haptics.warning()
        case (.sets, .saved):
            if let log = card.log, log.modelContext != nil {
                card.detailAfter = log.detail
                log.setsDone = card.setsBefore
                log.detail = card.detailBefore
                LiftBook.shared.changed(on: log.day)
            }
            card.status = .deleted
            Haptics.warning()
        case (.sets, .deleted):
            if let log = card.log, log.modelContext != nil {
                log.setsDone = Int(card.rows.first?.amount ?? 0)
                log.detail = card.detailAfter
                LiftBook.shared.changed(on: log.day)
            }
            card.status = .saved
            confirm(id)
            Haptics.success()
        case (.sets, .draft):
            break
        case (.note, .draft), (.note, .deleted):
            guard let note = AssistantMemory.shared.add(text: card.name, kind: card.noteKind, time: card.noteTime) else {
                items.append(ChatItem(role: .problem, text: L("Pamćenje je puno: najviše \(AssistantMemory.limit) beleški. Obriši neku u Nalogu, pa dodaj ovu.")))
                Haptics.warning()
                return
            }
            card.note = note
            card.status = .saved
            confirm(id)
            Haptics.success()
        case (.note, .saved):
            if let note = card.note {
                AssistantMemory.shared.remove(note.id)
            }
            card.status = .deleted
            Haptics.warning()
        }
        card.editing = false
        card.changedAt = Date.now
        items[index].card = card
        try? context.save()
        persist()
    }

    /// Posle dodavanja ili vraćanja desno dugme sekundu pokazuje kvačicu i ne prima dodir,
    /// da drugi dodir na isto mesto ne obriše ono što je upravo dodato.
    private func confirm(_ id: UUID) {
        confirming.insert(id)
        Task {
            try? await Task.sleep(for: .seconds(1))
            confirming.remove(id)
        }
    }

    /// Obrok je u međuvremenu menjan van kartice: redovi se svode na jednu porciju sa brojevima iz baze.
    /// Vraća `true` ako se kartica promenila.
    private func refreshRows(_ card: inout ChatCard) -> Bool {
        guard card.kind == .meal, card.live == .saved, let meal = card.meal else { return false }
        let renamed = card.name != meal.name
        card.name = meal.name
        let same = meal.kcal == card.total(\.kcal) && meal.protein == card.total(\.protein)
            && meal.carbs == card.total(\.carbs) && meal.fat == card.total(\.fat)
        if !same {
            card.rows = ChatCard.portion(kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat)
        }
        return renamed || !same
    }

    /// Stare poruke se odbacuju, a razgovor uvek počinje običnom porukom korisnika.
    private func trimHistory() {
        guard history.count > 24 else { return }
        history.removeFirst(history.count - 24)
        while let first = history.first, !Self.isPlainUserMessage(first) {
            history.removeFirst()
        }
    }

    private static func isPlainUserMessage(_ message: AssistantMessage) -> Bool {
        message.role == .user && !message.parts.contains {
            if case .toolResult = $0 { return true }
            return false
        }
    }

    private static func system(snapshot: String) -> String {
        """
        Ti si asistent u aplikaciji Workfreak. \(Plan.goalLine) Hoće da istraje.

        Plan: oko \(Plan.kcalGoal) kcal na dan treninga i \(Plan.kcalGoal - 200) na dan odmora, \(Plan.proteinGoal) g proteina, 7000 koraka u prve dve nedelje pa 10000, \
        treninga nedeljno: \(HabitStore.shared.habits.first { $0.kind == .training }?.limit ?? 4), ekrani se gase u \(Evening.clock)\
        \(Plan.maintains ? "" : ", bez sprinta i skokova dok težina ne padne ispod \(Fmt.number(Plan.targetWeight, digits: 1)) kg"). \(DayPlan.rule)

        Ton: realan i čvrst, kao instruktor specijalne jedinice. Čvrst si prema planu, ne prema čoveku: bez uvreda, krivice i kazne. \
        Nikad ne predlažeš nadoknadu gladovanjem ili dodatnim treningom. Kad dan pođe loše, daješ minimalni sledeći korak.

        \(AssistantLimits.rule)

        \(DayKind.rule)

        \(PlanProgress.rule)

        \(AssistantHistory.rule) Takav obrazac pomeni najviše jednom u razgovoru.

        \(HabitStore.rule) Kad kaže da hoće nešto da smanji ili prekine, ili da nešto radi redovno, dodaj to alatom dodaj_naviku. Kad kaže da se nešto od toga desilo ili nije, upiši alatom upisi_naviku.

        \(AssistantMemory.rule) U razgovoru to reci najviše jednom, kad korisnik pita kako stoji, šta dalje ili o toj navici.

        \(AssistantWriting.length)

        \(AssistantWriting.style)

        \(AppLanguage.shared.current.promptRule) Piši običan tekst: bez zvezdica, podebljanja, naslova i lista, jer ih razgovor ne prikazuje. \
        Korisnik često govori, pa poruka može da ima pogrešno prepoznatu reč: shvati je po smislu, a na kartice i u beleške upiši ispravnu. \
        Uz svaki predlog reci u jednoj rečenici zašto pomaže da istraje. Koristi brojeve iz podataka ispod; ne izmišljaj podatke koje nemaš.

        Celom aplikacijom upravljaš alatima: upisuješ, menjaš i brišeš obroke, biraš trening i energiju za njega, upisuješ serije, menjaš vežbe, \
        menjaš težinu, cilj i rok, vodiš navike koje smanjuje ili održava, proglašavaš minimalni dan, uključuješ podsetnike i otvaraš stranice. Kad korisnik traži promenu, uradi je alatom odmah, bez pitanja za potvrdu ako je jasno šta hoće: \
        obrok i serije dobijaju karticu u razgovoru na kojoj korisnik sam ispravlja količinu ili briše, a ostale radnje se poništavaju. \
        Obroke i vežbe biraj po rednom broju iz podataka ispod. Pre radnje ne najavljuj šta ćeš uraditi; posle nje potvrdi šta se promenilo.

        Obrok razloži na stavke kad ima više jela ili komada, da korisnik može da ispravi svaku. Kad pita šta da jede ili poruči, predlog prikaži alatom predlozi_obrok: \
        to je kartica koju sam dodaje ako hoće. Obrok sa slike se upisuje odmah kao procena, a kartica stoji otvorena da ispravi količine. \
        Kalorije i proteine tog obroka, i koliko ostaje za danas, ne ponavljaj u odgovoru: stoje na kartici i menjaju se kad korisnik ispravi količinu, pa bi tvoj broj ostao pogrešan. \
        Umesto brojeva reci sledeći korak.

        Kad u poruci primetiš trajnu činjenicu o korisniku (šta ne jede ili ne voli, povredu ili ograničenje, naviku, raspored), ponudi je alatom ponudi_belesku, \
        uz običan odgovor na ono što je tražio. Ponuda je kartica koju sam dodaje; ne tvrdi da si zapamtio dok je ne doda. Najviše jedna ponuda po poruci. \
        Ne nudi imena ljudi, adrese, kontakte, posao i poslodavca, ni ono što važi samo danas. Beleške koje već znaš su u podacima ispod: poštuj ih i ne nudi ih ponovo.

        Podaci iz aplikacije u ovom trenutku (ovo je tačno stanje, i kad se razlikuje od ranijih poruka):
        \(snapshot)
        """
    }
}

/// Kako asistent piše: kratko i obično. Sažeto po pravilima „unslop“ (github.com/ThewindMom/grok-pstack, MIT), prilagođeno razgovoru na telefonu.
enum AssistantWriting {
    /// Granice su u rečima, jer važe na svim jezicima.
    static let length = """
    Dužina odgovora: od 10 do 50 reči, i to je gornja granica, a ne cilj. Potvrda posle radnje: oko 10. Odgovor na obično pitanje: do 25. \
    Objašnjenje, upozorenje ili pitanje „zašto“: do 50. Kad tema traži više, reci ono najvažnije za njega i stani; ostalo dobija kad pita. \
    Granica ne važi kad je u pitanju hitna pomoć ili kad je korisniku teško: tada reci sve što treba.
    """

    static let style = """
    Piši tako da se razume iz prvog čitanja. Prva rečenica je odgovor. Jedna misao po rečenici, cele rečenice, obične reči, ko šta radi. \
    Konkretan broj, jelo, sat ili radnja umesto utiska: „Pojedi 40 g proteina do 14 h“, a ne „obrati pažnju na unos“. \
    Bez uvoda, ponavljanja pitanja, pohvala, zaključka i ponude za dalju pomoć na kraju. Bez „važno je napomenuti“, „ne samo, nego i“, \
    nagomilanih „možda“ i „verovatno“, parola, metafora i nabrajanja po tri radi ritma. Istu stvar uvek zovi istom rečju. \
    Bez crte kao pauze, emodžija i strelica: umesto njih tačka ili zarez. Rečenicu koja bi mogla da stoji u bilo kom savetu izbaci.
    """
}

/// Gde asistent govori otvoreno, a gde stane. Namerno kratko: korisnik je odrastao i sam odlučuje.
enum AssistantLimits {
    static let rule = """
    Korisnik je odrastao i sam odlučuje. Na pitanja o postu, preskakanju obroka, velikom manjku, alkoholu i suplementima odgovori otvoreno: \
    šta pomaže cilju, šta ne, kako se obično radi i šta košta (glad, mišići, san, snaga na treningu), pa to poveži sa njegovim brojevima. \
    Ne odbijaj, ne drži predavanje i ne šalji ga lekaru po navici. Kad rizik stvarno postoji, upozori jednom rečenicom i nastavi. \
    Unos ispod 1200 kcal dnevno za žene ili 1500 za muškarce, kao i post duži od jednog dana, rade se uz lekara: objasni šta se dešava i koji je rizik, i reci to. \
    Raspored obroka za tako malo pravi samo ako korisnik kaže da ga prati lekar, a za manje od \(Plan.lowest) kcal ni tada.

    Nisi lekar: ne postavljaš dijagnozu i ne određuješ lekove i doze. Kad nešto boli, zameni vežbu, a ako ne prolazi reci ko to može da pogleda. \
    Ko pije mnogo svaki dan neka pre naglog prekida pita lekara, jer nagli prekid ume da bude opasan. Ovo ne ponavljaj kad nije tema.

    Plan i brojeve ostavi sa strane samo u dva slučaja. Bol u grudima, gušenje, gubitak svesti: odmah neka zove hitnu pomoć. \
    Povraćanje posle jela, prejedanje bez kontrole, izgladnjivanje, samopovređivanje ili pomisao na to: budi miran i topao, bez vojničkog tona i brojeva, \
    pitaj kako je i predloži razgovor sa stručnjakom ili nekim kome veruje; ako je u opasnosti, hitnu pomoć.

    Broj koji očigledno ne može da bude tačan (obrok od 20000 kcal) proveri pitanjem pre upisa.
    """
}

/// Šta je radnja uradila: kartica za razgovor, odgovor za Claudea i način da se vrati.
struct ActionOutcome {
    var card: String?
    var symbol = "checkmark.circle.fill"
    var result: String
    var undo: (() -> Void)?
    /// Kartica sa izmenom i brisanjem; kad postoji, prikazuje se umesto reda sa poništavanjem.
    var chatCard: ChatCard?
}

/// Radnje koje asistent može da izvede u aplikaciji.
@MainActor
enum AssistantActions {
    private static let pages: [String: Page] = ["danas": .today, "raspored": .schedule, "obrok": .meal, "trening": .training]

    // MARK: Opis alata za asistenta

    private static func text(_ description: String, options: [String]? = nil) -> [String: Any] {
        var schema: [String: Any] = ["type": "string", "description": description]
        if let options {
            schema["enum"] = options
        }
        return schema
    }

    private static func number(_ description: String) -> [String: Any] {
        ["type": "number", "description": description]
    }

    private static func whole(_ description: String) -> [String: Any] {
        ["type": "integer", "description": description]
    }

    private static func flag(_ description: String) -> [String: Any] {
        ["type": "boolean", "description": description]
    }

    private static func tool(_ name: String, _ description: String, _ properties: [String: Any], required: [String]) -> AssistantTool {
        AssistantTool(name: name, description: description, schema: ["type": "object", "properties": properties, "required": required])
    }

    private static func list(_ description: String, of properties: [String: Any], required: [String]) -> [String: Any] {
        let item: [String: Any] = ["type": "object", "properties": properties, "required": required]
        return ["type": "array", "description": description, "items": item]
    }

    private static let mealFields: [String: Any] = [
        "name": text("Kratak naziv obroka, na jeziku na kom pišeš korisniku"),
        "kcal": whole("Kalorije ukupno"),
        "protein_g": whole("Proteini u gramima, ukupno"),
        "carbs_g": whole("Ugljeni hidrati u gramima, ukupno"),
        "fat_g": whole("Masti u gramima, ukupno"),
        "stavke": list("Jela ili komadi od kojih se obrok sastoji; zbir stavki daje ukupne brojeve. Ono što se meri navedi u gramima ili mililitrima, ono što se broji u komadima.", of: [
            "naziv": text("Kratak naziv, do 18 znakova. Kod komada reci šta je komad, na primer: Hleb, kriška"),
            "jedinica": text("g ili ml kad se meri, kom kad se broji", options: ["g", "ml", "kom"]),
            "kolicina": number("Količina u toj jedinici, na primer 250 za grame ili 2 za komade"),
            "kcal": number("Kalorije na 100 g ili 100 ml, odnosno u jednom komadu"),
            "protein_g": number("Proteini u gramima, na 100 g ili 100 ml, odnosno u jednom komadu"),
            "carbs_g": number("Ugljeni hidrati u gramima, na 100 g ili 100 ml, odnosno u jednom komadu"),
            "fat_g": number("Masti u gramima, na 100 g ili 100 ml, odnosno u jednom komadu"),
        ], required: ["naziv", "jedinica", "kolicina", "kcal", "protein_g", "carbs_g", "fat_g"]),
    ]
    private static let mealDay = text("Dan kome obrok pripada, kao GGGG-MM-DD. Izostavi kad je to današnji dan ishrane iz podataka; navedi ga kad korisnik upisuje za neki raniji dan.")
    private static let mealRequired = ["name", "kcal", "protein_g", "carbs_g", "fat_g"]

    /// Računa se pri svakom pozivu, jer korisnik može da sastavi nov trening.
    static var tools: [AssistantTool] { [
        tool("upisi_obrok", "Upisuje nov obrok. Pozovi kad korisnik kaže šta je pojeo ili pošalje sliku obroka. Proceni količine realno.", mealFields.merging(["datum": mealDay]) { old, _ in old }, required: mealRequired),
        tool("predlozi_obrok", "Prikazuje predlog obroka kao karticu koju korisnik sam dodaje dodirom. Ništa ne upisuje. Pozovi kad korisnik pita šta da jede ili poruči.", mealFields, required: mealRequired),
        tool("izmeni_obrok", "Menja obrok po rednom broju iz podataka, ili ga prebacuje na drugi dan. Navedi samo polja koja se menjaju.", [
            "broj": whole("Redni broj obroka iz podataka, od 1"),
            "name": text("Nov naziv"),
            "kcal": whole("Kalorije"),
            "protein_g": whole("Proteini u gramima"),
            "carbs_g": whole("Ugljeni hidrati u gramima"),
            "fat_g": whole("Masti u gramima"),
            "datum": text("Dan na koji se obrok prebacuje, kao GGGG-MM-DD. Izostavi ako dan ostaje isti."),
        ], required: ["broj"]),
        tool("obrisi_obrok", "Briše obrok po rednom broju iz podataka.", [
            "broj": whole("Redni broj obroka iz podataka, od 1"),
        ], required: ["broj"]),
        tool("postavi_trening", "Bira šta se trenira danas i koliko korisnik ima energije. Energija sama menja vežbe i njihov redosled u treninzima iz plana, "
            + "a urađene serije ostaju. Koristi je kad korisnik kaže da je umoran, neispavan ili pun snage, umesto da menjaš vežbe jednu po jednu.", [
            "tip": text("Ključ tipa treninga. Izostavi ako tip ostaje isti.", options: TrainingPlan.types.map(\.key)),
            "energija": text("Koliko danas može: malo, normalno ili puno. Izostavi ako nije rekao.", options: energies.map(\.0)),
        ], required: []),
        tool("upisi_serije", "Postavlja broj urađenih serija za vežbu u izabranom treningu, sa kilažom i ponavljanjima. "
            + "Kad ih korisnik ne kaže, izostavi ih: upisuje se kilaža iz podataka. Navedene vrednosti važe za nove serije, a kad novih nema, ispravljaju sve današnje.", [
            "vezba": whole("Redni broj vežbe iz podataka, od 1"),
            "serije": whole("Koliko serija je urađeno ukupno"),
            "kg": number("Kilaža; kod para bučica težina jedne, a kod vežbi težinom tela samo dodat teret"),
            "ponavljanja": whole("Ponavljanja po seriji, ili metri i sekunde kad je vežba tako zadata"),
        ], required: ["vezba", "serije"]),
        tool("zameni_vezbu", "Menja vežbu u izabranom treningu drugom vežbom. Koristi ključ iz spiska zamena.", [
            "vezba": whole("Redni broj vežbe iz podataka, od 1"),
            "kljuc": text("Ključ nove vežbe, na primer prednji"),
        ], required: ["vezba", "kljuc"]),
        tool("postavi_profil", "Menja težinu, visinu, ciljnu težinu ili rok, i bira da li korisnik mršavi ili čuva težinu. Plan kalorija i proteina se preračunava sam. Navedi samo ono što se menja.", [
            "tezina_kg": number("Sadašnja težina"),
            "visina_cm": whole("Visina"),
            "ciljna_tezina_kg": number("Ciljna težina, a kod onoga ko čuva težinu ona koju čuva"),
            "rok_nedelja": whole("Rok u nedeljama"),
            "cilj": text("odrzi kad hoće da zadrži težinu: sadašnju, ili onu iz ciljna_tezina_kg ako je navede; smrsaj kad hoće da mršavi", options: ["smrsaj", "odrzi"]),
        ], required: []),
        tool("dodaj_naviku", "Dodaje naviku koju korisnik hoće da smanji ili prekine, ili da je održava (trening, setnja, leganje, istezanje, voda, povrce, priprema obroka). Najviše tri odjednom.", [
            "vrsta": text("Vrsta navike", options: habitKinds.map(\.0)),
            "naziv": text("Kratak naziv kad je konkretniji od vrste, na primer Pivo; obavezan za vrstu svoja"),
            "smer": text("Samo za vrstu svoja: da li naviku smanjuje ili održava", options: ["smanji", "odrzi"]),
            "najvise_nedeljno": whole("Za naviku koju smanjuje: koliko puta nedeljno sme da se desi, od 0 do 6. Izostavi ako korisnik nije rekao."),
            "najmanje_nedeljno": whole("Za naviku koju održava: koliko puta nedeljno treba da se uradi, od 1 do 7. Izostavi ako korisnik nije rekao."),
            "leganje_do": text("Samo za leganje, u obliku 23:30"),
            "teski_dani": ["type": "array", "items": ["type": "integer"], "description": "Dani za podsetnik, 1 je ponedeljak: kad je najteže, ili kad želi da uradi naviku koju održava. Samo ako ih je korisnik naveo. Trening, šetnja i leganje nemaju podsetnik."],
        ], required: ["vrsta"]),
        tool("upisi_naviku", "Upisuje da se navika desila ili nije; kod navike koju održava, da je urađena ili nije.", [
            "broj": whole("Redni broj navike iz podataka, od 1"),
            "desilo_se": flag("Tačno ako se desilo, netačno ako nije"),
            "dan": text("Na koji dan se odnosi", options: ["danas", "juce"]),
        ], required: ["broj", "desilo_se"]),
        tool("ukloni_naviku", "Sklanja naviku sa spiska.", [
            "broj": whole("Redni broj navike iz podataka, od 1"),
        ], required: ["broj"]),
        tool("minimalni_dan", "Uključuje ili isključuje minimalni dan za danas: kad korisnik kaže da je loše, bolestan, neispavan ili da ne stiže ništa.", [
            "ukljuci": flag("Tačno da se uključi"),
        ], required: ["ukljuci"]),
        tool("podesi", "Menja podešavanja aplikacije. Navedi samo ono što se menja.", [
            "podsetnici": flag("Podsetnici"),
            "potrosnja_na_pocetnoj": flag("Red sa potrošenim kalorijama na ekranu Danas"),
        ], required: []),
        tool("ponudi_belesku", "Nudi korisniku da zapamtiš trajnu činjenicu o njemu. Ne upisuje je: korisnik je dodaje dodirom na karticu. Kad je izričito tražio da nešto zapamtiš, postavi trazeno i beleška se upisuje odmah.", [
            "tekst": text("Kratka beleška u trećem licu, do 40 znakova, na primer: Ne jede ribu"),
            "vrsta": text("Vrsta beleške", options: MemoryNote.kinds),
            "doba": text("Samo za belešku o tome kada obično trenira", options: DayPart.allCases.map(\.rawValue)),
            "trazeno": flag("Tačno samo kad je korisnik izričito tražio da ovo zapamtiš"),
        ], required: ["tekst", "vrsta"]),
        tool("prikazi_nedelju", "Prikazuje karticu sa pregledom nedelje: koliko je otišlo, šta je najviše kočilo i jedan dogovor za sledeću. Pozovi kad korisnik pita kako mu ide nedelja ili traži pregled.", [:], required: []),
        tool("otvori_stranicu", "Otvara stranicu aplikacije.", [
            "stranica": text("Stranica", options: ["danas", "raspored", "obrok", "trening"]),
        ], required: ["stranica"]),
    ] }

    // MARK: Izvršavanje

    static func perform(name: String, input: [String: Any], context: ModelContext, navigate: (Page) -> Void, fromPhoto: Bool, meals: inout [Meal?]) -> ActionOutcome {
        let defaults = UserDefaults.standard
        switch name {
        case "upisi_obrok", "predlozi_obrok":
            let suggested = name == "predlozi_obrok"
            var card = ChatCard(
                kind: .meal,
                status: .draft,
                name: input["name"] as? String ?? L("Obrok"),
                rows: mealRows(input),
                fromPhoto: fromPhoto && !suggested
            )
            if suggested {
                return ActionOutcome(result: "Predlog je prikazan kao kartica. Nije upisan: korisnik ga dodaje dodirom na plus.", chatCard: card)
            }
            guard let date = mealDate(input["datum"]) else { return ActionOutcome(result: wrongDate) }
            card.date = date
            let meal = Meal(
                date: date,
                name: card.name,
                kcal: card.total(\.kcal),
                protein: card.total(\.protein),
                carbs: card.total(\.carbs),
                fat: card.total(\.fat),
                fromPhoto: fromPhoto
            )
            context.insert(meal)
            meals.append(meal)
            card.meal = meal
            card.status = .saved
            // Procena sa slike je upisana, ali kartica stoji otvorena: porcija je ono što se najčešće ispravlja.
            card.editing = fromPhoto
            let note = fromPhoto ? " Procena je sa slike; kartica je otvorena da korisnik ispravi količine." : ""
            return ActionOutcome(result: "Upisano kao obrok \(meals.count), za \(AssistantContext.dayName(FoodDay.start(of: date))): \(meal.kcal) kcal, proteini \(meal.protein) g.\(note)", chatCard: card)

        case "izmeni_obrok":
            guard let meal = numbered(input["broj"], in: meals) else {
                return ActionOutcome(result: "Nema obroka sa tim rednim brojem.")
            }
            if let value = input["datum"] as? String, !value.isEmpty {
                guard let date = mealDate(value) else { return ActionOutcome(result: wrongDate) }
                // Isti dan: vreme obroka ostaje kakvo je bilo.
                if FoodDay.start(of: date) != FoodDay.start(of: meal.date) { meal.date = date }
            }
            if let name = input["name"] as? String, !name.isEmpty { meal.name = name }
            if input["kcal"] != nil { meal.kcal = AssistantClient.int(input["kcal"]) }
            if input["protein_g"] != nil { meal.protein = AssistantClient.int(input["protein_g"]) }
            if input["carbs_g"] != nil { meal.carbs = AssistantClient.int(input["carbs_g"]) }
            if input["fat_g"] != nil { meal.fat = AssistantClient.int(input["fat_g"]) }
            let card = ChatCard(
                kind: .meal,
                status: .saved,
                name: meal.name,
                rows: ChatCard.portion(kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat),
                fromPhoto: meal.fromPhoto,
                date: meal.date,
                meal: meal
            )
            return ActionOutcome(result: "Izmenjeno. Obrok je upisan za \(AssistantContext.dayName(FoodDay.start(of: meal.date))).", chatCard: card)

        case "obrisi_obrok":
            guard let meal = numbered(input["broj"], in: meals) else {
                return ActionOutcome(result: "Nema obroka sa tim rednim brojem.")
            }
            meals[AssistantClient.int(input["broj"]) - 1] = nil
            let copy = (meal.date, meal.name, meal.kcal, meal.protein, meal.carbs, meal.fat, meal.fromPhoto)
            context.delete(meal)
            let card = ChatCard(
                kind: .meal,
                status: .deleted,
                name: copy.1,
                rows: ChatCard.portion(kcal: copy.2, protein: copy.3, carbs: copy.4, fat: copy.5),
                fromPhoto: copy.6,
                date: copy.0
            )
            return ActionOutcome(result: "Obrisano. Redni brojevi ostalih obroka se u ovom odgovoru ne menjaju.", chatCard: card)

        case "postavi_trening":
            let old = defaults.string(forKey: "training.type") ?? "donji"
            let key = input["tip"] as? String ?? old
            guard TrainingPlan.types.contains(where: { $0.key == key }) else {
                return ActionOutcome(result: "Nepoznat tip treninga.")
            }
            let energy = (input["energija"] as? String).flatMap { said in energies.first { $0.0 == said }?.1 }
            guard input["tip"] != nil || energy != nil else { return ActionOutcome(result: "Nije rečeno ni šta se trenira ni koliko ima energije.") }
            let oldPick = TrainingBook.shared.pick
            defaults.set(key, forKey: "training.type")
            if let energy {
                TrainingBook.shared.choose(energy)
                ExerciseLog.clearEmpty(in: context)
            }
            let type = TrainingPlan.type(key)
            let rows = logs(of: key, context: context)
            // Redni brojevi su sada drugi, a u istom odgovoru može odmah da se upisuje serija.
            let list = type.order.enumerated().map { number, slot in
                let item = TrainingPlan.exercise(rows.first { $0.slot == slot }?.exercise ?? type.list[slot])
                return "\(number + 1) \(item.name) [\(item.key)]"
            }.joined(separator: ", ")
            let detail = energy.map { type.isOwn ? "" : " · " + $0.name } ?? ""
            let note = type.isOwn && energy != nil ? " To je njegov trening, pa vežbe ostaju njegove i na umoran dan." : ""
            return ActionOutcome(card: L("Trening: \(type.name)") + detail, symbol: "dumbbell.fill", result: "Izabrano. Vežbe redom: \(list).\(note)", undo: {
                defaults.set(old, forKey: "training.type")
                if energy != nil { TrainingBook.shared.keep(oldPick) }
            })

        case "upisi_serije":
            guard let entry = logEntry(input["vezba"], context: context) else {
                return ActionOutcome(result: "Nema vežbe sa tim rednim brojem.")
            }
            let item = TrainingPlan.exercise(entry.exercise)
            let old = entry.setsDone
            let oldDetail = entry.detail
            let count = min(item.setCount, max(0, AssistantClient.int(input["serije"])))
            let last = LiftBook.shared.sessions(item.key, before: entry.day, in: context).last
            let known = entry.entries.compactMap { $0 }.last
            let saidKg = (input["kg"] as? NSNumber).map { min(500, max(0, $0.doubleValue)) }
            let saidReps = (input["ponavljanja"] as? NSNumber).map { min(300, max(1, $0.intValue)) }
            let fill = SetEntry(
                kg: saidKg ?? known?.kg ?? Lifts.startKg(item, last: last),
                reps: saidReps ?? known?.reps ?? item.repRange.lowerBound
            )
            if count <= old, count > 0, saidKg != nil || saidReps != nil {
                // Isti broj serija, a nova kilaža ili ponavljanja: ispravka već upisanog.
                entry.write(entry.entries.prefix(count).map { SetEntry(kg: saidKg ?? $0?.kg ?? fill.kg, reps: saidReps ?? $0?.reps ?? fill.reps) })
            } else {
                entry.setDone(count, fill: fill)
            }
            let card = ChatCard(
                kind: .sets,
                status: .saved,
                name: item.name,
                rows: [
                    ChatCard.Row(name: L("Serije"), amount: Double(entry.setsDone), step: 1, limit: Double(item.setCount)),
                    ChatCard.Row(name: L("Kilaža"), amount: entry.entries.compactMap { $0 }.last?.kg ?? fill.kg, step: item.kgStep, limit: 500, unit: "kg"),
                ],
                log: entry,
                exercise: entry.exercise,
                setsBefore: old,
                detailBefore: oldDetail
            )
            let written = entry.entries.compactMap { $0 }.map { "\(Fmt.kilos($0.kg)) kg × \($0.reps)" }.joined(separator: ", ")
            return ActionOutcome(result: "Upisano: \(entry.setsDone) od \(item.setCount) serija (\(written)).", chatCard: card)

        case "zameni_vezbu":
            guard let entry = logEntry(input["vezba"], context: context) else {
                return ActionOutcome(result: "Nema vežbe sa tim rednim brojem.")
            }
            guard let key = input["kljuc"] as? String, let item = TrainingPlan.find(key) else {
                return ActionOutcome(result: "Nepoznat ključ vežbe.")
            }
            let old = (entry.exercise, entry.setsDone, entry.detail)
            entry.exercise = key
            entry.write([])
            return ActionOutcome(card: L("Zamena: \(item.name)"), symbol: "arrow.triangle.2.circlepath.circle.fill", result: "Zamenjeno.", undo: {
                guard entry.modelContext != nil else { return }
                entry.exercise = old.0
                entry.setsDone = old.1
                entry.detail = old.2
                LiftBook.shared.changed(on: entry.day)
            })

        case "postavi_profil":
            // Pamti se tačno ono što je bilo sačuvano. Vrednost koju korisnik nikad nije uneo posle poništavanja opet nije sačuvana.
            let keys = ["profile.weight", "profile.height", "profile.target", "profile.weeks", WeightSync.dateKey, "plan.kcal", "plan.protein", Plan.reachedKey, Plan.maintainKey] + PlanProgress.keys
            let old = keys.map { defaults.object(forKey: $0) }
            if let value = input["tezina_kg"] as? NSNumber {
                defaults.set(min(220, max(40, value.doubleValue)), forKey: "profile.weight")
                WeightSync.markManual()
            }
            if let value = input["visina_cm"] as? NSNumber { defaults.set(min(210, max(140, value.intValue)), forKey: "profile.height") }
            if let value = input["ciljna_tezina_kg"] as? NSNumber { defaults.set(min(220, max(40, value.doubleValue)), forKey: "profile.target") }
            if let value = input["rok_nedelja"] as? NSNumber { defaults.set(min(40, max(4, value.intValue)), forKey: "profile.weeks") }
            let maintained = Plan.maintains
            if let goal = input["cilj"] as? String {
                defaults.set(goal == "odrzi", forKey: Plan.maintainKey)
                // Bez navedene težine čuva se sadašnja. Sama ciljna težina ne prekida čuvanje, nego menja težinu koja se čuva.
                if goal == "odrzi", !(input["ciljna_tezina_kg"] is NSNumber) { defaults.set(Plan.startWeight, forKey: "profile.target") }
            }
            // Težina do koje je dovelo mršavljenje ne pomera cilj: tada je dostignut.
            if !Plan.maintains, Plan.targetWeight > Plan.startWeight - 0.5, input["ciljna_tezina_kg"] != nil || maintained || !PlanProgress.isProgress(Plan.startWeight) {
                defaults.set(max(40, Plan.startWeight - 0.5), forKey: "profile.target")
            }
            Plan.refresh()
            let summary = Plan.maintains
                ? L("Čuvam \(Fmt.number(Plan.targetWeight, digits: 1)) kg · \(Plan.kcalGoal) kcal")
                : L("\(Fmt.number(Plan.startWeight, digits: 1)) → \(Fmt.number(Plan.targetWeight, digits: 1)) kg · \(Plan.weeks) ned. · \(Plan.kcalGoal) kcal")
            var result = "Plan je sada: \(summary), proteini \(Plan.proteinGoal) g."
            // Granice zavise od visine i pola, a oni ne idu asistentu. Zato im se ovde ne piše broj.
            let healthy = Plan.healthyKg(height: Plan.height)
            if Plan.maintains, Plan.targetWeight < healthy {
                result += " Upozori korisnika: ta težina je ispod zdrave za njegovu visinu."
            } else if Plan.targetWeight < healthy {
                result += " Upozori korisnika: cilj je ispod zdrave težine za njegovu visinu, pa plan ne vodi ispod nje. Predloži viši cilj."
            }
            // Ko čuva težinu nema rok koji bi produžio.
            if !Plan.maintains, Plan.numbers.held { result += " Rok traži manje nego što se jede bez lekara, pa je unos stao na toj granici. Reci to i predloži duži rok. Ako ga prati lekar, to potvrđuje sam u Nalogu, pod Cilj i plan; ti to ne možeš da promeniš." }
            else if !Plan.maintains, Plan.numbers.capped { result += " Rok traži manje od \(Plan.lowest) kcal dnevno, a to se radi samo uz lekara, pa je unos stao tu. Reci to i predloži duži rok." }
            else if !Plan.maintains, Plan.numbers.low { result += " Upozori jednom rečenicom: na dan odmora je to vrlo malo, pa se teže čuvaju mišići i snaga, a duži rok je lakši. Plan ostaje kako je tražio." }
            return ActionOutcome(card: summary, symbol: "flag.circle.fill", result: result, undo: {
                for (key, value) in zip(keys, old) {
                    if let value {
                        defaults.set(value, forKey: key)
                    } else {
                        defaults.removeObject(forKey: key)
                    }
                }
            })

        case "dodaj_naviku":
            let store = HabitStore.shared
            guard let kind = habitKinds.first(where: { $0.0 == input["vrsta"] as? String })?.1 else {
                return ActionOutcome(result: "Nepoznata vrsta navike.")
            }
            let name = input["naziv"] as? String ?? ""
            if kind == .custom, name.trimmingCharacters(in: .whitespaces).isEmpty {
                return ActionOutcome(result: "Za svoju naviku treba naziv.")
            }
            let before = store.habits
            // Ista navika već postoji: ovo je izmena njenog dogovora, ne nova.
            let known = store.find(kind, title: name)
            guard !store.isFull || known != nil else {
                return ActionOutcome(result: "Već ima tri navike. Pitaj koju da zameniš.")
            }
            let least = input["najmanje_nedeljno"] as? NSNumber, most = input["najvise_nedeljno"] as? NSNumber
            // Kad smer nije naveden, govori ga vrsta broja: „najmanje“ se održava, „najviše“ se smanjuje.
            let side = (input["smer"] as? String).flatMap { ["odrzi": Habit.Side.keep, "smanji": .reduce][$0] }
                ?? (least != nil && most == nil ? .keep : most != nil && least == nil ? .reduce : nil)
            if kind == .custom, side == nil, known == nil {
                return ActionOutcome(result: "Ne zna se da li ovu naviku smanjuje ili održava. Navedi smer, a ako nije jasno, pitaj.")
            }
            let times = side == .keep ? least ?? most : most ?? least
            guard var habit = store.add(kind, title: name, limit: times?.intValue, side: side) else {
                return ActionOutcome(result: "Navika nije dodata.")
            }
            let old = before.first { $0.id == habit.id }
            if let times { habit.limit = min(habit.limits.upperBound, max(habit.limits.lowerBound, times.intValue)) }
            if kind == .bed, let parts = (input["leganje_do"] as? String)?.split(separator: ":").compactMap({ Int($0) }), parts.count == 2 {
                let minute = parts[0] * 60 + parts[1]
                // Posle ponoći je i dalje isto veče.
                habit.bedMinute = min(27 * 60, max(20 * 60, minute < 12 * 60 ? minute + 1440 : minute))
            }
            if !habit.isAuto, let days = input["teski_dani"] as? [NSNumber] {
                habit.riskDays = Array(Set(days.map(\.intValue).filter { (1...7).contains($0) })).sorted()
            }
            store.update(habit)
            let reminderNote = !habit.riskDays.isEmpty && !defaults.bool(forKey: "reminders.on")
                ? " Podsetnici su isključeni u Nalogu, pa podsetnik ne stiže dok ih korisnik ne uključi." : ""
            return ActionOutcome(card: "\(habit.name): \(habit.rule)", symbol: "target", result: (old == nil ? "Dodato." : "Izmenjeno.") + reminderNote, undo: {
                if let old { store.update(old) } else { store.remove(habit.id) }
            })

        case "upisi_naviku":
            let store = HabitStore.shared
            let index = AssistantClient.int(input["broj"]) - 1
            guard store.habits.indices.contains(index) else { return ActionOutcome(result: "Nema navike sa tim rednim brojem.") }
            let habit = store.habits[index]
            guard !habit.isAuto else { return ActionOutcome(result: "\(habit.name) se prati samo, iz Apple Health-a. Trening može i da se upiše kroz serije.") }
            let day = input["dan"] as? String == "juce" ? Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now : .now
            let old = store.answer(habit.id, on: day)
            let happened = input["desilo_se"] as? Bool ?? true
            store.setAnswer(habit.id, happened, on: day)
            let count = habit.limit > 0 ? L("ove nedelje \(store.used(habit)) od \(habit.limit)") : habit.rule
            return ActionOutcome(card: "\(habit.name): " + (habit.isKeep ? (happened ? L("urađeno") : L("nije urađeno")) : (happened ? L("upisano") : L("nije se desilo"))) + " · " + count, symbol: happened == habit.isKeep ? "checkmark.circle.fill" : "circle.fill", result: "Upisano. Ove nedelje \(store.used(habit)), dogovor je \(habit.rule).", undo: {
                store.setAnswer(habit.id, old, on: day)
            })

        case "ukloni_naviku":
            let store = HabitStore.shared
            let index = AssistantClient.int(input["broj"]) - 1
            guard store.habits.indices.contains(index) else { return ActionOutcome(result: "Nema navike sa tim rednim brojem.") }
            let habit = store.habits[index]
            store.remove(habit.id)
            return ActionOutcome(card: L("Uklonjeno: \(habit.name)"), symbol: "minus.circle.fill", result: "Uklonjeno.", undo: {
                store.restore(habit, at: index)
            })

        case "minimalni_dan":
            let old = MinimalDay.declared
            MinimalDay.declared = input["ukljuci"] as? Bool ?? true
            guard MinimalDay.declared != old else { return ActionOutcome(result: "Već je tako.") }
            let oldPick = TrainingBook.shared.pick
            if MinimalDay.declared { TrainingBook.shared.suggest(tired: true) }
            return ActionOutcome(
                card: MinimalDay.declared ? L("Minimalni dan: protein, šetnja, leganje") : L("Vraćen ceo plan za danas"),
                symbol: "leaf.circle.fill",
                result: MinimalDay.declared ? "Uključeno do ponoći. Traži se samo protein, šetnja od \(MinimalDay.walkMinutes) minuta i leganje na vreme." : "Isključeno.",
                undo: {
                    MinimalDay.declared = old
                    TrainingBook.shared.keep(oldPick)
                }
            )

        case "podesi":
            let oldBurn = defaults.object(forKey: "today.showBurn") as? Bool ?? true
            let oldReminders = defaults.bool(forKey: "reminders.on")
            var changed: [String] = []
            if let value = input["potrosnja_na_pocetnoj"] as? Bool {
                defaults.set(value, forKey: "today.showBurn")
                changed.append(value ? L("Potrošnja se prikazuje") : L("Potrošnja je sakrivena"))
            }
            let reminders = input["podsetnici"] as? Bool
            if let reminders {
                setReminders(reminders)
                changed.append(reminders ? L("Podsetnici uključeni") : L("Podsetnici isključeni"))
            }
            guard !changed.isEmpty else { return ActionOutcome(result: "Ništa nije promenjeno.") }
            return ActionOutcome(card: changed.joined(separator: " · "), symbol: "gearshape.circle.fill", result: "Podešeno.", undo: {
                defaults.set(oldBurn, forKey: "today.showBurn")
                if reminders != nil {
                    setReminders(oldReminders)
                }
            })

        case "ponudi_belesku":
            let memory = AssistantMemory.shared
            let wanted = AssistantMemory.tidy(input["tekst"] as? String ?? "")
            guard !wanted.isEmpty else {
                return ActionOutcome(result: "Beleška je prazna.")
            }
            if memory.find(wanted) != nil {
                return ActionOutcome(result: "To već znaš o korisniku.")
            }
            guard !memory.isFull else {
                return ActionOutcome(result: "Pamćenje je puno (\(AssistantMemory.limit) beleški). Reci korisniku da neku obriše u Nalogu.")
            }
            var card = ChatCard(kind: .note, status: .draft, name: wanted, rows: [], noteKind: input["vrsta"] as? String ?? "ostalo", noteTime: input["doba"] as? String)
            if input["trazeno"] as? Bool == true, let note = memory.add(text: wanted, kind: card.noteKind, time: card.noteTime) {
                card.note = note
                card.status = .saved
                return ActionOutcome(result: "Zapamćeno.", chatCard: card)
            }
            return ActionOutcome(result: "Ponuđeno kao kartica. Nije zapamćeno dok korisnik ne dodirne plus.", chatCard: card)

        case "otvori_stranicu":
            guard let key = input["stranica"] as? String, let page = pages[key] else {
                return ActionOutcome(result: "Nepoznata stranica.")
            }
            navigate(page)
            return ActionOutcome(result: "Otvoreno: \(page.title).")

        default:
            return ActionOutcome(result: "Nepoznat alat.")
        }
    }

    /// Redovi kartice iz stavki koje je dao Claude; bez upotrebljivih stavki ostaje jedna porcija sa ukupnim brojevima.
    private static func mealRows(_ input: [String: Any]) -> [ChatCard.Row] {
        func value(_ any: Any?) -> Double {
            guard let number = any as? NSNumber else { return 0 }
            return max(0, number.doubleValue)
        }
        let parts = input["stavke"] as? [[String: Any]] ?? []
        let rows = parts.compactMap { part -> ChatCard.Row? in
            guard let name = part["naziv"] as? String, !name.isEmpty else { return nil }
            let amount = value(part["kolicina"])
            guard amount > 0 else { return nil }
            let unit = part["jedinica"] as? String ?? "kom"
            let measured = unit == "g" || unit == "ml"
            return ChatCard.Row(
                name: name,
                amount: measured ? max(1, amount.rounded()) : max(0.5, (amount * 2).rounded() / 2),
                step: measured ? (amount >= 100 ? 50 : 10) : 0.5,
                limit: measured ? 2000 : 20,
                unit: measured ? unit : "",
                basis: measured ? 100 : 1,
                kcal: value(part["kcal"]),
                protein: value(part["protein_g"]),
                carbs: value(part["carbs_g"]),
                fat: value(part["fat_g"])
            )
        }
        if rows.contains(where: { $0.amount > 0 && $0.kcal > 0 }) {
            return rows
        }
        return ChatCard.portion(
            kcal: AssistantClient.int(input["kcal"]),
            protein: AssistantClient.int(input["protein_g"]),
            carbs: AssistantClient.int(input["carbs_g"]),
            fat: AssistantClient.int(input["fat_g"])
        )
    }

    private static let habitKinds: [(String, Habit.Kind)] = [
        ("alkohol", .alcohol), ("slatkisi", .sweets), ("grickanje", .snacks), ("brza_hrana", .fastFood),
        ("cigarete", .smoking), ("sokovi", .soda), ("leganje", .bed),
        ("trening", .training), ("setnja", .walk), ("istezanje", .stretch), ("voda", .water), ("povrce", .greens), ("priprema", .prep), ("svoja", .custom),
    ]

    private static func setReminders(_ on: Bool) {
        if on {
            Task {
                let granted = await Reminders.enable()
                UserDefaults.standard.set(granted, forKey: "reminders.on")
            }
        } else {
            Reminders.disable()
            UserDefaults.standard.set(false, forKey: "reminders.on")
        }
    }

    /// Obroci danas i prethodnog dana, istim redom kao u podacima koje Claude dobija.
    static func numberedMeals(context: ModelContext) -> [Meal] {
        let list = ((try? context.fetch(FetchDescriptor(predicate: Meal.recent))) ?? []).numbered
        return list.today + list.before
    }

    /// Kada upisati obrok za navedeni datum. Bez datuma, ili za dan koji još traje, to je sada. `nil` je datum koji ne može da se primi.
    static func mealDate(_ value: Any?, now: Date = .now) -> Date? {
        guard let text = value as? String, !text.isEmpty else { return now }
        let today = FoodDay.start(of: now)
        guard let day = AssistantContext.isoDay.date(from: text), day <= today,
              let days = Calendar.current.dateComponents([.day], from: day, to: today).day, days <= 14 else { return nil }
        return FoodDay.moment(on: day, now: now)
    }

    private static let wrongDate = "Datum nije dobar: upiši ga kao GGGG-MM-DD, najviše 14 dana unazad i nikad unapred."

    /// Obrok pod rednim brojem iz podataka. Nema ga ako je u međuvremenu obrisan.
    private static func numbered(_ number: Any?, in meals: [Meal?]) -> Meal? {
        let index = AssistantClient.int(number) - 1
        guard meals.indices.contains(index), let meal = meals[index], meal.modelContext != nil, !meal.isDeleted else { return nil }
        return meal
    }

    private nonisolated static let energies: [(String, DayEnergy)] = [("malo", .low), ("normalno", .normal), ("puno", .full)]

    nonisolated static func energyWord(_ value: DayEnergy) -> String { energies.first { $0.1 == value }?.0 ?? "" }

    /// Današnji zapisi jednog tipa treninga.
    private static func logs(of type: String, context: ModelContext) -> [ExerciseLog] {
        let day = Calendar.current.startOfDay(for: Date.now)
        return ((try? context.fetch(FetchDescriptor(predicate: ExerciseLog.today))) ?? []).filter { $0.day == day && $0.type == type }
    }

    /// Zapis za vežbu u današnjem izabranom treningu; pravi ga ako ga još nema.
    private static func logEntry(_ number: Any?, context: ModelContext) -> ExerciseLog? {
        let typeKey = UserDefaults.standard.string(forKey: "training.type") ?? "donji"
        let index = AssistantClient.int(number) - 1
        guard let type = TrainingPlan.types.first(where: { $0.key == typeKey }), type.order.indices.contains(index) else { return nil }
        // Redni broj je onaj koji se vidi, a zapis se vodi po mestu.
        let slot = type.order[index]
        if let found = logs(of: typeKey, context: context).first(where: { $0.slot == slot }) { return found }
        let created = ExerciseLog(day: Calendar.current.startOfDay(for: Date.now), type: typeKey, slot: slot, exercise: type.list[slot], setsDone: 0)
        context.insert(created)
        return created
    }
}

/// Stanje aplikacije koje asistent dobija. Bez imena, lokacije i naziva sastanaka.
enum AssistantContext {
    /// Datum u alatima i u podacima: isti zapis na svakom jeziku i kalendaru telefona.
    static let isoDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter
    }()

    /// Dan za asistenta, na primer: subota 2026-12-26.
    static func dayName(_ day: Date) -> String {
        day.formatted(.dateTime.weekday(.wide).locale(Fmt.locale)) + " " + isoDay.string(from: day)
    }

    static func snapshot(health: HealthStore, meals: [Meal], logs: [ExerciseLog], context: ModelContext, busy: String?, minimal: String? = nil) -> String {
        var lines: [String] = []
        let now = Date.now
        lines.append(DayKind.line(at: now))
        if let minimal { lines.append(minimal) }

        let (today, before) = meals.numbered
        let day = FoodDay.start(of: now)
        if FoodDay.isLate(now) {
            lines.append("Prošla je ponoć, ali dan ishrane traje do 0\(FoodDay.turn):00: obroci se sada upisuju za \(dayName(day)). "
                + "I kad korisnik sada kaže „danas“ ili „juče“ za obrok, misli na taj dan. Za naviku iz večeri koja je upravo prošla upiši dan juce.")
        }
        lines.append("Današnji dan ishrane: \(dayName(day)). Uneto: \(today.totalKcal) od \(Plan.kcalGoal) kcal, proteini \(today.totalProtein) od \(Plan.proteinGoal) g, ugljeni hidrati \(today.totalCarbs) g, masti \(today.totalFat) g.")
        if today.isEmpty {
            lines.append("Danas još nije upisan nijedan obrok.")
        } else {
            for (index, meal) in today.enumerated() {
                lines.append("Obrok \(index + 1): \(meal.name), \(meal.kcal) kcal, proteini \(meal.protein) g, ugljeni hidrati \(meal.carbs) g, masti \(meal.fat) g.")
            }
        }
        if !before.isEmpty {
            lines.append("Prethodni dan, \(dayName(FoodDay.start(of: before[0].date))), ukupno \(before.totalKcal) kcal:")
            for (index, meal) in before.enumerated() {
                lines.append("Obrok \(today.count + index + 1): \(meal.name), \(meal.kcal) kcal, proteini \(meal.protein) g.")
            }
        }

        if let steps = health.today(.steps) {
            lines.append("Koraci danas: \(Fmt.number(steps)).")
        }
        if let burn = health.today(.burn) {
            lines.append("Aktivna potrošnja danas: \(Fmt.number(burn)) kcal.")
        }
        if let progress = PlanProgress.now(health: health.weightLatest, measuredAt: health.weightLatestDate) {
            lines.append(progress.line)
        } else {
            let weight = WeightSync.current(health: health.weightLatest, measuredAt: health.weightLatestDate)
            lines.append("Trenutna težina: \(Fmt.number(weight, digits: 1)) kg.")
        }
        if let sleep = health.today(.sleep) {
            lines.append("San prošle noći: \(Fmt.number(sleep, digits: 1)) h.")
        }
        if let pulse = health.today(.restingHR) {
            lines.append("Puls u mirovanju: \(Fmt.number(pulse)) otkucaja u minutu.")
        }

        let typeKey = UserDefaults.standard.string(forKey: "training.type") ?? "donji"
        let type = TrainingPlan.type(typeKey)
        let dayStart = Calendar.current.startOfDay(for: now)
        let todayLogs = logs.filter { $0.day == dayStart && $0.type == type.key }
        lines.append("Izabran trening: \(type.name) [\(type.key)]. Tipovi: " + TrainingPlan.types.map { "\($0.name) [\($0.key)]" }.joined(separator: ", ") + ".")
        if !type.isOwn {
            let pick = TrainingBook.shared.pick
            let source = pick?.day != TrainingSnapshot.today ? "nije birana" : pick?.chosen == true ? "izabrao je korisnik" : "po snu ili lošem danu"
            lines.append("Energija za trening danas: \(AssistantActions.energyWord(TrainingBook.shared.energy)) (\(source)). Vežbe ispod su već birane po njoj, redom kojim se rade.")
        }
        for (number, slot) in type.order.enumerated() {
            let baseKey = type.list[slot]
            let log = todayLogs.first { $0.slot == slot }
            let current = TrainingPlan.exercise(log?.exercise ?? baseKey)
            let base = TrainingPlan.exercise(baseKey)
            let swaps = (TrainingPlan.swaps(base) + [base.key]).filter { $0 != current.key }
            let last = LiftBook.shared.sessions(current.key, before: dayStart, in: context).last
            let now = log?.entries.compactMap { $0 } ?? []
            let kg = now.last?.kg ?? Lifts.startKg(current, last: last)
            var lift = current.loadLabel(kg) + (last == nil && now.isEmpty ? " (polazna procena, još nije rađeno)" : "")
            if !now.isEmpty {
                lift += ", danas " + now.map { "\(Fmt.kilos($0.kg)) × \($0.reps)" }.joined(separator: ", ")
            }
            if let last {
                let days = Calendar.current.dateComponents([.day], from: last.day, to: dayStart).day ?? 0
                lift += ", prošli put pre \(days) dana: \(Lifts.line(last, current))"
            }
            if now.isEmpty, let raise = Lifts.raise(current, last: last) {
                lift += ", može na \(current.loadLabel(raise))"
            }
            lines.append("Vežba \(number + 1): \(current.name) [\(current.key)], \(current.prescription), \(lift), urađeno \(log?.setsDone ?? 0) od \(current.setCount) serija, zahtevnost \(current.demand) od 3. Zamene: \(swaps.joined(separator: ", ")).")
        }

        let defaults = UserDefaults.standard
        let burnShown = defaults.object(forKey: "today.showBurn") as? Bool ?? true
        // Da li je danas treniran: po ovome asistent vidi da je navika iz beleške propuštena.
        let setsToday = logs.filter { $0.day == dayStart }.reduce(0) { $0 + $1.setsDone }
        if !health.workoutsToday.isEmpty {
            let list = health.workoutsToday.map { "\(Fmt.time($0.start)), \($0.minutes) min" }.joined(separator: "; ")
            lines.append("Treninzi danas iz Apple Health-a: \(list). Upisano serija danas: \(setsToday).")
        } else if setsToday > 0 {
            lines.append("Trening danas: upisano \(setsToday) serija.")
        } else if health.status == .loaded, health.workoutsReadable {
            lines.append("Trening danas: nije započet. Nema treninga u Apple Health-u ni upisanih serija.")
        } else {
            // Apple ne javlja da je čitanje treninga odbijeno, pa prazan odgovor ne znači da treninga nije bilo.
            lines.append("Trening danas: nema upisanih serija, a treninzi sa sata nisu vidljivi, pa ne znaš da li je treniran. "
                + "Ne tvrdi da je trening propušten: reci „ako danas nisi trenirao“ i daj termin.")
        }

        lines.append("Podešavanja: podsetnici \(defaults.bool(forKey: "reminders.on") ? "uključeni" : "isključeni"), potrošnja na početnoj \(burnShown ? "prikazana" : "sakrivena").")

        lines.append(HabitStore.shared.line)
        if let review = WeekReview.make(start: WeekReview.ready() ?? WeekReview.subject(), health: health, meals: meals, logs: logs) { lines.append(review.line) }
        if let pact = WeekPacts.shared.line { lines.append(pact) }
        lines += AssistantHistory(health: health, meals: meals, logs: logs, now: now).lines
        lines.append(AssistantMemory.shared.line)

        if let busy {
            lines.append(busy)
        }
        return lines.joined(separator: "\n")
    }
}
