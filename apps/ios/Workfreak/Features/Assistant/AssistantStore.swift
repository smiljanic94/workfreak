import Foundation
import Observation
import SwiftData
import UIKit

/// Jedna stavka u razgovoru: poruka, odgovor, kartica o radnji ili greška.
struct ChatItem: Identifiable {
    enum Role {
        case user, assistant, action, problem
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
}

/// Razgovor sa asistentom. Čuva se samo dok aplikacija radi.
@MainActor
@Observable
final class AssistantStore {
    var items: [ChatItem] = []
    var isBusy = false

    /// Poruke u obliku koji traži API, sa pozivima alata.
    private var history: [[String: Any]] = []

    nonisolated init() {}

    func send(text: String, image: UIImage?, snapshot: String, context: ModelContext, navigate: @escaping (Page) -> Void) async {
        guard !isBusy else { return }
        let said = text.isEmpty ? "Pogledaj sliku." : text
        items.append(ChatItem(role: .user, text: text, image: image))

        var content: [[String: Any]] = []
        if let image, let block = ClaudeClient.imageBlock(from: image) {
            content.append(block)
        }
        content.append(["type": "text", "text": said])
        history.append(["role": "user", "content": content])
        let turnIndex = history.count - 1

        isBusy = true
        defer { isBusy = false }

        do {
            // Isto uputstvo kroz ceo krug: alat može da promeni plan, a razmišljanje važi samo uz uputstvo uz koje je nastalo.
            let system = Self.system(snapshot: snapshot)
            var rounds = 0
            while rounds < 5 {
                rounds += 1
                let blocks = try await ClaudeClient.converse(
                    system: system,
                    messages: history,
                    tools: AssistantActions.tools
                )
                history.append(["role": "assistant", "content": blocks])

                var results: [[String: Any]] = []
                for block in blocks {
                    let kind = block["type"] as? String
                    if kind == "text" {
                        let reply = (block["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !reply.isEmpty {
                            items.append(ChatItem(role: .assistant, text: reply))
                            Haptics.tap()
                        }
                    } else if kind == "tool_use", let id = block["id"] as? String {
                        let outcome = AssistantActions.perform(
                            name: block["name"] as? String ?? "",
                            input: block["input"] as? [String: Any] ?? [:],
                            context: context,
                            navigate: navigate,
                            fromPhoto: image != nil
                        )
                        try? context.save()
                        if let card = outcome.card {
                            items.append(ChatItem(role: .action, text: card, symbol: outcome.symbol, undo: outcome.undo))
                            Haptics.success()
                        }
                        results.append(["type": "tool_result", "tool_use_id": id, "content": outcome.result])
                    }
                }
                if results.isEmpty { break }
                history.append(["role": "user", "content": results])
            }
        } catch {
            items.append(ChatItem(role: .problem, text: error.localizedDescription))
            Haptics.warning()
            if turnIndex < history.count {
                history.removeSubrange(turnIndex...)
            }
        }

        // Slika ide samo uz poruku sa kojom je poslata, ne i uz svaku sledeću.
        if image != nil, turnIndex < history.count {
            let note: [String: Any] = ["type": "text", "text": said + " [uz poruku je bila slika]"]
            history[turnIndex] = ["role": "user", "content": [note]]
        }
        dropThinking()
        trimHistory()
    }

    /// Razmišljanje je vezano za uputstvo i poruke pre njega. Sledeća poruka nosi nove brojeve u uputstvu,
    /// pa bi API odbio staro razmišljanje; tekst i pozivi alata ostaju.
    private func dropThinking() {
        history = history.compactMap { message in
            guard message["role"] as? String == "assistant" else { return message }
            let kept = (message["content"] as? [[String: Any]] ?? []).filter {
                !["thinking", "redacted_thinking"].contains($0["type"] as? String)
            }
            return kept.isEmpty ? nil : ["role": "assistant", "content": kept]
        }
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
    }

    /// Stare poruke se odbacuju, a razgovor uvek počinje običnom porukom korisnika.
    private func trimHistory() {
        guard history.count > 24 else { return }
        history.removeFirst(history.count - 24)
        while let first = history.first, !Self.isPlainUserMessage(first) {
            history.removeFirst()
        }
    }

    private static func isPlainUserMessage(_ message: [String: Any]) -> Bool {
        guard message["role"] as? String == "user" else { return false }
        let blocks = message["content"] as? [[String: Any]] ?? []
        return !blocks.contains { $0["type"] as? String == "tool_result" }
    }

    private static func system(snapshot: String) -> String {
        """
        Ti si asistent u aplikaciji Workfreak. Korisnik skida kilažu sa \(Fmt.number(Plan.startWeight, digits: 1)) na \(Fmt.number(Plan.targetWeight, digits: 1)) kg za \(Plan.weeks) nedelja i hoće da istraje.

        Plan: oko \(Plan.kcalGoal) kcal na dan treninga i \(Plan.kcalGoal - 200) na dan odmora, \(Plan.proteinGoal) g proteina, 7000 koraka u prve dve nedelje pa 10000, \
        četiri treninga snage i jedan kondicioni nedeljno, pivo najviše jedno veče nedeljno do 4 × 0,5 l, ekrani se gase u 23:00, \
        bez sprinta i skokova dok težina ne padne ispod \(Fmt.number(Plan.targetWeight, digits: 1)) kg.

        Ton: realan i čvrst, kao instruktor specijalne jedinice. Čvrst si prema planu, ne prema čoveku: bez uvreda, krivice i kazne. \
        Nikad ne predlažeš nadoknadu gladovanjem ili dodatnim treningom. Kad dan pođe loše, daješ minimalni sledeći korak.

        Odgovaraj kratko, najviše četiri rečenice, jer se odgovor često čita u hodu. Piši na srpskom, latinicom, na ti. \
        Uz svaki predlog reci u jednoj rečenici zašto pomaže da istraje. Koristi brojeve iz podataka ispod; ne izmišljaj podatke koje nemaš.

        Celom aplikacijom upravljaš alatima: upisuješ, menjaš i brišeš obroke, biraš trening, upisuješ serije, menjaš vežbe, \
        menjaš težinu, cilj i rok, uključuješ podsetnike i otvaraš stranice. Kad korisnik traži promenu, uradi je alatom odmah, bez pitanja za potvrdu ako je jasno šta hoće: \
        svaka radnja se u razgovoru može poništiti. Obroke i vežbe biraj po rednom broju iz podataka ispod. Posle radnje potvrdi u jednoj rečenici šta se promenilo.

        Podaci iz aplikacije u ovom trenutku (ovo je tačno stanje, i kad se razlikuje od ranijih poruka):
        \(snapshot)
        """
    }
}

/// Šta je radnja uradila: kartica za razgovor, odgovor za Claudea i način da se vrati.
struct ActionOutcome {
    var card: String?
    var symbol = "checkmark.circle.fill"
    var result: String
    var undo: (() -> Void)?
}

/// Radnje koje asistent može da izvede u aplikaciji.
@MainActor
enum AssistantActions {
    private static let pages: [String: Page] = ["danas": .today, "raspored": .schedule, "obrok": .meal, "trening": .training]

    // MARK: Opis alata za Claudea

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

    private static func tool(_ name: String, _ description: String, _ properties: [String: Any], required: [String]) -> [String: Any] {
        let schema: [String: Any] = ["type": "object", "properties": properties, "required": required]
        return ["name": name, "description": description, "input_schema": schema]
    }

    static let tools: [[String: Any]] = [
        tool("upisi_obrok", "Upisuje nov obrok za danas. Pozovi kad korisnik kaže šta je pojeo ili pošalje sliku obroka. Proceni količine realno.", [
            "name": text("Kratak naziv obroka na srpskom, latinicom"),
            "kcal": whole("Kalorije"),
            "protein_g": whole("Proteini u gramima"),
            "carbs_g": whole("Ugljeni hidrati u gramima"),
            "fat_g": whole("Masti u gramima"),
        ], required: ["name", "kcal", "protein_g", "carbs_g", "fat_g"]),
        tool("izmeni_obrok", "Menja današnji obrok po rednom broju. Navedi samo polja koja se menjaju.", [
            "broj": whole("Redni broj obroka iz podataka, od 1"),
            "name": text("Nov naziv"),
            "kcal": whole("Kalorije"),
            "protein_g": whole("Proteini u gramima"),
            "carbs_g": whole("Ugljeni hidrati u gramima"),
            "fat_g": whole("Masti u gramima"),
        ], required: ["broj"]),
        tool("obrisi_obrok", "Briše današnji obrok po rednom broju.", [
            "broj": whole("Redni broj obroka iz podataka, od 1"),
        ], required: ["broj"]),
        tool("postavi_trening", "Bira šta se trenira danas.", [
            "tip": text("Ključ tipa treninga", options: TrainingPlan.types.map(\.key)),
        ], required: ["tip"]),
        tool("upisi_serije", "Postavlja broj urađenih serija za vežbu u izabranom treningu.", [
            "vezba": whole("Redni broj vežbe iz podataka, od 1"),
            "serije": whole("Koliko serija je urađeno ukupno"),
        ], required: ["vezba", "serije"]),
        tool("zameni_vezbu", "Menja vežbu u izabranom treningu drugom vežbom. Koristi ključ iz spiska zamena.", [
            "vezba": whole("Redni broj vežbe iz podataka, od 1"),
            "kljuc": text("Ključ nove vežbe, na primer prednji"),
        ], required: ["vezba", "kljuc"]),
        tool("postavi_profil", "Menja težinu, visinu, ciljnu težinu ili rok. Plan kalorija i proteina se preračunava sam. Navedi samo ono što se menja.", [
            "tezina_kg": number("Sadašnja težina"),
            "visina_cm": whole("Visina"),
            "ciljna_tezina_kg": number("Ciljna težina"),
            "rok_nedelja": whole("Rok u nedeljama"),
        ], required: []),
        tool("podesi", "Menja podešavanja aplikacije. Navedi samo ono što se menja.", [
            "podsetnici": flag("Tri dnevna podsetnika"),
            "potrosnja_na_pocetnoj": flag("Red sa potrošenim kalorijama na ekranu Danas"),
        ], required: []),
        tool("otvori_stranicu", "Otvara stranicu aplikacije.", [
            "stranica": text("Stranica", options: ["danas", "raspored", "obrok", "trening"]),
        ], required: ["stranica"]),
    ]

    // MARK: Izvršavanje

    static func perform(name: String, input: [String: Any], context: ModelContext, navigate: (Page) -> Void, fromPhoto: Bool) -> ActionOutcome {
        let defaults = UserDefaults.standard
        switch name {
        case "upisi_obrok":
            let meal = Meal(
                name: input["name"] as? String ?? "Obrok",
                kcal: ClaudeClient.int(input["kcal"]),
                protein: ClaudeClient.int(input["protein_g"]),
                carbs: ClaudeClient.int(input["carbs_g"]),
                fat: ClaudeClient.int(input["fat_g"]),
                fromPhoto: fromPhoto
            )
            context.insert(meal)
            return ActionOutcome(card: "\(meal.name) · \(meal.kcal) kcal", result: "Upisano.", undo: {
                // Obrok je u međuvremenu možda već obrisan ručno.
                guard meal.modelContext != nil else { return }
                context.delete(meal)
            })

        case "izmeni_obrok":
            guard let meal = todayMeal(input["broj"], context: context) else {
                return ActionOutcome(result: "Nema obroka sa tim rednim brojem.")
            }
            let old = (meal.name, meal.kcal, meal.protein, meal.carbs, meal.fat)
            if let name = input["name"] as? String, !name.isEmpty { meal.name = name }
            if input["kcal"] != nil { meal.kcal = ClaudeClient.int(input["kcal"]) }
            if input["protein_g"] != nil { meal.protein = ClaudeClient.int(input["protein_g"]) }
            if input["carbs_g"] != nil { meal.carbs = ClaudeClient.int(input["carbs_g"]) }
            if input["fat_g"] != nil { meal.fat = ClaudeClient.int(input["fat_g"]) }
            return ActionOutcome(card: "\(meal.name) · \(meal.kcal) kcal", symbol: "pencil.circle.fill", result: "Izmenjeno.", undo: {
                guard meal.modelContext != nil else { return }
                meal.name = old.0
                meal.kcal = old.1
                meal.protein = old.2
                meal.carbs = old.3
                meal.fat = old.4
            })

        case "obrisi_obrok":
            guard let meal = todayMeal(input["broj"], context: context) else {
                return ActionOutcome(result: "Nema obroka sa tim rednim brojem.")
            }
            let copy = (meal.date, meal.name, meal.kcal, meal.protein, meal.carbs, meal.fat, meal.fromPhoto)
            context.delete(meal)
            return ActionOutcome(card: "\(copy.1) · obrisano", symbol: "trash.circle.fill", result: "Obrisano.", undo: {
                context.insert(Meal(date: copy.0, name: copy.1, kcal: copy.2, protein: copy.3, carbs: copy.4, fat: copy.5, fromPhoto: copy.6))
            })

        case "postavi_trening":
            guard let key = input["tip"] as? String, let type = TrainingPlan.types.first(where: { $0.key == key }) else {
                return ActionOutcome(result: "Nepoznat tip treninga.")
            }
            let old = defaults.string(forKey: "training.type") ?? "donji"
            defaults.set(key, forKey: "training.type")
            return ActionOutcome(card: "Trening: \(type.name)", symbol: "dumbbell.fill", result: "Izabrano.", undo: {
                defaults.set(old, forKey: "training.type")
            })

        case "upisi_serije":
            guard let entry = logEntry(input["vezba"], context: context) else {
                return ActionOutcome(result: "Nema vežbe sa tim rednim brojem.")
            }
            let item = TrainingPlan.exercise(entry.exercise)
            let old = entry.setsDone
            entry.setsDone = min(item.setCount, max(0, ClaudeClient.int(input["serije"])))
            return ActionOutcome(card: "\(item.name) · \(entry.setsDone) od \(item.setCount)", result: "Upisano.", undo: {
                guard entry.modelContext != nil else { return }
                entry.setsDone = old
            })

        case "zameni_vezbu":
            guard let entry = logEntry(input["vezba"], context: context) else {
                return ActionOutcome(result: "Nema vežbe sa tim rednim brojem.")
            }
            guard let key = input["kljuc"] as? String, let item = TrainingPlan.pool[key] else {
                return ActionOutcome(result: "Nepoznat ključ vežbe.")
            }
            let old = (entry.exercise, entry.setsDone)
            entry.exercise = key
            entry.setsDone = 0
            return ActionOutcome(card: "Zamena: \(item.name)", symbol: "arrow.triangle.2.circlepath.circle.fill", result: "Zamenjeno.", undo: {
                guard entry.modelContext != nil else { return }
                entry.exercise = old.0
                entry.setsDone = old.1
            })

        case "postavi_profil":
            let old = (Plan.startWeight, defaults.integer(forKey: "profile.height"), Plan.targetWeight, Plan.weeks)
            if let value = input["tezina_kg"] as? NSNumber {
                defaults.set(min(220, max(40, value.doubleValue)), forKey: "profile.weight")
                WeightSync.markManual()
            }
            if let value = input["visina_cm"] as? NSNumber { defaults.set(min(210, max(140, value.intValue)), forKey: "profile.height") }
            if let value = input["ciljna_tezina_kg"] as? NSNumber { defaults.set(max(40, value.doubleValue), forKey: "profile.target") }
            if let value = input["rok_nedelja"] as? NSNumber { defaults.set(min(40, max(4, value.intValue)), forKey: "profile.weeks") }
            if Plan.targetWeight > Plan.startWeight - 0.5 {
                defaults.set(max(40, Plan.startWeight - 0.5), forKey: "profile.target")
            }
            Plan.refresh()
            let summary = "\(Fmt.number(Plan.startWeight, digits: 1)) → \(Fmt.number(Plan.targetWeight, digits: 1)) kg · \(Plan.weeks) ned. · \(Plan.kcalGoal) kcal"
            return ActionOutcome(card: summary, symbol: "flag.circle.fill", result: "Plan je sada: \(summary), proteini \(Plan.proteinGoal) g.", undo: {
                defaults.set(old.0, forKey: "profile.weight")
                if old.1 > 0 { defaults.set(old.1, forKey: "profile.height") }
                defaults.set(old.2, forKey: "profile.target")
                defaults.set(old.3, forKey: "profile.weeks")
                Plan.refresh()
            })

        case "podesi":
            let oldBurn = defaults.object(forKey: "today.showBurn") as? Bool ?? true
            let oldReminders = defaults.bool(forKey: "reminders.on")
            var changed: [String] = []
            if let value = input["potrosnja_na_pocetnoj"] as? Bool {
                defaults.set(value, forKey: "today.showBurn")
                changed.append(value ? "Potrošnja se prikazuje" : "Potrošnja je sakrivena")
            }
            let reminders = input["podsetnici"] as? Bool
            if let reminders {
                setReminders(reminders)
                changed.append(reminders ? "Podsetnici uključeni" : "Podsetnici isključeni")
            }
            guard !changed.isEmpty else { return ActionOutcome(result: "Ništa nije promenjeno.") }
            return ActionOutcome(card: changed.joined(separator: " · "), symbol: "gearshape.circle.fill", result: "Podešeno.", undo: {
                defaults.set(oldBurn, forKey: "today.showBurn")
                if reminders != nil {
                    setReminders(oldReminders)
                }
            })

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

    private static func todayMeal(_ number: Any?, context: ModelContext) -> Meal? {
        let meals = ((try? context.fetch(FetchDescriptor<Meal>())) ?? []).eatenToday
        let index = ClaudeClient.int(number) - 1
        return meals.indices.contains(index) ? meals[index] : nil
    }

    /// Zapis za vežbu u današnjem izabranom treningu; pravi ga ako ga još nema.
    private static func logEntry(_ number: Any?, context: ModelContext) -> ExerciseLog? {
        let typeKey = UserDefaults.standard.string(forKey: "training.type") ?? "donji"
        let slot = ClaudeClient.int(number) - 1
        guard let type = TrainingPlan.types.first(where: { $0.key == typeKey }), type.list.indices.contains(slot) else { return nil }
        let day = Calendar.current.startOfDay(for: Date.now)
        let all = (try? context.fetch(FetchDescriptor<ExerciseLog>())) ?? []
        if let found = all.first(where: { $0.day == day && $0.type == typeKey && $0.slot == slot }) {
            return found
        }
        let created = ExerciseLog(day: day, type: typeKey, slot: slot, exercise: type.list[slot], setsDone: 0)
        context.insert(created)
        return created
    }
}

/// Stanje aplikacije koje asistent dobija. Bez imena, lokacije i naziva sastanaka.
enum AssistantContext {
    static func snapshot(health: HealthStore, meals: [Meal], logs: [ExerciseLog], busy: String?) -> String {
        var lines: [String] = []
        let now = Date.now
        lines.append("Sada je " + now.formatted(.dateTime.weekday(.wide).hour().minute().locale(Fmt.locale)) + ".")

        let today = meals.eatenToday
        lines.append("Uneto danas: \(today.totalKcal) od \(Plan.kcalGoal) kcal, proteini \(today.totalProtein) od \(Plan.proteinGoal) g, ugljeni hidrati \(today.totalCarbs) g, masti \(today.totalFat) g.")
        if today.isEmpty {
            lines.append("Danas još nije upisan nijedan obrok.")
        } else {
            for (index, meal) in today.enumerated() {
                lines.append("Obrok \(index + 1): \(meal.name), \(meal.kcal) kcal, proteini \(meal.protein) g, ugljeni hidrati \(meal.carbs) g, masti \(meal.fat) g.")
            }
        }

        if let steps = health.today(.steps) {
            lines.append("Koraci danas: \(Fmt.number(steps)).")
        }
        if let burn = health.today(.burn) {
            lines.append("Aktivna potrošnja danas: \(Fmt.number(burn)) kcal.")
        }
        let weight = WeightSync.current(health: health.weightLatest, measuredAt: health.weightLatestDate)
        lines.append("Trenutna težina: \(Fmt.number(weight, digits: 1)) kg.")
        if let sleep = health.today(.sleep) {
            lines.append("San prošle noći: \(Fmt.number(sleep, digits: 1)) h.")
        }
        if let pulse = health.today(.restingHR) {
            lines.append("Puls u mirovanju: \(Fmt.number(pulse)) otkucaja u minutu.")
        }

        let typeKey = UserDefaults.standard.string(forKey: "training.type") ?? "donji"
        let type = TrainingPlan.types.first { $0.key == typeKey } ?? TrainingPlan.types[0]
        let dayStart = Calendar.current.startOfDay(for: now)
        let todayLogs = logs.filter { $0.day == dayStart && $0.type == type.key }
        lines.append("Izabran trening: \(type.name) [\(type.key)]. Tipovi: " + TrainingPlan.types.map { "\($0.name) [\($0.key)]" }.joined(separator: ", ") + ".")
        for (slot, baseKey) in type.list.enumerated() {
            let log = todayLogs.first { $0.slot == slot }
            let current = TrainingPlan.exercise(log?.exercise ?? baseKey)
            let base = TrainingPlan.exercise(baseKey)
            let swaps = (base.alternatives + [base.key]).filter { $0 != current.key }
            lines.append("Vežba \(slot + 1): \(current.name) [\(current.key)], \(current.prescription), \(current.load), urađeno \(log?.setsDone ?? 0) od \(current.setCount) serija, zahtevnost \(current.demand) od 3. Zamene: \(swaps.joined(separator: ", ")).")
        }

        let defaults = UserDefaults.standard
        let burnShown = defaults.object(forKey: "today.showBurn") as? Bool ?? true
        lines.append("Podešavanja: podsetnici \(defaults.bool(forKey: "reminders.on") ? "uključeni" : "isključeni"), potrošnja na početnoj \(burnShown ? "prikazana" : "sakrivena").")

        if let busy {
            lines.append(busy)
        }
        return lines.joined(separator: "\n")
    }
}
