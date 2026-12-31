import Foundation
import SwiftData
import UserNotifications

/// Šta aplikacija pita obaveštenjem, osim navika. Svako pitanje ima svoja dugmad i svoje mesto u rasporedu.
enum ReminderTopic: String {
    case meal = "unos"
    case training = "trening"
    case morning = "jutro"
    case evening = "vece"
}

/// Šta je poslato i šta je odgovoreno. Sve je samo na telefonu i briše se sa ostalim podacima.
enum ReminderMemory {
    private static let sentKey = "reminders.sent"
    private static let laterKey = "reminders.later"
    private static let closedKey = "reminders.closed"
    private static let morningsKey = "reminders.mornings"
    private static let hardKey = "reminders.hard"

    /// Posle ovog minuta se ništa ne odlaže: veče ima svoje pitanje, a zatim je tišina.
    private static let lastMinute = 21 * 60 + 30
    /// Toliko jutara bez odgovora i pitanje prestaje da stiže.
    private static let patience = 3

    private static var defaults: UserDefaults { .standard }
    private static func day(_ date: Date) -> Double { Calendar.current.startOfDay(for: date).timeIntervalSince1970 }

    private static func times(_ key: String) -> [String: Double] { defaults.dictionary(forKey: key) as? [String: Double] ?? [:] }

    // MARK: Poslato

    /// Obaveštenja kojima je danas prošlo vreme. Broji se ono što je zakazano, jer iOS ne javlja šta je isporučeno.
    static func sentToday(now: Date = .now) -> Int {
        times(sentKey).values.filter { $0 <= now.timeIntervalSince1970 && $0 >= day(now) }.count
    }

    /// Nov raspored zamenjuje ono što još nije stiglo; ono što je danas stiglo ostaje.
    static func remember(_ items: [Reminders.Item], now: Date = .now) {
        var kept = times(sentKey).filter { $0.value <= now.timeIntervalSince1970 && $0.value >= day(now) }
        for item in items { kept[item.id] = item.date.timeIntervalSince1970 }
        defaults.set(kept, forKey: sentKey)
    }

    static func add(_ id: String, at date: Date) {
        var all = times(sentKey)
        all[id] = date.timeIntervalSince1970
        defaults.set(all, forKey: sentKey)
    }

    static func forget(_ ids: [String]) {
        defaults.set(times(sentKey).filter { !ids.contains($0.key) }, forKey: sentKey)
    }

    // MARK: Odgovoreno

    /// Odgovoreno je: za to se tog dana više ne pita.
    static func close(_ topic: ReminderTopic, now: Date = .now) {
        var all = times(closedKey)
        all[topic.rawValue] = day(now)
        defaults.set(all, forKey: closedKey)
        clearLater(topic.rawValue)
    }

    static func isClosed(_ topic: ReminderTopic, now: Date = .now) -> Bool { times(closedKey)[topic.rawValue] == day(now) }

    // MARK: Odloženo

    /// „Još ništa“ i „Kasnije“: pita još jednom, ali ne posle 21:30.
    static func postpone(_ key: String, hours: Double, now: Date = .now) {
        let date = now.addingTimeInterval(hours * 3600)
        let calendar = Calendar.current
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        guard calendar.isDate(date, inSameDayAs: now), minute <= lastMinute else { return clearLater(key) }
        setLater(key, date)
    }

    static func setLater(_ key: String, _ date: Date) {
        var all = times(laterKey)
        all[key] = date.timeIntervalSince1970
        defaults.set(all, forKey: laterKey)
    }

    static func clearLater(_ key: String) {
        var all = times(laterKey)
        all[key] = nil
        defaults.set(all, forKey: laterKey)
    }

    static func later(_ key: String, now: Date = .now) -> Date? {
        guard let time = times(laterKey)[key] else { return nil }
        let date = Date(timeIntervalSince1970: time)
        return date > now && Calendar.current.isDate(date, inSameDayAs: now) ? date : nil
    }

    // MARK: Jutro

    private static func mornings() -> [Double] { defaults.array(forKey: morningsKey) as? [Double] ?? [] }

    /// Koliko još jutara sme da pita: tri minus ona koja su prošla bez odgovora.
    static func morningsLeft(now: Date = .now) -> Int {
        max(0, patience - mornings().filter { $0 <= now.timeIntervalSince1970 }.count)
    }

    static func rememberMornings(_ dates: [Date], now: Date = .now) {
        defaults.set(mornings().filter { $0 <= now.timeIntervalSince1970 } + dates.map(\.timeIntervalSince1970), forKey: morningsKey)
    }

    /// Korisnik se javio, ili je podsetnike uključio iznova: brojanje kreće od početka.
    static func resetMornings() { defaults.removeObject(forKey: morningsKey) }

    // MARK: Težak dan

    /// Sinoć je na „Kakav je bio dan?“ odgovoreno „Težak“. Zato danas kreće sa lakšim treningom, dok korisnik ne izabere drugačije.
    static var hardYesterday: Bool {
        guard let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) else { return false }
        return defaults.double(forKey: hardKey) == day(yesterday)
    }

    static func setHard(_ hard: Bool, on date: Date) { defaults.set(hard ? day(date) : 0, forKey: hardKey) }

    static func isHard(_ date: Date) -> Bool { defaults.double(forKey: hardKey) == day(date) }
}

/// Dugmad na obaveštenjima i ono što urade. Sve osim slikanja i pisanja se završi bez otvaranja aplikacije.
@MainActor
enum ReminderAnswers {
    /// Baza za radnje iz pozadine. Postavlja je `WorkfreakApp`.
    static var container: ModelContainer?

    static let meal = "meal"
    static let mealManual = "meal.manual"
    static let training = "training"
    static let trainingAt = "training.at"
    static let morning = "morning"
    static let evening = "evening"
    static let week = "week"
    static let habit = "habit"
    static let habitDay = "habit.day"
    static let habitKeep = "habit.keep"

    /// Vreme na dugmetu „Idem u 17:30“. Pamti se, jer se dugmad prijavljuju iznova pri svakom pokretanju.
    static var slot: Date? {
        get {
            let time = UserDefaults.standard.double(forKey: "reminders.slot")
            return time > 0 ? Date(timeIntervalSince1970: time) : nil
        }
        set { UserDefaults.standard.set(newValue?.timeIntervalSince1970 ?? 0, forKey: "reminders.slot") }
    }

    private static func action(_ id: String, _ title: String, opens: Bool = false) -> UNNotificationAction {
        UNNotificationAction(identifier: id, title: title, options: opens ? [.foreground] : [])
    }

    /// Dugmad po vrsti pitanja, na jeziku aplikacije.
    static func buttons(_ category: String) -> [UNNotificationAction] {
        switch category {
        case meal:
            return [action("meal.photo", L("Slikaj"), opens: true), action("meal.write", L("Napiši"), opens: true), action("meal.none", L("Još ništa"))]
        case mealManual:
            return [action("meal.write", L("Upiši"), opens: true), action("meal.none", L("Još ništa"))]
        case training:
            return [action("training.yes", L("Jeste")), action("training.no", L("Danas ne"))]
        case trainingAt:
            return [action("training.yes", L("Jeste"))]
                + (slot.map { [action("training.go", L("Idem u \(Fmt.time($0))"))] } ?? [])
                + [action("training.no", L("Danas ne"))]
        case morning:
            return [action("morning.full", L("Odlično")), action("morning.normal", L("Normalno")), action("morning.low", L("Umorno"))]
        case evening:
            return [action("evening.good", L("Dobar")), action("evening.hard", L("Težak"))]
        case week:
            return [action("week.open", L("Otvori"), opens: true)]
        case habit:
            return [action("habit.no", L("Ne večeras")), action("habit.yes", L("Da, večeras"))]
        case habitDay:
            return [action("habit.no", L("Ne")), action("habit.yes", L("Da"))]
        case habitKeep:
            return [action("habit.yes", L("Urađeno")), action("habit.later", L("Kasnije"))]
        default:
            return []
        }
    }

    /// Prijavljuje dugmad. Zove se pri pokretanju, posle promene jezika i kad se promeni vreme na dugmetu.
    static func register() {
        let all = [meal, mealManual, training, trainingAt, morning, evening, week, habit, habitDay, habitKeep]
        UNUserNotificationCenter.current().setNotificationCategories(Set(all.map {
            UNNotificationCategory(identifier: $0, actions: buttons($0), intentIdentifiers: [])
        }))
    }

    /// Podaci sa obaveštenja na koje je odgovoreno.
    struct Source: Sendable {
        var link: String?
        var habit: String?
        var day: Double?
    }

    static func handle(_ action: String, from source: Source, now: Date = .now) async {
        if action == UNNotificationDefaultActionIdentifier || action == "week.open" {
            LinkInbox.shared.target = source.link.flatMap(AppLink.init(rawValue:))
            // I dodir je znak da se jutarnje pitanje čita.
            if source.link == AppLink.training.rawValue { ReminderMemory.resetMornings() }
            return
        }
        let day = source.day.map(Date.init(timeIntervalSince1970:)) ?? now
        // Juče postavljeno pitanje o danu nema šta da promeni danas. Navike pamte svoj dan, a veče sme da se odgovori i posle ponoći.
        let fresh = Calendar.current.isDate(day, inSameDayAs: now)
        switch action {
        case "habit.no", "habit.yes":
            guard let id = source.habit, let habit = UUID(uuidString: id) else { return }
            HabitStore.shared.setAnswer(habit, action == "habit.yes", on: day)
            ReminderMemory.clearLater(id)
            // Aplikacija je možda pokrenuta samo zbog ovoga, pa se raspored neće sam napraviti iznova.
            await Reminders.drop(habit: id, on: day)
        case "habit.later":
            guard fresh, let id = source.habit else { return }
            ReminderMemory.postpone(id, hours: 2, now: now)
            await Reminders.restore(habit: id)
        case "meal.photo":
            LinkInbox.shared.target = .camera
        case "meal.write":
            LinkInbox.shared.target = AssistantLink.isReady ? .write : .meal
        case "meal.none":
            guard fresh else { return }
            ReminderMemory.postpone(ReminderTopic.meal.rawValue, hours: 3, now: now)
            await Reminders.rebuild(.meal)
        case "training.yes", "training.no":
            guard fresh else { return }
            ReminderMemory.close(.training, now: now)
            await Reminders.rebuild(.training)
        case "training.go":
            guard fresh, let slot, slot > now else { return }
            ReminderMemory.setLater(ReminderTopic.training.rawValue, slot)
            await Reminders.rebuild(.training)
        case "morning.full", "morning.normal", "morning.low":
            ReminderMemory.resetMornings()
            guard fresh else { return }
            ReminderMemory.close(.morning, now: now)
            TrainingBook.shared.choose(action == "morning.full" ? .full : action == "morning.low" ? .low : .normal)
            if let container { ExerciseLog.clearEmpty(in: container.mainContext) }
            WatchLink.shared.push()
            // Pitanje se vratilo: naredna jutra se zakazuju i ako se aplikacija danas ne otvori.
            await Reminders.rebuild(.morning)
        case "evening.good", "evening.hard":
            ReminderMemory.setHard(action == "evening.hard", on: day)
            // Sutrašnje pitanje zna kakvo je bilo veče.
            await Reminders.rebuild(.morning)
        default:
            break
        }
    }
}

/// Prima odgovor sa obaveštenja.
final class NotificationReceiver: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationReceiver()

    @MainActor
    func start(container: ModelContainer) {
        ReminderAnswers.container = container
        UNUserNotificationCenter.current().delegate = self
        ReminderAnswers.register()
    }

    /// Bez `async`: ta verzija sistemu javi da je gotova van glavne niti, a on to traži na glavnoj.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let source = ReminderAnswers.Source(link: info["link"] as? String, habit: info["habit"] as? String, day: info["day"] as? Double)
        let action = response.actionIdentifier
        Task { @MainActor in
            await ReminderAnswers.handle(action, from: source)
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
