import Foundation
import Observation

/// Trenutak dana za koji asistent daje predlog na početnoj.
enum Moment: String {
    case morning, meal, habit, minimal, evening

    /// Trenutak bira telefon, po satu i onome što je danas uneto.
    static func current(mealsToday: Int, minimal: Bool = false, at date: Date = .now) -> Moment {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minutes = (parts.hour ?? 12) * 60 + (parts.minute ?? 0)
        // Posle 21:30 i u toku noći važi večernji predlog.
        if minutes >= 21 * 60 + 30 || minutes < 5 * 60 { return .evening }
        // Veče koje je korisnik sam označio kao teško za neku svoju naviku.
        if HabitStore.shared.atRisk(date) != nil { return .habit }
        // Loš dan: do ranog popodneva, a ako ga je korisnik sam proglasio, do večeri.
        if minimal, minutes < 14 * 60 || MinimalDay.declared { return .minimal }
        if minutes < 11 * 60, mealsToday == 0 { return .morning }
        return .meal
    }

    var label: String {
        switch self {
        case .morning: return L("Plan za danas")
        case .meal: return L("Predlog za sledeći obrok")
        case .habit: return HabitStore.shared.atRisk()?.name ?? L("Navika")
        case .minimal: return L("Minimalni dan")
        case .evening: return L("Pred spavanje")
        }
    }

    /// Šta se traži od Claudea za taj trenutak.
    var brief: String {
        switch self {
        case .morning:
            return "Jutro je. Daj plan dana u jednoj stavci: kada trening staje prema zauzetim terminima i šta je danas jedini posao."
        case .meal:
            return "Predloži sledeći obrok: konkretno jelo od običnih namirnica, sa kalorijama i proteinima koji staju u ostatak dana."
        case .habit:
            let habit = HabitStore.shared.atRisk()
            return "Veče je koje je korisnik označio kao teško za naviku „\(habit?.name ?? "")“, a dogovor je: \(habit?.rule ?? ""). "
                + "Daj jedno konkretno pravilo ili zamenu za večeras, u okviru tog dogovora."
        case .minimal:
            return "Danas je minimalni dan. Daj samo najmanje što drži nedelju na mestu: protein, kratku šetnju i leganje na vreme. Ne traži trening ni ceo plan."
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
    /// Broj poslednjeg zahteva. Noviji zahtev poništava stariji, pa zakasneli odgovor ništa ne menja.
    private var request = 0

    private static let cacheKey = "suggestion.cache.key"
    private static let cacheValue = "suggestion.cache.value"

    nonisolated init() {}

    var hasPrevious: Bool { index > 0 }

    /// Briše sačuvan predlog; koristi se kad korisnik obriše sve podatke.
    static func clearCache() {
        UserDefaults.standard.removeObject(forKey: cacheKey)
        UserDefaults.standard.removeObject(forKey: cacheValue)
    }

    /// `ready` kaže da su brojevi iz Apple Health-a stigli. `snapshot` se čita tek tada, da Claude ne dobije stanje od pre učitavanja.
    func load(key: String, moment: Moment, fallback: Suggestion, ready: () -> Bool, snapshot: () -> String) async {
        guard key != loadedKey else { return }
        request += 1
        let mine = request
        isLoading = false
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
        defer {
            if mine == request { isLoading = false }
        }
        // Čeka brojeve iz Apple Health-a, najviše oko šest sekundi.
        for _ in 0..<20 {
            try? await Task.sleep(for: .milliseconds(300))
            if ready() || Task.isCancelled || mine != request { break }
        }
        guard mine == request else { return }
        guard !Task.isCancelled, let fresh = try? await ask(moment: moment, snapshot: snapshot(), avoid: []) else {
            // Nije uspelo (mreža, prekid): ključ se briše, pa sledeći dolazak na početnu pokušava ponovo.
            if mine == request { loadedKey = "" }
            return
        }
        guard mine == request else { return }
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
        request += 1
        let mine = request
        isLoading = true
        defer {
            if mine == request { isLoading = false }
        }
        let fresh = try? await ask(moment: moment, snapshot: snapshot, avoid: history.map(\.name))
        guard mine == request else { return }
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
            "tema": ["type": "string", "enum": ["trenutak", "navika"], "description": "navika: predlog je sledeći termin za propuštenu naviku iz beleški. Inače trenutak."],
        ]
        let schema: [String: Any] = ["type": "object", "properties": properties, "required": ["name", "meta", "why", "tema"], "additionalProperties": false]
        let system = """
        Pišeš jedan predlog za početni ekran aplikacije Workfreak. Korisnik skida kilažu sa \(Fmt.number(Plan.startWeight, digits: 1)) na \(Fmt.number(Plan.targetWeight, digits: 1)) kg za \(Plan.weeks) nedelja.

        Plan: oko \(Plan.kcalGoal) kcal na dan treninga i \(Plan.kcalGoal - 200) na dan odmora, \(Plan.proteinGoal) g proteina, \
        ekrani se gase u 23:00, ustajanje između 08:00 i 09:30, radnim danom trening pre posla.

        \(DayKind.rule)

        \(HabitStore.rule)

        \(AssistantMemory.rule) Na početnoj propuštena navika ima prednost nad temom trenutka: tada je ceo predlog sledeći termin za nju, \
        u polju za brojeve stoji sat, a tema je „navika“. Ako nema propuštene navike, tema je „trenutak“.

        Ton: realan i čvrst, kao instruktor specijalne jedinice. Prvo činjenica, pa naredba. Bez uskličnika i bez pohvala. \
        Čvrst si prema planu, ne prema čoveku: bez uvreda, krivice i kazne. Nikad ne predlažeš nadoknadu gladovanjem ili dodatnim treningom.

        Predlog je savet, ne upis. Koristi samo brojeve iz podataka; ne izmišljaj obrasce iz ranijih dana, jer ih nemaš. \
        Ako se „zašto" ne može osloniti na današnje brojeve, reci opšte pravilo i tako ga nazovi. \(AppLanguage.shared.current.promptRule)
        """
        var prompt = moment.brief + "\n\nPodaci iz aplikacije u ovom trenutku:\n" + snapshot
        if !avoid.isEmpty {
            prompt += "\n\nVeć predloženo, daj nešto drugo: " + avoid.joined(separator: "; ") + "."
        }
        let input = try await ClaudeClient.structured(system: system, content: [["type": "text", "text": prompt]], schema: schema)
        let name = (input["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ClaudeError.noResult }
        // Predlog iz beleške nosi svoju oznaku, da se ne vidi pod naslovom trenutka .
        let fromNote = (input["tema"] as? String) == "navika"
        return Suggestion(
            label: fromNote ? L("Tvoja navika") : moment.label,
            name: name,
            meta: input["meta"] as? String ?? "",
            why: input["why"] as? String ?? "",
            general: false
        )
    }

    /// Opšta pravila za trenutak, sastavljena na telefonu iz današnjih brojeva i plana. Prvo je glavno.
    static func generalRules(moment: Moment, eatenKcal: Int, eatenProtein: Int, mealsToday: Int) -> [Suggestion] {
        func rule(_ name: String, _ meta: String, _ why: String) -> Suggestion {
            Suggestion(label: moment.label, name: name, meta: meta, why: L("Opšte pravilo: ") + why, general: true)
        }
        let left = Plan.kcalGoal - eatenKcal
        let proteinLeft = max(0, Plan.proteinGoal - eatenProtein)

        switch moment {
        case .morning:
            // Vikendom nema posla ni sastanaka, pa pravila ne smeju da se pozivaju na njih.
            if DayKind.of() == .weekend {
                return [
                    rule(L("Trening pre podne"), L("\(Fmt.number(Plan.kcalGoal)) kcal · \(Plan.proteinGoal) g proteina"),
                         L("vikendom dan lako pobegne. Trening odrađen pre podne ostaje odrađen.")),
                    rule(L("Duža šetnja danas"), L("45 minuta, pre ručka"),
                         L("bez posla koraci zavise samo od odluke, a ona se najlakše donese ujutru.")),
                    rule(L("Prvi obrok sa proteinom"), L("bar 40 g proteina"),
                         L("sa \(Plan.proteinGoal) g na dan, cilj se ne stiže ako prvi obrok ostane bez proteina.")),
                ]
            }
            return [
                rule(L("Trening pre posla"), L("\(Fmt.number(Plan.kcalGoal)) kcal · \(Plan.proteinGoal) g proteina"),
                     L("trening odrađen pre podne ne zavisi od toga kako prođe ostatak dana.")),
                rule(L("Šetnja pre prvog sastanka"), L("20 minuta, pre 10:00"),
                     L("koraci skupljeni ujutru ne zavise od toga koliko se dan oduži.")),
                rule(L("Prvi obrok sa proteinom"), L("bar 40 g proteina"),
                     L("sa \(Plan.proteinGoal) g na dan, cilj se ne stiže ako prvi obrok ostane bez proteina.")),
            ]
        case .meal:
            guard left > 150 else {
                return [
                    rule(L("Unos za danas je popunjen"), left >= 0 ? L("ostaje \(Fmt.number(left)) kcal") : L("preko cilja za \(Fmt.number(-left)) kcal"),
                         L("do kraja dana voda. Sutra se ne nadoknađuje, samo se vraća plan.")),
                    rule(L("Sutra po planu"), L("\(Fmt.number(Plan.kcalGoal)) kcal · \(Plan.proteinGoal) g proteina"),
                         L("jedan dan preko cilja ne ruši nedelju. Ruši je odustajanje posle njega.")),
                ]
            }
            let mealsLeft = max(1, 3 - mealsToday)
            let kcal = min(800, max(300, left / mealsLeft)) / 50 * 50
            let protein = min(60, max(30, proteinLeft / mealsLeft)) / 5 * 5
            return [
                rule(L("Obrok oko \(Fmt.number(kcal)) kcal"), L("bar \(protein) g proteina"),
                     L("prvo protein, pa prilog. Za danas ostaje \(Fmt.number(left)) kcal.")),
                rule(L("Prvo protein na tanjir"), L("još \(Fmt.number(proteinLeft)) g do cilja"),
                     L("kad je protein odmeren, ostatak tanjira se lakše drži u \(Fmt.number(left)) kcal.")),
                rule(L("Obrok se upisuje odmah"), L("slika tanjira pre prvog zalogaja"),
                     L("ostatak dana se planira prema onome što je upisano, ne prema proceni.")),
            ]
        case .habit:
            guard let habit = HabitStore.shared.atRisk() else { return [] }
            let used = HabitStore.shared.used(habit)
            let count = L("ove nedelje \(used) od \(habit.limit)")
            return [
                habit.limit > used
                    ? rule(L("Dogovor: \(habit.rule)"), count, L("odluka doneta pre večeri ne zavisi od raspoloženja."))
                    : rule(L("Večeras bez izuzetka"), habit.limit == 0 ? L("dogovor: \(habit.rule)") : count, L("jedno veče se lakše preskoči nego što se nova nedelja počinje iz početka.")),
                rule(L("Prvo večera"), left > 0 ? L("ostaje \(Fmt.number(left)) kcal") : L("unos je već na cilju"),
                     L("ko prvo jede, lakše ostaje pri dogovoru.")),
                rule(L("Upiši kako je bilo"), L("jedan dodir na početnoj"),
                     L("navika se menja kad se vidi, ne kad se prećuti.")),
            ]
        case .minimal:
            return [
                rule(L("Danas samo tri stvari"), L("\(Plan.proteinGoal) g proteina · \(MinimalDay.walkMinutes) min šetnje · leganje do 23:00"),
                     L("loš dan ne ruši nedelju. Ruši je odustajanje posle njega.")),
                rule(L("Šetnja od \(MinimalDay.walkMinutes) minuta"), L("umesto treninga"),
                     L("telo se pokrene, a oporavak ostane.")),
                rule(L("Protein u svaki obrok"), L("još \(Fmt.number(proteinLeft)) g do cilja"),
                     L("kad ništa drugo ne ide, protein čuva mišiće.")),
            ]
        case .evening:
            if DayKind.tomorrow == .weekend {
                return [
                    rule(L("Ekrani se gase u 23:00"), L("ustajanje između 08:00 i 09:30"),
                         L("vikend ne pomera san. Isto vreme leganja čuva i ponedeljak.")),
                    rule(L("Sutra trening pre podne"), L("oprema spremna večeras"),
                         L("vikend bez termina ode na odlaganje. Trening ima termin i kad posla nema.")),
                    rule(L("Ustajanje do 09:30"), L("alarm se navija sada"),
                         L("isto vreme ustajanja drži ritam i kad veče ode kasno.")),
                ]
            }
            return [
                rule(L("Ekrani se gase u 23:00"), L("ustajanje između 08:00 i 09:30"),
                     L("san je deo plana, ne odmor od njega.")),
                rule(L("Sutra trening pre posla"), L("oprema spremna večeras"),
                     L("jutro u kom se ništa ne traži počinje treningom, ne odlukom.")),
                rule(L("Ustajanje do 09:30"), L("alarm se navija sada"),
                     L("isto vreme ustajanja drži ritam i kad veče ode kasno.")),
            ]
        }
    }
}
