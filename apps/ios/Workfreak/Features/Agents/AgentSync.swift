import SwiftData
import SwiftUI

/// Jedan povezan računar. Tajna je u Keychain-u, a ovde je samo ono što se vidi u Nalogu.
struct AgentLink: Codable, Identifiable, Equatable {
    /// Šta je agent uradio, za spisak u Nalogu.
    struct Deed: Codable, Equatable {
        enum Kind: String, Codable { case added, changed, deleted, sets }
        var at: Date
        var agent: String
        var kind: Kind
        var name: String
        /// Kalorije obroka, ili ukupan broj urađenih serija.
        var amount: Int
    }

    var id: String
    var name: String
    var server: URL
    var connected = Date.now
    var canWrite = true
    /// Podaci iz Apple Health-a su poseban izbor i uvek počinju isključeni.
    var sharesHealth = false
    var revision = 0
    var lastSync: Date?
    /// Sandučeta više nema; treba povezati iznova.
    var lost = false
    /// Već obrađene izmene i kada su nastale. Server bi staru mogao da pošalje ponovo.
    var seen: [String: Date] = [:]
    /// Od najnovijeg.
    var deeds: [Deed] = []
}

/// Deli zaključanu kopiju sa povezanim računarima i preuzima ono što su njihovi agenti upisali.
@MainActor
@Observable
final class AgentSync {
    static let shared = AgentSync()

    static let days = 90
    /// Sanduče živi 14 dana bez telefona, pa starija izmena ne može da čeka u njemu.
    private static let changeAge: TimeInterval = 15 * 86400
    private static let key = "agents.links"

    private(set) var links: [AgentLink] = [] {
        didSet {
            guard links != oldValue else { return }
            if let data = try? JSONEncoder().encode(links) { UserDefaults.standard.set(data, forKey: Self.key) }
        }
    }

    /// Zašto poslednje deljenje nije uspelo, po računaru.
    private(set) var problems: [String: String] = [:]

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var health: HealthStore?
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var again = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key), let saved = try? JSONDecoder().decode([AgentLink].self, from: data) {
            links = saved
        }
    }

    func start(container: ModelContainer, health: HealthStore) {
        self.container = container
        self.health = health
    }

    // MARK: Veza

    /// Otvara sanduče za računar čiji je kod skeniran.
    func connect(_ code: PairingCode, canWrite: Bool, sharesHealth: Bool) async throws {
        guard let base = FamilyServer.baseURL, let member = KeychainStore.readToken(), let keys = MailboxKeys(secret: code.secret) else {
            throw AssistantError.proxy(L("Za ovo ti treba pozivni kod. Upiši ga u Nalogu, pod Asistent."))
        }
        guard link(keys.id) == nil else { return }
        let round = FamilyServer.round
        let server = MailboxServer(base: base, token: keys.token)
        do {
            try await server.open(member: member)
        } catch {
            throw AssistantError.proxy(Self.explain(error))
        }
        // Podaci su u međuvremenu obrisani, ili tajna ne može da se sačuva: sanduče ne sme da ostane.
        guard FamilyServer.round == round, KeychainStore.saveMailbox(code.secret, id: keys.id) else {
            try? await server.delete()
            throw AssistantError.proxy(L("Veza nije mogla da se sačuva na telefonu."))
        }
        links.append(AgentLink(id: keys.id, name: code.computer, server: base, canWrite: canWrite, sharesHealth: sharesHealth))
        await sync()
    }

    /// Briše kopiju sa servera, pa vezu sa telefona.
    func disconnect(_ id: String) async throws {
        guard let link = link(id) else { return }
        if !link.lost, let keys = Self.keys(id) {
            do {
                try await MailboxServer(base: link.server, token: keys.token).delete()
            } catch {
                throw AssistantError.proxy(Self.explain(error))
            }
        }
        forget(id)
    }

    func disconnectAll() async throws {
        for id in links.map(\.id) { try await disconnect(id) }
    }

    /// Samo sa telefona. Kopija na serveru se obriše sama posle 14 dana.
    func forget(_ id: String) {
        links.removeAll { $0.id == id }
        problems[id] = nil
        KeychainStore.deleteMailbox(id)
    }

    func set(_ id: String, _ change: (inout AgentLink) -> Void) {
        update(id, change)
        Task { await sync() }
    }

    private func link(_ id: String) -> AgentLink? { links.first { $0.id == id } }

    private func update(_ id: String, _ change: (inout AgentLink) -> Void) {
        guard let index = links.firstIndex(where: { $0.id == id }) else { return }
        change(&links[index])
    }

    private static func keys(_ id: String) -> MailboxKeys? {
        KeychainStore.readMailbox(id).flatMap(MailboxKeys.init(secret:))
    }

    private static func explain(_ error: Error) -> String {
        switch error {
        case MailboxServer.Problem.refused(let status, let message):
            return FamilyServer.problem(status: status, serverText: message, redeeming: false)
        case MailboxServer.Problem.gone:
            return L("Server ne podržava povezivanje računara.")
        default:
            return L("Server nije dostupan. Proveri mrežu, pa pokušaj ponovo.")
        }
    }

    // MARK: Razmena

    /// Preuzima izmene i šalje novo stanje. Pozivi se ne preklapaju: nov poziv produži onaj koji traje.
    func sync() async {
        guard !links.isEmpty else { return }
        if let running {
            again = true
            return await running.value
        }
        let task = Task {
            repeat {
                again = false
                for id in links.map(\.id) { await sync(id) }
            } while again
            running = nil
        }
        running = task
        await task.value
    }

    private func sync(_ id: String) async {
        guard let container, let link = link(id), !link.lost else { return }
        // Dok se Health prvi put čita, presek bi bio bez brojeva koje korisnik deli. `ContentView` zove ponovo kad se učita.
        if link.sharesHealth, let health, health.history.isEmpty, health.status == .idle || health.status == .loading { return }
        guard let keys = Self.keys(id) else {
            // Telefon vraćen iz rezervne kopije nema tajnu. Dok je zaključan, tajna samo ne može da se pročita.
            if UIApplication.shared.isProtectedDataAvailable { update(id) { $0.lost = true } }
            return
        }
        let server = MailboxServer(base: link.server, token: keys.token)
        do {
            let waiting = try await server.read().changes
            // Veza je možda prekinuta dok je odgovor stizao.
            guard self.link(id) != nil else { return }
            let applied = waiting.filter { receive($0, keys: keys, link: id, in: container.mainContext) }.map(\.id)

            guard let current = self.link(id) else { return }
            let revision = max(current.revision + 1, Int(Date.now.timeIntervalSince1970 * 1000))
            let sealed = try keys.sealSnapshot(snapshot(for: current, in: container.mainContext).json())
            update(id) { $0.revision = revision }
            try await server.save(sealed, revision: revision, applied: applied)
            update(id) { $0.lastSync = .now }
            problems[id] = nil
        } catch MailboxServer.Problem.gone {
            update(id) { $0.lost = true }
            problems[id] = nil
        } catch {
            if self.link(id) != nil { problems[id] = Self.explain(error) }
        }
    }

    // MARK: Izmene sa računara

    /// Upisuje jednu izmenu. Ona koja ne prolazi proveru se preskače i skida sa servera zajedno sa ostalima.
    /// `false` samo kad upis u bazu nije uspeo: izmena tada ostaje na serveru i pokušava se ponovo.
    private func receive(_ item: MailboxServer.Waiting.Change, keys: MailboxKeys, link id: String, in context: ModelContext) -> Bool {
        guard let link = link(id), link.seen[item.id] == nil,
              let json = try? keys.openChange(item.data, id: item.id), let change = try? AgentChange.parse(json) else { return true }
        let age = Date.now.timeIntervalSince(change.madeAt)
        guard age < Self.changeAge, age > -86400 else { return true }

        // Računar i sam odbija upis kad sme samo da čita, ali važi ova provera.
        let deed = link.canWrite ? Self.apply(change, in: context) : nil
        do {
            // Ponovljen pokušaj ne menja ništa, ali izmena iz prošlog možda još čeka da se sačuva.
            if context.hasChanges { try context.save() }
        } catch {
            return false
        }
        update(id) {
            $0.seen = $0.seen.filter { Date.now.timeIntervalSince($0.value) < Self.changeAge + 86400 }
            $0.seen[item.id] = change.madeAt
            if let deed { $0.deeds = Array(([deed] + $0.deeds).prefix(10)) }
        }
        return true
    }

    static func apply(_ change: AgentChange, in context: ModelContext) -> AgentLink.Deed? {
        func deed(_ kind: AgentLink.Deed.Kind, _ name: String, _ amount: Int) -> AgentLink.Deed {
            .init(at: change.madeAt, agent: change.agent, kind: kind, name: name, amount: amount)
        }
        func find(_ id: String) -> Meal? {
            try? context.fetch(FetchDescriptor<Meal>(predicate: #Predicate { $0.uid == id })).first
        }
        /// Dan u poslednjih 90, ne u budućnosti.
        func day(_ text: String) -> Date? {
            guard let day = Clock.day(text), day <= .now, day >= Date.now.addingTimeInterval(-Double(Self.days + 1) * 86400) else { return nil }
            return day
        }

        switch change.action {
        case .logMeal(let date, let shared):
            guard find(shared.id) == nil, let day = day(date), let moment = Clock.moment(day, shared.time) else { return nil }
            let meal = Meal(date: moment, name: shared.name, kcal: shared.kcal, protein: shared.protein, carbs: shared.carbs, fat: shared.fat, fromPhoto: false)
            meal.uid = shared.id
            context.insert(meal)
            return deed(.added, meal.name, meal.kcal)
        case .updateMeal(let id, let fields):
            guard let meal = find(id) else { return nil }
            if let time = fields.time, let moment = Clock.moment(meal.date, time) { meal.date = moment }
            meal.name = fields.name ?? meal.name
            meal.kcal = fields.kcal ?? meal.kcal
            meal.protein = fields.protein ?? meal.protein
            meal.carbs = fields.carbs ?? meal.carbs
            meal.fat = fields.fat ?? meal.fat
            return deed(.changed, meal.name, meal.kcal)
        case .deleteMeal(let id):
            guard let meal = find(id) else { return nil }
            let result = deed(.deleted, meal.name, meal.kcal)
            context.delete(meal)
            return result
        case .logSets(let date, let place, let done):
            guard let day = day(date), let item = logSets(place, on: day, done: done, in: context) else { return nil }
            return deed(.sets, item.name, done)
        }
    }

    /// `place` je „tip/mesto/vežba“. Vežba je u oznaci, pa se serije ne upišu na drugu ako je trening u međuvremenu izmenjen.
    private static func logSets(_ place: String, on day: Date, done: Int, in context: ModelContext) -> Exercise? {
        let parts = place.split(separator: "/").map(String.init)
        guard parts.count == 3, let slot = Int(parts[1]), let item = TrainingPlan.find(parts[2]), done <= item.setCount else { return nil }
        let type = parts[0], start = Calendar.current.startOfDay(for: day)
        let logs = (try? context.fetch(FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.day == start && $0.type == type }))) ?? []
        var log = logs.first { $0.slot == slot && $0.exercise == item.key } ?? logs.first { $0.exercise == item.key }
        if log == nil {
            guard let list = TrainingPlan.types.first(where: { $0.key == type })?.list,
                  let free = list.indices.contains(slot) && list[slot] == item.key ? slot : list.firstIndex(of: item.key),
                  !logs.contains(where: { $0.slot == free }) else { return nil }
            let created = ExerciseLog(day: start, type: type, slot: free, exercise: item.key, setsDone: 0)
            context.insert(created)
            log = created
        }
        guard let log else { return nil }
        let last = LiftBook.shared.sessions(item.key, before: start, in: context).last
        let fill = log.entries.compactMap { $0 }.last ?? SetEntry(kg: Lifts.startKg(item, last: last), reps: item.repRange.lowerBound)
        log.setDone(done, fill: fill)
        LiftBook.shared.changed(on: start)
        return item
    }

    // MARK: Presek

    private func snapshot(for link: AgentLink, in context: ModelContext) -> SharedSnapshot {
        let today = Calendar.current.startOfDay(for: .now)
        let from = Calendar.current.date(byAdding: .day, value: 1 - Self.days, to: today) ?? today
        var days: [String: SharedSnapshot.Day] = [:]
        func edit(_ date: Date, _ change: (inout SharedSnapshot.Day) -> Void) {
            let key = Clock.date(date)
            change(&days[key, default: .init(date: key)])
        }

        for meal in (try? context.fetch(FetchDescriptor<Meal>(predicate: #Predicate { $0.date >= from }, sortBy: [SortDescriptor(\.date)]))) ?? [] {
            // Obroci upisani pre povezivanja dobijaju oznaku tek sada.
            if meal.uid.isEmpty { meal.uid = UUID().uuidString.lowercased() }
            edit(meal.date) {
                $0.meals.append(.init(id: meal.uid, time: Clock.time(meal.date), name: meal.name, kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat))
            }
        }
        try? context.save()

        let logs = (try? context.fetch(FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.day >= from }, sortBy: [SortDescriptor(\.slot)]))) ?? []
        for (day, rows) in Dictionary(grouping: logs, by: \.day) where day != today {
            let done = rows.filter { $0.setsDone > 0 }
            if !done.isEmpty { edit(day) { $0.training = Self.training(done, names: Self.names(done)) } }
        }
        edit(today) { $0.training = Self.today(logs.filter { $0.day == today }, on: today, in: context) }

        if link.sharesHealth, let health {
            // Svaka mera za sebe: kad čitanje jedne ne uspe, ostale ipak idu.
            func add(_ metric: Metric, _ change: (inout SharedSnapshot.Health, Double) -> Void) {
                for entry in health.history[metric] ?? [] {
                    guard let value = entry.value else { continue }
                    edit(entry.date) {
                        var shared = $0.health ?? .init()
                        change(&shared, value)
                        $0.health = shared
                    }
                }
            }
            add(.steps) { $0.steps = Int($1.rounded()) }
            add(.sleep) { $0.sleep = ($1 * 10).rounded() / 10 }
            add(.weight) { $0.weight = ($1 * 10).rounded() / 10 }
        }

        return SharedSnapshot(
            madeAt: .now,
            timeZone: TimeZone.current.identifier,
            readOnly: !link.canWrite,
            goals: .init(kcal: Plan.kcalGoal, protein: Plan.proteinGoal),
            notes: AssistantMemory.shared.notes.map(\.text),
            days: days.values.sorted { $0.date < $1.date }
        )
    }

    private static func names(_ rows: [ExerciseLog]) -> String {
        var names: [String] = []
        for row in rows {
            let name = TrainingPlan.types.first { $0.key == row.type }?.name ?? L("Trening")
            if !names.contains(name) { names.append(name) }
        }
        return names.joined(separator: " + ")
    }

    private static func item(type: String, slot: Int, _ exercise: Exercise, done: Int, kg: Double?) -> SharedSnapshot.Item {
        .init(
            id: "\(type)/\(slot)/\(exercise.key)", name: exercise.name, prescription: exercise.prescription,
            load: kg.map(exercise.loadLabel) ?? "", done: done, total: max(done, exercise.setCount)
        )
    }

    private static func training(_ rows: [ExerciseLog], names: String) -> SharedSnapshot.Training {
        .init(name: names, exercises: rows.map {
            item(type: $0.type, slot: $0.slot, TrainingPlan.exercise($0.exercise), done: $0.setsDone, kg: $0.entries.compactMap { $0 }.last?.kg)
        })
    }

    /// Ceo izabrani trening, i ono što je danas već urađeno u nekom drugom.
    private static func today(_ logs: [ExerciseLog], on day: Date, in context: ModelContext) -> SharedSnapshot.Training {
        let type = TrainingPlan.type(UserDefaults.standard.string(forKey: "training.type") ?? "donji")
        var result = SharedSnapshot.Training(name: type.name, exercises: type.order.map { slot in
            let log = logs.first { $0.type == type.key && $0.slot == slot }
            let exercise = TrainingPlan.exercise(log?.exercise ?? type.list[slot])
            let kg = log?.entries.compactMap { $0 }.last?.kg ?? Lifts.startKg(exercise, last: LiftBook.shared.sessions(exercise.key, before: day, in: context).last)
            return item(type: type.key, slot: slot, exercise, done: log?.setsDone ?? 0, kg: kg)
        })
        let other = logs.filter { $0.setsDone > 0 && !($0.type == type.key && type.list.indices.contains($0.slot)) }
        result.exercises += training(other, names: "").exercises
        return result
    }
}

/// Nevidljivi pratilac: kad se nešto upiše, povezani računari dobijaju novo stanje.
struct AgentWatcher: View {
    @Query(filter: Meal.recent) private var meals: [Meal]
    @Query(filter: ExerciseLog.editable) private var logs: [ExerciseLog]
    @AppStorage("plan.kcal") private var goal = Plan.Defaults.kcal
    @AppStorage("plan.protein") private var proteinGoal = Plan.Defaults.protein
    @AppStorage("training.type") private var typeKey = "donji"
    @Environment(\.scenePhase) private var phase
    @State private var waiting: Task<Void, Never>?

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: key) { _, _ in
                waiting?.cancel()
                waiting = Task {
                    // Nekoliko brzih izmena, na primer serija za serijom, ide zajedno.
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { return }
                    waiting = nil
                    await AgentSync.shared.sync()
                }
            }
            .onChange(of: phase) { _, phase in
                guard phase == .background, waiting != nil else { return }
                waiting?.cancel()
                waiting = nil
                flush()
            }
    }

    /// Upisano neposredno pred zatvaranje aplikacije: iOS daje još malo vremena da se pošalje.
    private func flush() {
        let app = UIApplication.shared
        var id = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard id != .invalid else { return }
            app.endBackgroundTask(id)
            id = .invalid
        }
        id = app.beginBackgroundTask { end() }
        Task {
            await AgentSync.shared.sync()
            end()
        }
    }

    private var key: Int {
        guard !AgentSync.shared.links.isEmpty else { return 0 }
        var hasher = Hasher()
        for meal in meals {
            hasher.combine(meal.date)
            hasher.combine(meal.name)
            hasher.combine([meal.kcal, meal.protein, meal.carbs, meal.fat])
        }
        for log in logs {
            hasher.combine(log.day)
            hasher.combine([log.type, log.exercise, log.detail])
            hasher.combine([log.slot, log.setsDone])
        }
        hasher.combine([goal, proteinGoal])
        hasher.combine(typeKey)
        hasher.combine(TrainingBook.shared.own.workouts.map(\.list))
        hasher.combine(TrainingBook.shared.energy)
        hasher.combine(AssistantMemory.shared.notes.map(\.text))
        return hasher.finalize()
    }
}
