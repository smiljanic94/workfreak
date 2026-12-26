import Foundation
import Observation

/// Trenutak dana za koji asistent daje predlog na početnoj.
enum Moment: String {
    case morning, meal, beer, evening

    /// Trenutak bira telefon, po satu i onome što je danas uneto.
    static func current(mealsToday: Int, at date: Date = .now) -> Moment {
        let parts = Calendar.current.dateComponents([.hour, .minute, .weekday], from: date)
        let minutes = (parts.hour ?? 12) * 60 + (parts.minute ?? 0)
        let weekday = parts.weekday ?? 2
        // Posle 21:30 i u toku noći važi večernji predlog.
        if minutes >= 21 * 60 + 30 || minutes < 5 * 60 { return .evening }
        // Petak, subota i nedelja uveče: veče u kom je pivo najverovatnije.
        if [1, 6, 7].contains(weekday), minutes >= 17 * 60 { return .beer }
        if minutes < 11 * 60, mealsToday == 0 { return .morning }
        return .meal
    }

    var label: String {
        switch self {
        case .morning: return "Plan za danas"
        case .meal: return "Predlog za sledeći obrok"
        case .beer: return "Veče sa pivom"
        case .evening: return "Pred spavanje"
        }
    }

    /// Šta se traži od Claudea za taj trenutak.
    var brief: String {
        switch self {
        case .morning:
            return "Jutro je. Daj plan dana u jednoj stavci: kada trening staje prema zauzetim terminima i šta je danas jedini posao."
        case .meal:
            return "Predloži sledeći obrok: konkretno jelo od običnih namirnica, sa kalorijama i proteinima koji staju u ostatak dana."
        case .beer:
            return "Veče je u kom se obično pije pivo. Daj pravilo za večeras: granica, večera pre prvog, voda posle svakog."
        case .evening:
            return "Veče je. Daj predlog za leganje i sutrašnje ustajanje prema planu i zauzetim terminima."
        }
    }
}

struct Suggestion: Equatable, Codable {
    var label: String
    var name: String
    var meta: String
    var why: String
    /// Opšte pravilo koje je sastavio telefon, bez Claudea.
    var general: Bool
}

/// Predlog asistenta na početnoj. Savetodavan je: ništa ne upisuje.
/// Opšte pravilo se vidi odmah, a Claudeov predlog ga zameni kad stigne. Čuva se do sledeće promene trenutka ili unosa.
@MainActor
@Observable
final class SuggestionStore {
    var current: Suggestion?
    var isLoading = false

    private var history: [Suggestion] = []
    private var index = 0
    private var loadedKey = ""

    private static let cacheKey = "suggestion.cache.key"
    private static let cacheValue = "suggestion.cache.value"

    nonisolated init() {}

    var hasPrevious: Bool { index > 0 }

    func load(key: String, moment: Moment, fallback: Suggestion, snapshot: String) async {
        guard key != loadedKey, !isLoading else { return }
        // Ponovni pokušaj za isti trenutak ne vraća već viđene savete na početak.
        let retry = current != nil && history.count > 1
        loadedKey = key
        let defaults = UserDefaults.standard
        if defaults.string(forKey: Self.cacheKey) == key,
           let data = defaults.data(forKey: Self.cacheValue),
           let saved = try? JSONDecoder().decode(Suggestion.self, from: data) {
            show(saved, reset: true)
            return
        }
        if !retry {
            show(fallback, reset: true)
        }
        guard KeychainStore.isConnected else { return }

        isLoading = true
        defer { isLoading = false }
        // Kratka pauza, da brojevi iz Apple Health-a stignu pre nego što se pošalju.
        try? await Task.sleep(for: .seconds(1.5))
        guard loadedKey == key else { return }
        guard let fresh = try? await ask(moment: moment, snapshot: snapshot, avoid: []) else {
            // Nije uspelo (mreža, prekid): ključ se briše, pa sledeći dolazak na početnu pokušava ponovo.
            if loadedKey == key { loadedKey = "" }
            return
        }
        guard loadedKey == key else { return }
        show(fresh, reset: true)
        if let data = try? JSONEncoder().encode(fresh) {
            defaults.set(key, forKey: Self.cacheKey)
            defaults.set(data, forKey: Self.cacheValue)
        }
    }

    /// Sledeći savet za isti trenutak. Ako je korisnik već išao unazad, prvo ide napred kroz viđene.
    /// Bez veze sa Claudeom kruže opšta pravila sa telefona.
    func another(moment: Moment, snapshot: String, rules: [Suggestion]) async {
        if index < history.count - 1 {
            index += 1
            current = history[index]
            return
        }
        guard !isLoading else { return }
        guard KeychainStore.isConnected else {
            cycle(rules)
            return
        }
        isLoading = true
        defer { isLoading = false }
        let key = loadedKey
        let fresh = try? await ask(moment: moment, snapshot: snapshot, avoid: history.map(\.name))
        guard loadedKey == key else { return }
        if let fresh, !history.contains(fresh) {
            history.append(fresh)
            index = history.count - 1
            current = fresh
            Haptics.tap()
        } else {
            // Claude nije odgovorio ili je ponovio isto: dugme ipak mora nešto da promeni.
            cycle(rules)
        }
    }

    /// Sledeće opšte pravilo koje još nije viđeno; kad se potroše, kreće od prvog viđenog saveta.
    private func cycle(_ rules: [Suggestion]) {
        if let next = rules.first(where: { !history.contains($0) }) {
            history.append(next)
            index = history.count - 1
            current = next
        } else if history.count > 1 {
            index = 0
            current = history[0]
        }
    }

    func previous() {
        guard index > 0 else { return }
        index -= 1
        current = history[index]
    }

    private func show(_ suggestion: Suggestion, reset: Bool) {
        if reset {
            history = [suggestion]
            index = 0
        }
        current = suggestion
    }

    private func ask(moment: Moment, snapshot: String, avoid: [String]) async throws -> Suggestion {
        let properties: [String: Any] = [
            "name": ["type": "string", "description": "Sam predlog, do sedam reči. Za obrok: jelo."],
            "meta": ["type": "string", "description": "Brojevi uz predlog, kratko. Za obrok: kalorije i grami proteina."],
            "why": ["type": "string", "description": "Jedna ili dve kratke rečenice: zašto ovo pomaže da istraje."],
        ]
        let schema: [String: Any] = ["type": "object", "properties": properties, "required": ["name", "meta", "why"], "additionalProperties": false]
        let system = """
        Pišeš jedan predlog za početni ekran aplikacije Workfreak. Korisnik skida kilažu sa \(Fmt.number(Plan.startWeight, digits: 1)) na \(Fmt.number(Plan.targetWeight, digits: 1)) kg za \(Plan.weeks) nedelja.

        Plan: oko \(Plan.kcalGoal) kcal na dan treninga i \(Plan.kcalGoal - 200) na dan odmora, \(Plan.proteinGoal) g proteina, \
        pivo najviše jedno veče nedeljno do 4 × 0,5 l, ekrani se gase u 23:00, ustajanje između 08:00 i 09:30, radnim danom trening pre posla.

        \(DayKind.rule)

        Ton: realan i čvrst, kao instruktor specijalne jedinice. Prvo činjenica, pa naredba. Bez uskličnika i bez pohvala. \
        Čvrst si prema planu, ne prema čoveku: bez uvreda, krivice i kazne. Nikad ne predlažeš nadoknadu gladovanjem ili dodatnim treningom.

        Predlog je savet, ne upis. Koristi samo brojeve iz podataka; ne izmišljaj obrasce iz ranijih dana, jer ih nemaš. \
        Ako se „zašto" ne može osloniti na današnje brojeve, reci opšte pravilo i tako ga nazovi. Piši na srpskom, latinicom, na ti.
        """
        var prompt = moment.brief + "\n\nPodaci iz aplikacije u ovom trenutku:\n" + snapshot
        if !avoid.isEmpty {
            prompt += "\n\nVeć predloženo, daj nešto drugo: " + avoid.joined(separator: "; ") + "."
        }
        let input = try await ClaudeClient.structured(system: system, content: [["type": "text", "text": prompt]], schema: schema)
        let name = (input["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ClaudeError.noResult }
        return Suggestion(
            label: moment.label,
            name: name,
            meta: input["meta"] as? String ?? "",
            why: input["why"] as? String ?? "",
            general: false
        )
    }

    /// Opšta pravila za trenutak, sastavljena na telefonu iz današnjih brojeva i plana. Prvo je glavno.
    static func generalRules(moment: Moment, eatenKcal: Int, eatenProtein: Int, mealsToday: Int) -> [Suggestion] {
        func rule(_ name: String, _ meta: String, _ why: String) -> Suggestion {
            Suggestion(label: moment.label, name: name, meta: meta, why: "Opšte pravilo: " + why, general: true)
        }
        let left = Plan.kcalGoal - eatenKcal
        let proteinLeft = max(0, Plan.proteinGoal - eatenProtein)

        switch moment {
        case .morning:
            // Vikendom nema posla ni sastanaka, pa pravila ne smeju da se pozivaju na njih.
            if DayKind.of() == .weekend {
                return [
                    rule("Trening pre podne", "\(Fmt.number(Plan.kcalGoal)) kcal · \(Plan.proteinGoal) g proteina",
                         "vikendom dan lako pobegne. Trening odrađen pre podne ostaje odrađen."),
                    rule("Duža šetnja danas", "45 minuta, pre ručka",
                         "bez posla koraci zavise samo od odluke, a ona se najlakše donese ujutru."),
                    rule("Prvi obrok sa proteinom", "bar 40 g proteina",
                         "sa \(Plan.proteinGoal) g na dan, cilj se ne stiže ako prvi obrok ostane bez proteina."),
                ]
            }
            return [
                rule("Trening pre posla", "\(Fmt.number(Plan.kcalGoal)) kcal · \(Plan.proteinGoal) g proteina",
                     "trening odrađen pre podne ne zavisi od toga kako prođe ostatak dana."),
                rule("Šetnja pre prvog sastanka", "20 minuta, pre 10:00",
                     "koraci skupljeni ujutru ne zavise od toga koliko se dan oduži."),
                rule("Prvi obrok sa proteinom", "bar 40 g proteina",
                     "sa \(Plan.proteinGoal) g na dan, cilj se ne stiže ako prvi obrok ostane bez proteina."),
            ]
        case .meal:
            guard left > 150 else {
                return [
                    rule("Unos za danas je popunjen", left >= 0 ? "ostaje \(Fmt.number(left)) kcal" : "preko cilja za \(Fmt.number(-left)) kcal",
                         "do kraja dana voda. Sutra se ne nadoknađuje, samo se vraća plan."),
                    rule("Sutra po planu", "\(Fmt.number(Plan.kcalGoal)) kcal · \(Plan.proteinGoal) g proteina",
                         "jedan dan preko cilja ne ruši nedelju. Ruši je odustajanje posle njega."),
                ]
            }
            let mealsLeft = max(1, 3 - mealsToday)
            let kcal = min(800, max(300, left / mealsLeft)) / 50 * 50
            let protein = min(60, max(30, proteinLeft / mealsLeft)) / 5 * 5
            return [
                rule("Obrok oko \(Fmt.number(kcal)) kcal", "bar \(protein) g proteina",
                     "prvo protein, pa prilog. Za danas ostaje \(Fmt.number(left)) kcal."),
                rule("Prvo protein na tanjir", "još \(Fmt.number(proteinLeft)) g do cilja",
                     "kad je protein odmeren, ostatak tanjira se lakše drži u \(Fmt.number(left)) kcal."),
                rule("Obrok se upisuje odmah", "slika tanjira pre prvog zalogaja",
                     "ostatak dana se planira prema onome što je upisano, ne prema proceni."),
            ]
        case .beer:
            return [
                rule("Najviše 4 × 0,5 l", "večera pre prvog, voda posle svakog",
                     "sa četiri piva nedelja ostaje u planu."),
                rule("Večera pre prvog piva", left > 0 ? "ostaje \(Fmt.number(left)) kcal" : "unos je već na cilju",
                     "ko prvo jede, pije sporije i staje na dogovorenom."),
                rule("Jedno veče, ne tri", "ovo je to veče u nedelji",
                     "plan dozvoljava pivo jedno veče nedeljno. Sutra i prekosutra su bez njega."),
            ]
        case .evening:
            if DayKind.tomorrow == .weekend {
                return [
                    rule("Ekrani se gase u 23:00", "ustajanje između 08:00 i 09:30",
                         "vikend ne pomera san. Isto vreme leganja čuva i ponedeljak."),
                    rule("Sutra trening pre podne", "oprema spremna večeras",
                         "vikend bez termina ode na odlaganje. Trening ima termin i kad posla nema."),
                    rule("Ustajanje do 09:30", "alarm se navija sada",
                         "isto vreme ustajanja drži ritam i kad veče ode kasno."),
                ]
            }
            return [
                rule("Ekrani se gase u 23:00", "ustajanje između 08:00 i 09:30",
                     "san je deo plana, ne odmor od njega."),
                rule("Sutra trening pre posla", "oprema spremna večeras",
                     "jutro u kom se ništa ne traži počinje treningom, ne odlukom."),
                rule("Ustajanje do 09:30", "alarm se navija sada",
                     "isto vreme ustajanja drži ritam i kad veče ode kasno."),
            ]
        }
    }
}
