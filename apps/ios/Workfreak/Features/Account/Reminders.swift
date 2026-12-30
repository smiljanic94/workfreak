import BackgroundTasks
import SwiftData
import SwiftUI
import UserNotifications

/// Podsetnici koje pravi sam telefon. Pravilo je jedno: ako aplikacija nije sigurna, ne šalje ništa.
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
    }

    /// Odgovor je na vidžetu obrisan: vrati podsetnike te navike. Ispunjena nedelja ih je možda skinula za više dana,
    /// pa se prave iznova za sve. Obrok i nedelja se ne diraju.
    static func restore(habit: String) async {
        guard isOn else { return }
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) && $0.content.userInfo["habit"] as? String == habit }
        center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier))
        for item in schedule(now: .now, mealsToday: 1, weekReady: false, habits: HabitStore.shared) where item.habit?.uuidString == habit {
            // U međuvremenu je možda stigao nov odgovor.
            guard let id = item.habit, HabitStore.shared.answer(id, on: item.date) == nil else { continue }
            try? await center.add(item.request)
        }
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
        for item in schedule(now: .now, mealsToday: mealsToday, weekReady: weekReady, habits: HabitStore.shared) {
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
        var habit: UUID?
        /// Navika koja se održava: na obaveštenju je samo dugme „Urađeno“.
        var keep = false
        /// Gde vodi dodir. Bez ovoga samo otvara aplikaciju.
        var link: AppLink?

        var request: UNNotificationRequest {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            if let habit {
                content.categoryIdentifier = keep ? "habit.keep" : "habit"
                content.userInfo = ["habit": habit.uuidString, "day": date.timeIntervalSince1970]
            } else if let link {
                content.userInfo = ["link": link.rawValue]
            }
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            return UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
    }

    /// Šta se zakazuje. Unapred ide samo tri dana: ko ne otvara aplikaciju, ne dobija podsetnike u nedogled.
    static func schedule(now: Date, mealsToday: Int, weekReady: Bool, habits: HabitStore) -> [Item] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var items: [Item] = []
        func add(_ name: String, _ offset: Int, _ minute: Int, _ title: String, _ body: String, habit: UUID? = nil, keep: Bool = false, link: AppLink? = nil) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day), date > now
            else { return }
            items.append(Item(id: "\(prefix)\(name).\(offset)", date: date, title: title, body: body, habit: habit, keep: keep, link: link))
        }

        for offset in 0..<3 {
            // Danas samo ako još ništa nije upisano. Za naredne dane važi dok se obrok ne upiše, a tada se raspored pravi iznova.
            if offset > 0 || mealsToday == 0 {
                add("unos", offset, 15 * 60, L("Unos"), L("Danas još ništa nije upisano. Slikaj sledeći tanjir."))
            }
            add("vece", offset, Evening.reminder, L("Ekrani se gase u \(Evening.clock)"), L("Zatvori dan i idi na spavanje. Sutra se plan nastavlja."))
        }
        for habit in habits.habits where !habit.isAuto {
            for offset in 0..<7 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: today), habit.riskDays.contains(HabitStore.isoWeekday(day)) else { continue }
                // Na današnji dan je već odgovoreno: nema šta da se pita.
                if habits.answer(habit.id, on: day) != nil { continue }
                if habit.isKeep {
                    // Dogovor za ovu nedelju je već ispunjen: podsetnik kreće tek od sledeće.
                    if HabitStore.weekStart(day) == HabitStore.weekStart(now), habits.weekState(habit, at: now) == .met { continue }
                    add("navika.\(habit.id.uuidString.prefix(8))", offset, habit.riskMinute, habit.name, L("Dogovor je: \(habit.rule). Danas je dan za to."), habit: habit.id, keep: true)
                    continue
                }
                add("navika.\(habit.id.uuidString.prefix(8))", offset, habit.riskMinute, habit.name, L("Dogovor je: \(habit.rule). Kako stoji večeras?"), habit: habit.id)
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
            let body = offset == 0 && Double(left) >= change.amount ? L("Dogovor za danas. Ostaje još \(Fmt.number(left)) kcal.") : L("Dogovor iz pregleda nedelje.")
            add("dogovor", offset, dealMinute(change), change.kind == .evening ? L("Večeras: do \(limit) kcal") : L("Danas: do \(limit) kcal"), body, link: .today)
        }
        if weekReady {
            let offset = 7 - HabitStore.isoWeekday(now)
            add("nedelja", offset, 18 * 60, L("Tvoja nedelja"), L("Pregled je spreman, sa jednom promenom za sledeću."), link: .week)
        }
        return items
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

    /// Tekst podsetnika, ili `nil` kad nešto od ovoga nije sigurno ili nema smisla.
    static func missedTraining(_ facts: TrainingFacts) -> (title: String, body: String)? {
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

        if let free = facts.free {
            let quarter = 15.0 * 60
            let start = free.compactMap { slot -> Date? in
                // Bar pola sata od sada, na četvrt sata, da termin može i da se stigne.
                let soon = max(slot.start, facts.now.addingTimeInterval(30 * 60))
                let start = Date(timeIntervalSince1970: (soon.timeIntervalSince1970 / quarter).rounded(.up) * quarter)
                return slot.end.timeIntervalSince(start) >= 60 * 60 ? start : nil
            }.first
            guard let start else { return nil }
            return (L("Trening još nije odrađen"), L("Slobodno je u \(Fmt.time(start)). Tada, ili sutra u isto vreme kao obično."))
        }
        return (L("Trening još nije odrađen"), L("Odvoji 45 minuta danas, ili sutra u isto vreme kao obično."))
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
        guard isOn, !sentToday, let habit = trainingTime, let state = await HealthStore().trainingState() else { return }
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
        guard let text = missedTraining(facts), !Task.isCancelled else { return }
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body
        content.sound = .default
        UserDefaults.standard.set(Calendar.current.startOfDay(for: .now).timeIntervalSince1970, forKey: sentKey)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: prefix + "trening", content: content, trigger: nil))
    }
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

/// Prima odgovor sa obaveštenja: navika se upiše bez otvaranja aplikacije.
final class NotificationReceiver: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationReceiver()

    /// Dugmad na obaveštenju; tekst je na jeziku aplikacije u trenutku registracije.
    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: "habit",
                actions: [
                    UNNotificationAction(identifier: "habit.no", title: L("Ne večeras")),
                    UNNotificationAction(identifier: "habit.yes", title: L("Da, večeras")),
                ],
                intentIdentifiers: []
            ),
            UNNotificationCategory(
                identifier: "habit.keep",
                actions: [UNNotificationAction(identifier: "habit.yes", title: L("Urađeno"))],
                intentIdentifiers: []
            ),
        ])
    }

    /// Bez `async`: ta verzija sistemu javi da je gotova van glavne niti, a on to traži na glavnoj.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier, let target = (info["link"] as? String).flatMap(AppLink.init(rawValue:)) {
            Task { @MainActor in
                LinkInbox.shared.target = target
                completionHandler()
            }
            return
        }
        guard ["habit.no", "habit.yes"].contains(response.actionIdentifier),
              let id = (info["habit"] as? String).flatMap(UUID.init(uuidString:)),
              let day = info["day"] as? Double
        else {
            DispatchQueue.main.async(execute: completionHandler)
            return
        }
        let happened = response.actionIdentifier == "habit.yes"
        Task { @MainActor in
            let date = Date(timeIntervalSince1970: day)
            HabitStore.shared.setAnswer(id, happened, on: date)
            // Aplikacija je možda pokrenuta samo zbog ovoga, pa se raspored neće sam napraviti iznova.
            await Reminders.drop(habit: id.uuidString, on: date)
            completionHandler()
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

/// Nevidljivi pratilac: kad se promeni nešto od čega podsetnici zavise, raspored se pravi iznova.
struct ReminderSync: View {
    @Query(filter: Meal.recent) private var meals: [Meal]
    @Environment(\.scenePhase) private var phase
    /// Samo da se raspored napravi iznova kad se promeni; čita ga `Reminders.trainingTime`.
    @AppStorage(DayPlan.trainingKey) private var training = ""

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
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
        return "\(day)|\(training)|\(deals)|\(loggedToday == 0)|\(weekReady)|\(habits)|\(Reminders.trainingTime?.rawValue ?? "")|\(AppLanguage.shared.current.rawValue)|\(phase == .active)"
    }
}
