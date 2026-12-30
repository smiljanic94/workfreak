import BackgroundTasks
import SwiftData
import SwiftUI
import UserNotifications

/// Podsetnici koje pravi sam telefon. Pravilo je jedno: ako aplikacija nije sigurna, ne šalje ništa.
///
/// Svaki je kratko pitanje na koje se odgovara dugmetom (`ReminderAnswers`). Bez prekora, uzvičnika i roda:
/// „Je l' bilo treninga danas?“, a ne „Nisi trenirao!“.
///
/// Dve vrste:
/// - zakazani: njihov razlog aplikacija zna i dok je zatvorena (obrok nije upisan, veče koje je korisnik sam označio);
///   čim razlog nestane, podsetnik se otkaže.
/// - provereni: propušten trening. Vidi se tek kad telefon pročita Apple Health, pa se šalje samo iz te provere,
///   a ako provera ne uspe ili zakasni, tog dana ne stiže ništa.
@MainActor
enum Reminders {
    static let checkID = "me.workfreak.app.provera"
    private static let prefix = "workfreak."
    private static var round = 0
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "reminders.on") }

    /// Kad korisnik trenira: ono što je izabrao na stranici Raspored, a bez toga beleška asistenta.
    static var trainingTime: DayPart? { DayPlan.training?.part ?? AssistantMemory.shared.trainingTime }

    /// Traži dozvolu i uključuje podsetnike. Vraća false ako dozvola nije data.
    static func enable() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }
        UserDefaults.standard.set(true, forKey: "reminders.on")
        ReminderMemory.resetMornings()
        await plan(mealsToday: lastMeals, weekReady: lastWeekReady)
        return true
    }

    static func disable() {
        round += 1
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: checkID)
    }

    /// Ponovo pravi raspored, na primer posle promene jezika. Ne traži dozvolu.
    static func refresh() async {
        await plan(mealsToday: lastMeals, weekReady: lastWeekReady)
    }

    /// Na naviku je za taj dan odgovoreno na vidžetu: skini samo njen podsetnik. Ostatak rasporeda se ne dira,
    /// jer se u pozadini ne zna da li je danas upisan obrok; ceo raspored se pravi iznova kad se aplikacija otvori.
    static func drop(habit: String, on day: Date) async {
        let center = UNUserNotificationCenter.current()
        let store = HabitStore.shared
        let met = store.habits.contains { $0.id.uuidString == habit && $0.isKeep && store.weekState($0) == .met }
        let ids = await center.pendingNotificationRequests().filter { request in
            guard request.identifier.hasPrefix(prefix), request.content.userInfo["habit"] as? String == habit,
                  let date = request.content.userInfo["day"] as? Double
            else { return false }
            let moment = Date(timeIntervalSince1970: date)
            // Ispunjen dogovor skida i ostale podsetnike za tu nedelju.
            return Calendar.current.isDate(moment, inSameDayAs: day) || (met && HabitStore.weekStart(moment) == HabitStore.weekStart(day))
        }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: ids)
        ReminderMemory.forget(ids)
    }

    /// Odgovor je na vidžetu obrisan, ili je navika odložena: vrati podsetnike te navike. Ispunjena nedelja ih je možda skinula
    /// za više dana, pa se prave iznova za sve. Obrok i nedelja se ne diraju.
    static func restore(habit: String) async {
        await replace { $0.content.userInfo["habit"] as? String == habit } with: { item in
            // U međuvremenu je možda stigao nov odgovor.
            guard let id = item.habit, id.uuidString == habit else { return false }
            return HabitStore.shared.answer(id, on: item.date) == nil
        }
    }

    /// Posle odgovora sa obaveštenja: prave se iznova samo podsetnici o toj temi, jer se u pozadini ne zna sve ostalo.
    static func rebuild(_ topic: ReminderTopic) async {
        let items = await replace { $0.identifier.hasPrefix("\(prefix)\(topic.rawValue).") } with: { $0.topic == topic }
        if topic == .morning { ReminderMemory.rememberMornings(items.map(\.date)) }
    }

    @discardableResult
    private static func replace(_ old: (UNNotificationRequest) -> Bool, with new: (Item) -> Bool) async -> [Item] {
        guard isOn else { return [] }
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) && old($0) }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: ids)
        ReminderMemory.forget(ids)
        // Odgovor „Još ništa“ znači da obroka i dalje nema; inače se pitanje o obroku ovde ne dira.
        let items = schedule(now: .now, mealsToday: 0, weekReady: false, habits: HabitStore.shared).filter(new)
        for item in items {
            try? await center.add(item.request)
            ReminderMemory.add(item.id, at: item.date)
        }
        return items
    }

    /// Pred veče, ili u podne kad se dogovor odnosi na ceo dan.
    nonisolated static func dealMinute(_ change: WeekReview.Change) -> Int { change.kind == .evening ? 17 * 60 : 12 * 60 }

    /// Uneto danas, za poruku o dogovoru.
    static var kcalToday = 0
    private static var lastMeals = 0
    private static var lastWeekReady = false

    /// Pravi ceo raspored iznova iz onoga što se sada zna. Poziva se kad god se to promeni.
    static func plan(mealsToday: Int, weekReady: Bool) async {
        lastMeals = mealsToday
        lastWeekReady = weekReady
        guard isOn else { return }
        round += 1
        let mine = round
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        // Noviji poziv je već krenuo sa svežijim stanjem.
        guard mine == round else { return }
        center.removePendingNotificationRequests(withIdentifiers: old)
        // Jezik ili vreme na dugmetu su se možda promenili.
        ReminderAnswers.register()
        // Ko je energiju za danas već izabrao u aplikaciji, odgovorio je i na jutarnje pitanje.
        if energyChosen { ReminderMemory.resetMornings() }
        let items = schedule(now: .now, mealsToday: mealsToday, weekReady: weekReady, habits: HabitStore.shared)
        ReminderMemory.remember(items)
        ReminderMemory.rememberMornings(items.filter { $0.topic == .morning }.map(\.date))
        for item in items {
            guard mine == round else { return }
            try? await center.add(item.request)
        }
        scheduleCheck()
    }

    // MARK: Zakazani

    struct Item {
        let id: String
        let date: Date
        let title: String
        let body: String
        /// Koja dugmad stoje na obaveštenju. Bez ovoga ih nema.
        var category = ""
        var topic: ReminderTopic?
        var habit: UUID?
        /// Gde vodi dodir. Bez ovoga samo otvara aplikaciju.
        var link: AppLink?
        /// Šta se zadržava kad ih je za jedan dan previše, manje je važnije. `nil` je korisnik sam tražio, pa uvek ostaje.
        var rank: Int?

        var request: UNNotificationRequest {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.categoryIdentifier = category
            var info: [String: Any] = ["day": date.timeIntervalSince1970]
            if let habit { info["habit"] = habit.uuidString }
            if let link { info["link"] = link.rawValue }
            content.userInfo = info
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            return UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
    }

    /// Najviše toliko pitanja dnevno. Podsetnici koje je korisnik sam tražio (navike, dogovori, odloženo) uvek ostaju, ali zauzimaju mesto.
    static let dailyLimit = 3

    /// Ustajanje plus pola sata: ko tek ustaje, ne odgovara. Posle 23:00 je tišina i za onoga ko tada ustaje.
    private static var morningMinute: Int? {
        guard let wake = DayPlan.wake else { return nil }
        let minute = (wake + 30) % 1440
        return (4 * 60..<23 * 60).contains(minute) ? minute : nil
    }

    /// Energija menja samo ugrađene treninge. Ko radi svoj, od jutarnjeg pitanja ne bi imao ništa, pa ga i ne dobija.
    private static var energyMatters: Bool { !TrainingPlan.type(UserDefaults.standard.string(forKey: "training.type") ?? "donji").isOwn }

    private static var energyChosen: Bool {
        guard let pick = TrainingBook.shared.pick else { return false }
        return pick.day == TrainingSnapshot.today && pick.chosen
    }

    /// Isto pitanje na više načina, da ne zvuči kao robot. Bira ga dan, pa se tekst ne menja kad se raspored napravi iznova.
    private static func vary(_ options: [String], _ day: Date) -> String {
        options[(Calendar.current.ordinality(of: .day, in: .era, for: day) ?? 0) % options.count]
    }

    /// Šta se zakazuje. Unapred ide samo tri dana: ko ne otvara aplikaciju, ne dobija podsetnike u nedogled.
    static func schedule(now: Date, mealsToday: Int, weekReady: Bool, habits: HabitStore) -> [Item] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var items: [Item] = []
        func moment(_ offset: Int, _ minute: Int) -> Date? {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day), date > now
            else { return nil }
            return date
        }
        func add(_ name: String, _ date: Date?, _ title: (Date) -> String, _ body: String, category: String = "", topic: ReminderTopic? = nil, habit: UUID? = nil, link: AppLink? = nil, rank: Int? = nil) {
            guard let date else { return }
            items.append(Item(id: prefix + name, date: date, title: title(date), body: body, category: category, topic: topic, habit: habit, link: link, rank: rank))
        }

        // Obrok
        let canEstimate = AssistantLink.isReady
        let mealButtons = canEstimate ? ReminderAnswers.meal : ReminderAnswers.mealManual
        // Dodir vodi tamo gde obrok može odmah da se upiše: u razgovor, a bez asistenta u ručni unos.
        let mealLink: AppLink = canEstimate ? .write : .meal
        let mealBody = canEstimate ? L("Još ništa nije upisano. Slikaj tanjir ili mi napiši.") : L("Još ništa nije upisano. Upiši za pola minuta.")
        for offset in 0..<3 {
            // Danas samo ako još ništa nije upisano. Za naredne dane važi dok se obrok ne upiše, a tada se raspored pravi iznova.
            if offset > 0 || mealsToday == 0 {
                add("unos.\(offset)", moment(offset, 15 * 60), { vary([L("Šta ima za ručak?"), L("Šta je danas bilo na tanjiru?"), L("Je l' bilo ručka?")], $0) }, mealBody,
                    category: mealButtons, topic: .meal, link: mealLink, rank: 1)
            }
            // Veče
            add("vece.\(offset)", moment(offset, Evening.reminder), { vary([L("Kakav je bio dan?"), L("Kako je prošao dan?")], $0) }, L("Ekrani se gase u \(Evening.clock)."),
                category: ReminderAnswers.evening, topic: .evening, rank: 3)
        }
        if mealsToday == 0, let later = ReminderMemory.later(ReminderTopic.meal.rawValue, now: now) {
            add("unos.kasnije", later, { _ in L("Je l' pao neki obrok?") }, mealBody, category: mealButtons, topic: .meal, link: mealLink)
        }

        // Jutro
        if energyMatters, let minute = morningMinute {
            // Danas samo dok energija nije izabrana.
            let days = (0..<3).filter { $0 > 0 || !(energyChosen || ReminderMemory.isClosed(.morning, now: now)) }.compactMap { offset in moment(offset, minute).map { (offset, $0) } }
            for (offset, date) in days.prefix(ReminderMemory.morningsLeft(now: now)) {
                let before = calendar.date(byAdding: .day, value: -1, to: date) ?? date
                add("jutro.\(offset)", date, { _ in minute < 12 * 60 ? L("Kako si jutros?") : L("Kako si danas?") },
                    ReminderMemory.isHard(before) ? L("Juče je bilo teško. Danas može i lakše.") : L("Po odgovoru biram trening za danas."),
                    category: ReminderAnswers.morning, topic: .morning, link: .training, rank: 2)
            }
        }

        // Trening za koji je izabrano „Idem u 17:30“.
        if !ReminderMemory.isClosed(.training, now: now), let start = ReminderMemory.later(ReminderTopic.training.rawValue, now: now) {
            add("trening.kreni", start, { L("Trening u \(Fmt.time($0))") }, L("Vreme je. Vežbe su spremne."), topic: .training, link: .training)
        }

        // Navike
        for habit in habits.habits where !habit.isAuto {
            let name = "navika.\(habit.id.uuidString.prefix(8))"
            let deal = L("Dogovorili smo se: \(habit.rule).")
            for offset in 0..<7 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: today), habit.riskDays.contains(HabitStore.isoWeekday(day)) else { continue }
                // Na današnji dan je već odgovoreno: nema šta da se pita.
                if habits.answer(habit.id, on: day) != nil { continue }
                if habit.isKeep {
                    // Dogovor za ovu nedelju je već ispunjen: podsetnik kreće tek od sledeće.
                    if HabitStore.weekStart(day) == HabitStore.weekStart(now), habits.weekState(habit, at: now) == .met { continue }
                    add("\(name).\(offset)", moment(offset, habit.riskMinute), { _ in L("\(habit.name) danas?") }, deal, category: ReminderAnswers.habitKeep, habit: habit.id)
                    if offset == 0 {
                        add("\(name).kasnije", ReminderMemory.later(habit.id.uuidString, now: now), { _ in L("\(habit.name) danas?") }, deal, category: ReminderAnswers.habitKeep, habit: habit.id)
                    }
                    continue
                }
                let evening = habit.riskMinute >= 17 * 60
                add("\(name).\(offset)", moment(offset, habit.riskMinute), { _ in evening ? L("\(habit.name) večeras?") : L("\(habit.name) danas?") }, deal,
                    category: evening ? ReminderAnswers.habit : ReminderAnswers.habitDay, habit: habit.id)
            }
        }

        // Dogovor iz pregleda nedelje: jednom, na dan za koji važi. Dogovor za svaki dan se vidi na početnoj i ne šalje se.
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let change = WeekPacts.shared.pact(for: HabitStore.weekStart(day))?.change,
                  change.isPointed, change.days.count <= 3, change.days.contains(HabitStore.isoWeekday(day)) else { continue }
            let limit = Fmt.number(change.amount)
            let left = Plan.kcalGoal - kcalToday
            // Koliko ostaje zna se samo za danas; raspored se pravi iznova sa svakim obrokom. Manje od dogovora se ne piše, da se brojevi ne kose.
            let body = offset == 0 && Double(left) >= change.amount ? L("Tako smo se dogovorili. Ostaje još \(Fmt.number(left)) kcal.") : L("Tako smo se dogovorili.")
            add("dogovor.\(offset)", moment(offset, dealMinute(change)), { _ in change.kind == .evening ? L("Večeras: do \(limit) kcal") : L("Danas: do \(limit) kcal") }, body, link: .today)
        }
        if weekReady {
            add("nedelja.0", moment(7 - HabitStore.isoWeekday(now), 18 * 60), { _ in L("Kako je prošla nedelja?") }, L("Hajde da izaberemo jednu stvar za sledeću."),
                category: ReminderAnswers.week, link: .week, rank: 0)
        }
        return limited(items, sentToday: ReminderMemory.sentToday(now: now), now: now)
    }

    /// Previše pitanja u jednom danu: ostaju ona koja je korisnik tražio, a od ostalih najvažnija dok ima mesta.
    static func limited(_ items: [Item], sentToday: Int, now: Date) -> [Item] {
        let calendar = Calendar.current
        return Dictionary(grouping: items) { calendar.startOfDay(for: $0.date) }.flatMap { day, list -> [Item] in
            let asked = list.filter { $0.rank == nil }
            let room = max(0, dailyLimit - asked.count - (calendar.isDate(day, inSameDayAs: now) ? sentToday : 0))
            return asked + list.filter { $0.rank != nil }.sorted { ($0.rank ?? 0) < ($1.rank ?? 0) }.prefix(room)
        }
        .sorted { $0.date < $1.date }
    }

    // MARK: Provereni: propušten trening

    struct TrainingFacts {
        var now: Date
        /// Doba dana u koje korisnik trenira.
        var habit: DayPart
        var trainedDays: Set<Date>
        var readable: Bool
        /// Današnji slobodni termini; `nil` kad kalendar nije dozvoljen.
        var free: [FreeSlot]?
        var minimalDay: Bool
    }

    /// Pitanje o treningu, ili `nil` kad nešto od ovoga nije sigurno ili nema smisla. `slot` je kad može da se stigne danas.
    static func missedTraining(_ facts: TrainingFacts) -> (title: String, body: String, slot: Date?)? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: facts.now)
        let minute = calendar.component(.hour, from: facts.now) * 60 + calendar.component(.minute, from: facts.now)
        // Bez ijednog vidljivog treninga ne zna se da li je čitanje uopšte dozvoljeno.
        guard facts.readable, !facts.minimalDay else { return nil }
        // Doba je prošlo, ali ne predavno, i ima još dana za trening.
        guard minute >= facts.habit.endMinute, minute <= facts.habit.endMinute + 180, minute < 20 * 60 + 30 else { return nil }
        guard !facts.trainedDays.contains(today) else { return nil }
        // Dan odmora: dva treninga zaredom ili pet u poslednjih sedam dana.
        let back = { (days: Int) in calendar.date(byAdding: .day, value: -days, to: today) ?? today }
        if facts.trainedDays.contains(back(1)), facts.trainedDays.contains(back(2)) { return nil }
        if facts.trainedDays.filter({ $0 > back(7) }).count >= 5 { return nil }
        // Navika mora i da se vidi: bar dva treninga u poslednje dve nedelje.
        guard facts.trainedDays.count >= 2 else { return nil }

        let title = vary([L("Je l' bilo treninga danas?"), L("Kako stoji trening danas?")], facts.now)
        if let free = facts.free {
            let quarter = 15.0 * 60
            let start = free.compactMap { slot -> Date? in
                // Bar pola sata od sada, na četvrt sata, da termin može i da se stigne.
                let soon = max(slot.start, facts.now.addingTimeInterval(30 * 60))
                let start = Date(timeIntervalSince1970: (soon.timeIntervalSince1970 / quarter).rounded(.up) * quarter)
                return slot.end.timeIntervalSince(start) >= 60 * 60 ? start : nil
            }.first
            guard let start else { return nil }
            return (title, L("Ako nije, slobodno je u \(Fmt.time(start))."), start)
        }
        return (title, L("Ako nije, i 45 minuta je dosta."), nil)
    }

    /// Kada sledeći put proveriti: na kraju doba u kom korisnik trenira. Dok se to ne zna, nema ni provere.
    private static func scheduleCheck(after: Date = .now) {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: checkID)
        guard isOn, let habit = trainingTime else { return }
        let calendar = Calendar.current
        let end = habit.endMinute
        var date = calendar.date(bySettingHour: end / 60, minute: end % 60, second: 0, of: after) ?? after
        // U toku tri sata posle tog doba proverava se ponovo, posle toga tek sutra.
        if after >= date {
            date = after < date.addingTimeInterval(150 * 60) ? after.addingTimeInterval(20 * 60) : calendar.date(byAdding: .day, value: 1, to: date) ?? date
        }
        if sentToday { date = max(date, calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: after)) ?? date) }
        let request = BGAppRefreshTaskRequest(identifier: checkID)
        request.earliestBeginDate = date
        try? BGTaskScheduler.shared.submit(request)
    }

    private static let sentKey = "reminders.training.sent"
    private static var sentToday: Bool {
        UserDefaults.standard.double(forKey: sentKey) == Calendar.current.startOfDay(for: .now).timeIntervalSince1970
    }

    /// Provera u pozadini. iOS bira tačan trenutak; ako dođe prekasno ili je telefon zaključan, ništa se ne šalje.
    static func check(container: ModelContainer) async {
        defer { scheduleCheck() }
        guard isOn, !sentToday, !ReminderMemory.isClosed(.training), let habit = trainingTime, let state = await HealthStore().trainingState() else { return }
        let calendar = CalendarStore()
        await calendar.load(askIfNeeded: false)
        // I serije upisane u aplikaciji su trening.
        let logs = (try? container.mainContext.fetch(FetchDescriptor(predicate: ExerciseLog.recent))) ?? []
        let logged = Set(logs.filter { $0.setsDone > 0 }.map(\.day))
        let facts = TrainingFacts(
            now: .now,
            habit: habit,
            trainedDays: state.days.union(logged.filter { $0 > Date.now.addingTimeInterval(-14 * 86400) }),
            readable: state.readable,
            free: calendar.status == .ready ? calendar.freeSlots : nil,
            minimalDay: MinimalDay.declared
        )
        guard let text = missedTraining(facts), !Task.isCancelled, await makeRoom() else { return }
        // Vreme na dugmetu mora da bude prijavljeno pre nego što obaveštenje stigne.
        ReminderAnswers.slot = text.slot
        ReminderAnswers.register()
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body
        content.sound = .default
        content.categoryIdentifier = text.slot == nil ? ReminderAnswers.training : ReminderAnswers.trainingAt
        content.userInfo = ["link": AppLink.training.rawValue, "day": Date.now.timeIntervalSince1970]
        UserDefaults.standard.set(Calendar.current.startOfDay(for: .now).timeIntervalSince1970, forKey: sentKey)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: prefix + "trening", content: content, trigger: nil))
        ReminderMemory.add(prefix + "trening", at: .now)
    }

    /// Pitanje o treningu je važnije od večernjeg: kad je dan pun, večernje ustupa mesto. Ako ni to nije dovoljno, trening se ne pita.
    private static func makeRoom() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let waiting = await center.pendingNotificationRequests().filter { request in
            guard request.identifier.hasPrefix(prefix), let day = request.content.userInfo["day"] as? Double else { return false }
            return Calendar.current.isDateInToday(Date(timeIntervalSince1970: day))
        }.map(\.identifier)
        let total = waiting.count + ReminderMemory.sentToday()
        if total < dailyLimit { return true }
        guard total == dailyLimit, let evening = waiting.first(where: { $0.hasPrefix("\(prefix)\(ReminderTopic.evening.rawValue).") }) else { return false }
        center.removePendingNotificationRequests(withIdentifiers: [evening])
        ReminderMemory.forget([evening])
        return true
    }

    #if DEBUG
    /// Raspored kao tekst, za probne korisnike: dan, vreme, pitanje i dugmad.
    static func preview() -> String {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return schedule(now: .now, mealsToday: lastMeals, weekReady: lastWeekReady, habits: HabitStore.shared).map { item in
            let offset = calendar.dateComponents([.day], from: today, to: item.date).day ?? 0
            let buttons = ReminderAnswers.buttons(item.category).map(\.title).joined(separator: "/")
            return "+\(offset) \(Fmt.time(item.date)) \(item.title) \(item.body) [\(buttons)]"
        }
        .joined(separator: "\n")
    }
    #endif
}

/// Doba dana u koje korisnik ima naviku, iz beleške asistenta.
enum DayPart: String, Codable, CaseIterable {
    case jutro, podne, vece

    /// Posle ovog minuta se može reći da je doba prošlo.
    var endMinute: Int {
        switch self {
        case .jutro: return 12 * 60
        case .podne: return 16 * 60
        case .vece: return 20 * 60
        }
    }
}

/// Mesto na koje vodi dodirnuto obaveštenje. Ljuska ga preuzme čim je spremna, i kad dodir tek pokreće aplikaciju.
@Observable
final class LinkInbox {
    static let shared = LinkInbox()
    var target: AppLink?

    private init() {}
}

/// Nevidljivi pratilac: kad se promeni nešto od čega podsetnici zavise, raspored se pravi iznova.
struct ReminderSync: View {
    @Query(filter: Meal.recent) private var meals: [Meal]
    @Environment(\.scenePhase) private var phase
    /// Samo da se raspored napravi iznova kad se promeni; čita ga `Reminders.trainingTime`.
    @AppStorage(DayPlan.trainingKey) private var training = ""
    @AppStorage(DayPlan.wakeKey) private var wake = 0
    /// Svoj trening ne zavisi od energije, pa tada nema jutarnjeg pitanja.
    @AppStorage("training.type") private var type = ""

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            // Ko promeni ustajanje, ponovo dobija jutarnje pitanje i ako je prestalo da stiže.
            .onChange(of: wake) { _, _ in ReminderMemory.resetMornings() }
            .task(id: key) {
                // Posle ponoći je to još jučerašnji unos, a dogovor za danas tek počinje.
                Reminders.kcalToday = FoodDay.isLate(.now) ? 0 : meals.eatenToday.totalKcal
                await Reminders.plan(mealsToday: loggedToday, weekReady: weekReady)
            }
    }

    /// Podsetnik je za dan po kalendaru: obroci upisani posle ponoći su još jučerašnji, pa ga ne otkazuju.
    private var loggedToday: Int { FoodDay.isLate(.now) ? 0 : meals.eatenToday.count }

    /// Pregled nedelje ima smisla tek kad je bar tri dana nešto upisano.
    private var weekReady: Bool {
        let start = HabitStore.weekStart(.now)
        return Set(meals.map { FoodDay.start(of: $0.date) }.filter { $0 >= start }).count >= 3
    }

    /// Dogovori i, na dan kad jedan važi, uneto do sada.
    private var deals: String {
        WeekPacts.shared.list.suffix(2).map { "\($0.week)\($0.change.text)" }.joined() + (WeekPacts.shared.today()?.change.isPointed == true ? "\(meals.eatenToday.totalKcal)" : "")
    }

    private var key: String {
        let store = HabitStore.shared
        let habits = store.habits.map { "\($0.id)\($0.riskDays)\($0.riskMinute)\($0.bedMinute)\($0.limit)\($0.title)\($0.isKeep ? store.used($0) : 0)\(String(describing: store.answer($0.id)))" }.joined()
        let day = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
        let pick = TrainingBook.shared.pick
        let picked = pick?.chosen == true ? "\(pick?.day ?? 0)" : ""
        return "\(day)|\(training)|\(wake)|\(type)|\(picked)|\(AssistantLink.isReady)|\(deals)|\(loggedToday == 0)|\(weekReady)|\(habits)|\(Reminders.trainingTime?.rawValue ?? "")|\(AppLanguage.shared.current.rawValue)|\(phase == .active)"
    }
}
