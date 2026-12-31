import Foundation
import Observation

/// Trenutak dana za koji asistent daje predlog na početnoj.
enum Moment: String {
    case morning, meal, habit, keep, minimal, evening

    /// Trenutak bira telefon, po satu i onome što je danas uneto.
    static func current(mealsToday: Int, minimal: Bool = false, at date: Date = .now) -> Moment {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minutes = (parts.hour ?? 12) * 60 + (parts.minute ?? 0)
        // Posle 21:30 i u toku noći važi večernji predlog.
        if minutes >= Evening.begins || minutes < 5 * 60 { return .evening }
        // Veče koje je korisnik sam označio kao teško za neku svoju naviku.
        if HabitStore.shared.atRisk(date) != nil { return .habit }
        // Loš dan: do ranog popodneva, a ako ga je korisnik sam proglasio, do večeri.
        if minimal, minutes < 14 * 60 || MinimalDay.declared { return .minimal }
        // Navika koja se održava, a danas je njen red. Na loš dan se ne traži ništa preko najmanjeg.
        if !minimal, HabitStore.shared.due(date) != nil { return .keep }
        if minutes < 11 * 60, mealsToday == 0 { return .morning }
        return .meal
    }

    var label: String {
        switch self {
        case .morning: return L("Plan za danas")
        case .meal: return L("Predlog za sledeći obrok")
        case .habit: return HabitStore.shared.atRisk()?.name ?? L("Navika")
        case .keep: return HabitStore.shared.due()?.name ?? L("Navika")
        case .minimal: return L("Minimalni dan")
        case .evening: return L("Pred spavanje")
        }
    }

    /// Šta se traži od Claudea za taj trenutak.
    var brief: String {
        switch self {
        case .morning:
            return "Jutro je. Daj plan dana u jednoj stavci: kada trening staje prema zauzetim terminima i šta je danas jedini posao. Posao izaberi po cilju i navikama iz podataka."
        case .meal:
            return "Predloži sledeći obrok: konkretno jelo od običnih namirnica, sa kalorijama i proteinima koji staju u ostatak dana i u skladu su sa navikama iz podataka."
        case .habit:
            let habit = HabitStore.shared.atRisk()
            return "Veče je koje je korisnik označio kao teško za naviku „\(habit?.name ?? "")“, a dogovor je: \(habit?.rule ?? ""). "
                + "Daj jedno konkretno pravilo ili zamenu za večeras, u okviru tog dogovora."
        case .keep:
            let habit = HabitStore.shared.due()
            return "Danas je red na naviku koju korisnik održava: „\(habit?.name ?? "")“, dogovor je \(habit?.rule ?? ""). "
                + "Predloži konkretan termin danas, u slobodnom terminu iz podataka, i najmanji oblik koji se računa. U polju za brojeve stoji koliko je urađeno i koliko dana ima."
        case .minimal:
            return "Danas je minimalni dan. Daj samo najmanje što drži nedelju na mestu: protein, kratku šetnju i leganje na vreme. Ne traži trening ni ceo plan."
        case .evening:
            return "Veče je. Daj predlog za leganje i sutrašnje ustajanje prema planu i zauzetim terminima. Ako u podacima ima dogovor o leganju, važi taj."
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
    /// Trenutak čiji se saveti trenutno vide.
    private var shownKey = ""
    /// Broj poslednjeg zahteva. Noviji zahtev poništava stariji, pa zakasneli odgovor ništa ne menja.
    private var request = 0

    private static let cacheKey = "suggestion.cache.key"
    private static let cacheValue = "suggestion.cache.value"

    nonisolated init() {}

    var hasPrevious: Bool { index > 0 }

    /// `ready` kaže da su brojevi iz Apple Health-a stigli. `snapshot` se čita tek tada, da Claude ne dobije stanje od pre učitavanja.
    func load(key: String, moment: Moment, fallback: Suggestion, ready: () -> Bool, snapshot: () -> String) async {
        guard key != loadedKey else { return }
        request += 1
        let mine = request
        isLoading = false
        // Ponovni pokušaj za isti trenutak ne vraća već viđene savete na početak.
        let retry = current != nil && history.count > 1 && key == shownKey
        loadedKey = key
        shownKey = key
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
        guard AssistantLink.isReady else { return }

        isLoading = true
        defer {
            if mine == request { isLoading = false }
        }
        // Dok korisnik još podešava navike ili cilj, ne šalje se zahtev za svaki dodir.
        try? await Task.sleep(for: .milliseconds(1200))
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
        guard AssistantLink.isReady else {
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
            "why": ["type": "string", "description": "Jedna ili dve kratke rečenice, ukupno do 20 reči: zašto ovo pomaže da istraje."],
            "tema": ["type": "string", "enum": ["trenutak", "navika"], "description": "navika: predlog je sledeći termin za propuštenu naviku iz beleški. Inače trenutak."],
        ]
        let schema: [String: Any] = ["type": "object", "properties": properties, "required": ["name", "meta", "why", "tema"], "additionalProperties": false]
        var prompt = moment.brief + "\n\nPodaci iz aplikacije u ovom trenutku:\n" + snapshot
        if !avoid.isEmpty {
            prompt += "\n\nVeć predloženo, daj nešto drugo: " + avoid.joined(separator: "; ") + "."
        }
        let input = try await AssistantClient.structured(system: Self.system, parts: [.text(prompt)], schema: schema)
        let name = (input["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw AssistantError.noResult }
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

    /// Uputstvo za predlog. Sastavlja se pri svakom zahtevu, jer se cilj i navike menjaju.
    static var system: String {
        """
        Pišeš jedan predlog za početni ekran aplikacije Workfreak. \(Plan.goalLine)

        Plan: oko \(Plan.kcalGoal) kcal na dan treninga i \(Plan.kcalGoal - 200) na dan odmora, \(Plan.proteinGoal) g proteina, \
        ekrani se gase u \(Evening.clock). \(DayPlan.rule)

        \(DayKind.rule)

        \(PlanProgress.rule)

        \(AssistantHistory.rule)

        \(HabitStore.rule)

        \(AssistantMemory.rule) Na početnoj propuštena navika ima prednost nad temom trenutka: tada je ceo predlog sledeći termin za nju, \
        u polju za brojeve stoji sat, a tema je „navika“. Ako nema propuštene navike, tema je „trenutak“.

        Ton: realan i čvrst, kao instruktor specijalne jedinice. Prvo činjenica, pa naredba. Bez uskličnika i bez pohvala. \
        Čvrst si prema planu, ne prema čoveku: bez uvreda, krivice i kazne. Nikad ne predlažeš nadoknadu gladovanjem ili dodatnim treningom.

        \(AssistantWriting.style)

        Predlog je savet, ne upis. Koristi samo brojeve iz podataka. Obrazac iz ranijih dana pomeni samo ako se vidi u pregledu četiri nedelje. \
        Ako se „zašto" ne može osloniti na brojeve iz podataka, reci opšte pravilo i tako ga nazovi. \(AppLanguage.shared.current.promptRule)
        """
    }

    /// Opšta pravila za trenutak, sastavljena na telefonu iz današnjih brojeva i plana. Prvo je glavno.
    static func generalRules(moment: Moment, eatenKcal: Int, eatenProtein: Int, mealsToday: Int, progress: PlanProgress? = nil) -> [Suggestion] {
        func rule(_ name: String, _ meta: String, _ why: String) -> Suggestion {
            Suggestion(label: moment.label, name: name, meta: meta, why: L("Opšte pravilo: ") + why, general: true)
        }
        // Ono što je izvedeno iz njegovih dogovora i merenja nije opšte pravilo, pa se tako i ne zove.
        func fact(_ name: String, _ meta: String, _ why: String) -> Suggestion {
            Suggestion(label: moment.label, name: name, meta: meta, why: why.prefix(1).uppercased() + why.dropFirst(), general: true)
        }
        let left = Plan.kcalGoal - eatenKcal
        let proteinLeft = max(0, Plan.proteinGoal - eatenProtein)

        let list = stock(for: moment, left: left, proteinLeft: proteinLeft, mealsToday: mealsToday, rule: rule, fact: fact)
        // Glavno pravilo ostaje prvo, a odmah iza njega ono što se tiče navika i cilja.
        let own = [habitRule(moment, rule: fact), goalRule(moment, progress, rule: fact)].compactMap { $0 }
        return Array(list.prefix(1)) + own + Array(list.dropFirst())
    }

    /// Navika čija je granica potrošena. Uz obrok samo ono što se jede i pije.
    private static func habitRule(_ moment: Moment, rule: (String, String, String) -> Suggestion) -> Suggestion? {
        let store = HabitStore.shared
        let kinds: [Habit.Kind]?
        switch moment {
        case .morning, .evening: kinds = nil
        case .meal: kinds = [.sweets, .snacks, .fastFood, .soda, .alcohol]
        case .habit, .keep, .minimal: return nil
        }
        guard let habit = store.spent(kinds) else { return nil }
        let used = store.used(habit)
        let count = habit.limit == 0 ? L("dogovor: \(habit.rule)") : L("ove nedelje \(used) od \(habit.limit)")
        return used > habit.limit
            ? rule(L("\(habit.name): nazad na dogovor"), count, L("preko granice se ne nadoknađuje. Dogovor važi od sada."))
            : rule(L("\(habit.name): granica je iskorišćena"), count, L("do ponedeljka je odluka već doneta."))
    }

    /// Tempo prema cilju. Kad je sve po planu, nema šta da se kaže.
    private static func goalRule(_ moment: Moment, _ progress: PlanProgress?, rule: (String, String, String) -> Suggestion) -> Suggestion? {
        guard let progress, moment == .morning || moment == .meal else { return nil }
        switch progress.state {
        case .behind(let gap):
            return rule(L("Danas upiši svaki obrok"), L("nedelja \(progress.week) od \(progress.weeks) · zaostaje \(Fmt.number(gap, digits: 1)) kg"),
                        L("zaostatak se ne nadoknađuje gladovanjem. Prvo mora da se vidi gde odlazi unos."))
        case .unmeasured(let days):
            return rule(L("Izmeri se sutra ujutru"), L("poslednje merenje pre \(days) dana"), L("bez merenja se ne vidi da li plan radi."))
        case .drifted(let gap) where gap > 0:
            return rule(L("Danas upiši svaki obrok"), L("čuvaš \(Fmt.number(progress.targetKg, digits: 1)) kg · sada \(Fmt.number(progress.currentKg, digits: 1)) kg"),
                        L("razlika se ne nadoknađuje gladovanjem. Prvo mora da se vidi gde odlazi unos."))
        default: return nil
        }
    }

    /// Kad se trenira, po onome što je korisnik uneo. Bez toga se vreme ne pominje.
    private static func trainToday(weekend: Bool) -> (name: String, why: String) {
        let early = L("trening odrađen pre podne ne zavisi od toga kako prođe ostatak dana.")
        let fixed = L("trening koji ima svoje vreme ne čeka volju.")
        switch DayPlan.training {
        case .evening: return (L("Trening večeras"), fixed)
        case .beforeWork where !weekend: return (L("Trening pre posla"), early)
        case .afterWork where !weekend: return (L("Trening posle posla"), fixed)
        case .morning: return (L("Trening pre podne"), early)
        default: return (L("Izaberi kad danas treniraš"), fixed)
        }
    }

    private static func trainTomorrow(weekend: Bool) -> (name: String, why: String) {
        let early = L("jutro u kom se ništa ne traži počinje treningom, ne odlukom.")
        let ready = L("kad je oprema spremna, sutra je jedna odluka manje.")
        switch DayPlan.training {
        case .evening: return (L("Sutra trening uveče"), ready)
        case .beforeWork where !weekend: return (L("Sutra trening pre posla"), early)
        case .afterWork where !weekend: return (L("Sutra trening posle posla"), ready)
        case .morning: return (L("Sutra trening pre podne"), early)
        default: return (L("Izaberi kad sutra treniraš"), ready)
        }
    }

    private static func stock(for moment: Moment, left: Int, proteinLeft: Int, mealsToday: Int, rule: (String, String, String) -> Suggestion, fact: (String, String, String) -> Suggestion) -> [Suggestion] {
        switch moment {
        case .morning:
            // Vikendom nema posla ni sastanaka, pa pravila ne smeju da se pozivaju na njih.
            if DayKind.of() == .weekend {
                return [
                    rule(trainToday(weekend: true).name, L("\(Fmt.number(Plan.kcalGoal)) kcal · \(Plan.proteinGoal) g proteina"),
                         trainToday(weekend: true).why),
                    rule(L("Duža šetnja danas"), L("45 minuta, pre ručka"),
                         L("bez posla koraci zavise samo od odluke, a ona se najlakše donese ujutru.")),
                    rule(L("Prvi obrok sa proteinom"), L("bar 40 g proteina"),
                         L("sa \(Plan.proteinGoal) g na dan, cilj se ne stiže ako prvi obrok ostane bez proteina.")),
                ]
            }
            return [
                rule(trainToday(weekend: false).name, L("\(Fmt.number(Plan.kcalGoal)) kcal · \(Plan.proteinGoal) g proteina"),
                     trainToday(weekend: false).why),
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
        case .keep:
            guard let habit = HabitStore.shared.due() else { return [] }
            let count = L("ove nedelje \(HabitStore.shared.used(habit)) od \(habit.limit)")
            var tight = false
            if case .tight = HabitStore.shared.weekState(habit) { tight = true }
            return [
                tight
                    ? fact(L("\(habit.name) je na redu danas"), count, L("ostalo je taman toliko dana koliko fali. Sutra bi bilo kasno."))
                    : fact(L("\(habit.name) je na redu danas"), count, L("dan si izabrao unapred, pa odluka više ne čeka.")),
                rule(L("Najmanji oblik se računa"), L("dogovor: \(habit.rule)"), L("navika opstaje na ponavljanju, ne na dužini.")),
                rule(L("Veži je za ono što već radiš"), L("odmah posle obroka ili kafe"), L("kad ima svoje mesto u danu, ne traži podsetnik.")),
            ]
        case .minimal:
            return [
                rule(L("Danas samo tri stvari"), L("\(Plan.proteinGoal) g proteina · \(MinimalDay.walkMinutes) min šetnje · ekrani do \(Evening.clock)"),
                     L("loš dan ne ruši nedelju. Ruši je odustajanje posle njega.")),
                rule(L("Šetnja od \(MinimalDay.walkMinutes) minuta"), L("umesto treninga"),
                     L("telo se pokrene, a oporavak ostane.")),
                rule(L("Protein u svaki obrok"), L("još \(Fmt.number(proteinLeft)) g do cilja"),
                     L("kad ništa drugo ne ide, protein čuva mišiće.")),
            ]
        case .evening:
            let up = DayPlan.wake.map(Habit.clock)
            let rest = up.map { L("ustajanje u \($0)") } ?? L("bar 7 sati sna")
            let same = up.map { L("Ustajanje u \($0)") } ?? L("Ustani u isto vreme kao danas")
            if DayKind.tomorrow == .weekend {
                return [
                    rule(L("Ekrani se gase u \(Evening.clock)"), rest,
                         L("vikend ne pomera san. Isto vreme leganja čuva i ponedeljak.")),
                    rule(trainTomorrow(weekend: true).name, L("oprema spremna večeras"), trainTomorrow(weekend: true).why),
                    rule(same, L("alarm se navija sada"),
                         L("isto vreme ustajanja drži ritam i kad veče ode kasno.")),
                ]
            }
            return [
                rule(L("Ekrani se gase u \(Evening.clock)"), rest,
                     L("san je deo plana, ne odmor od njega.")),
                rule(trainTomorrow(weekend: false).name, L("oprema spremna večeras"), trainTomorrow(weekend: false).why),
                rule(same, L("alarm se navija sada"),
                     L("isto vreme ustajanja drži ritam i kad veče ode kasno.")),
            ]
        }
    }
}
