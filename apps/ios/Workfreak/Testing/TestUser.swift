#if DEBUG
import EventKit
import Foundation
import HealthKit
import SwiftData
import UserNotifications

/// Izmišljen korisnik za proveru aplikacije u simulatoru. Postoji samo u probnim verzijama.
///
/// `testlab.py` i UI testovi šalju ceo opis korisnika kroz `WF_USER`. Aplikacija tada obriše sve što zna i upiše njega,
/// sa danima računatim unazad od danas. Bez te promenljive se ništa ne menja, pa ponovo pokretanje zadržava uneto.
/// Oblik opisa: `apps/ios/TestUsers/README.md`.
struct TestUser: Decodable {
    struct Profile: Decodable {
        var weight: Double
        var target: Double
        var weeks: Int
        var height: Int
        var sex: String?
        var age: Int?
        /// `new`, `some` ili `regular`.
        var lifting: String?
        /// Težina na početku plana; bez nje je ista kao sadašnja.
        var startWeight: Double?
        /// Pre koliko dana je plan počeo.
        var started: Int?
        /// Pre koliko dana je težina upisana.
        var weighed: Int?
        /// Čuva težinu umesto da mršavi; `target` je onda ta težina.
        var maintain: Bool?
    }

    struct MealRow: Decodable {
        var days: String
        var time: String
        var name: String
        var kcal: Int
        var protein: Int
        var carbs: Int?
        var fat: Int?
    }

    struct Lift: Decodable {
        var kg: Double
        var reps: Int
        var sets: Int
        /// Koliko je kilograma dodavao svake nedelje, da istorija ima napredak.
        var gain: Double?
    }

    struct TrainingRow: Decodable {
        var days: String
        var type: String
        var lifts: [String: Lift]
    }

    struct OwnWorkout: Decodable {
        var name: String
        var list: [String]
    }

    struct HabitRow: Decodable {
        var kind: String
        var title: String?
        var limit: Int?
        var bed: String?
        var started: Int?
        /// Dani kad se desilo, i dani kad je izričito rečeno da nije.
        var yes: String?
        var no: String?
    }

    struct HealthRows: Decodable {
        struct Steps: Decodable {
            var days: String
            var count: Int
            var walk: String?
            var walkMinutes: Int?
        }

        struct Weight: Decodable {
            var days: String
            /// Najstarije i najnovije merenje; između njih ide prava linija.
            var from: Double
            var to: Double
        }

        struct Sleep: Decodable {
            var days: String
            var from: String
            var hours: Double
        }

        struct Workout: Decodable {
            var days: String
            var time: String
            var minutes: Int
            var kcal: Double
        }

        var steps: [Steps]?
        var weight: Weight?
        var sleep: [Sleep]?
        var workouts: [Workout]?
        var restingPulse: Double?
    }

    struct Event: Decodable {
        var title: String
        var from: String
        var to: String
    }

    var name: String
    var language: String?
    /// `false` ostavlja aplikaciju na prvom pokretanju.
    var onboarded: Bool?
    var profile: Profile?
    var trainingType: String?
    /// Kad ustaje, kao „07:00“, i kad trenira: `beforeWork`, `afterWork`, `morning` ili `evening`.
    var wake: String?
    var trains: String?
    var meals: [MealRow]?
    var training: [TrainingRow]?
    var ownWorkouts: [OwnWorkout]?
    var habits: [HabitRow]?
    var health: HealthRows?
    var calendar: [Event]?
    var reminders: Bool?
    /// Sa asistentom koji ima pripremljene odgovore. Bez toga asistent nije povezan.
    var assistant: Bool?

    // MARK: Pokretanje

    private static let current: TestUser? = {
        guard let text = ProcessInfo.processInfo.environment["WF_USER"], !text.isEmpty else { return nil }
        do {
            return try JSONDecoder().decode(TestUser.self, from: Data(text.utf8))
        } catch {
            fatalError("Opis probnog korisnika nije ispravan: \(error)")
        }
    }()

    /// Prvo što aplikacija uradi, pre nego što iko pročita sačuvano.
    static func prepare() {
        guard let user = current else { return }
        #if !targetEnvironment(simulator)
        fatalError("Probni korisnik briše sve podatke, pa radi samo u simulatoru.")
        #else
        wipe()
        user.writeProfile()
        #endif
    }

    /// Posle otvaranja baze.
    static func fill(_ container: ModelContainer) {
        guard let user = current else { return }
        let context = ModelContext(container)
        user.writeMeals(context)
        user.writeTraining(context)
        do { try context.save() } catch { fatalError("Probni korisnik nije upisan: \(error)") }
        user.writeHabits()
        if user.assistant == true {
            KeychainStore.saveKey("probni-kljuc", for: .anthropic)
            AssistantConsent.give(for: .anthropic)
        }
        // Health i kalendar pišu u pozadini; ko ih čita, prvo sačeka `ready`.
        outside = Task { await user.writeOutside() }
    }

    private static var outside: Task<Void, Never>?

    /// Čeka da Health i kalendar budu popunjeni. Bez probnog korisnika se vraća odmah.
    static func ready() async { await outside?.value }

    private static func wipe() {
        let files = FileManager.default
        if let base = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            for name in (try? files.contentsOfDirectory(atPath: base.path)) ?? [] {
                try? files.removeItem(at: base.appending(path: name))
            }
        }
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        UserDefaults(suiteName: DaySnapshot.group)?.removePersistentDomain(forName: DaySnapshot.group)
        KeychainStore.deleteToken()
        KeychainStore.deleteKey()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }

    // MARK: Dani i sati

    private static var today: Date { Calendar.current.startOfDay(for: .now) }

    private static func day(_ ago: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -ago, to: today) ?? today
    }

    /// „0“, „1-30“, „1-30/2“ ili „1,3,8-10“: pre koliko dana.
    static func days(_ text: String) -> [Int] {
        text.split(separator: ",").flatMap { part -> [Int] in
            let pieces = part.split(separator: "/")
            let ends = pieces[0].split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard let first = ends.first, let last = ends.last, first <= last else {
                fatalError("Dani probnog korisnika nisu ispravni: \(text)")
            }
            let step = pieces.count > 1 ? Int(pieces[1]) ?? 1 : 1
            return Array(stride(from: first, through: last, by: max(1, step)))
        }
    }

    private static func minute(_ clock: String) -> Int {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { fatalError("Vreme probnog korisnika nije ispravno: \(clock)") }
        return parts[0] * 60 + parts[1]
    }

    private static func moment(_ ago: Int, _ clock: String) -> Date {
        let minute = minute(clock)
        return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day(ago)) ?? day(ago)
    }

    /// Mala razlika od dana do dana, uvek ista za isti dan, da grafikoni ne budu ravni.
    private static func wave(_ ago: Int) -> Double { [0, 0.06, -0.04, 0.1, -0.08, 0.03, -0.02][ago % 7] }

    // MARK: Telefon

    private func writeProfile() {
        let defaults = UserDefaults.standard
        if let language { defaults.set(language, forKey: "app.language") }
        guard onboarded != false else { return }
        defaults.set(true, forKey: "onboarding.v2.done")
        defaults.set(2, forKey: "plan.formula")
        if let parts = wake?.split(separator: ":").compactMap({ Int($0) }), parts.count == 2 {
            defaults.set(DayPlan.stored(parts[0] * 60 + parts[1]), forKey: DayPlan.wakeKey)
        }
        if let trains { defaults.set(trains, forKey: DayPlan.trainingKey) }
        if let trainingType { defaults.set(trainingType, forKey: "training.type") }
        if reminders == true { defaults.set(true, forKey: "reminders.on") }
        guard let profile else { return }
        defaults.set(profile.weight, forKey: WeightSync.weightKey)
        defaults.set(Self.day(profile.weighed ?? 0).timeIntervalSince1970, forKey: WeightSync.dateKey)
        defaults.set(profile.target, forKey: "profile.target")
        defaults.set(profile.weeks, forKey: "profile.weeks")
        defaults.set(profile.height, forKey: "profile.height")
        if let sex = profile.sex { defaults.set(sex, forKey: "profile.sex") }
        if let age = profile.age {
            defaults.set(Calendar.current.component(.year, from: .now) - age, forKey: "profile.birthYear")
        }
        if let lifting = profile.lifting { defaults.set(lifting, forKey: Lifts.Level.key) }
        let begin: [Any] = [Self.day(profile.started ?? 0).timeIntervalSince1970, profile.startWeight ?? profile.weight, profile.target, profile.weeks]
        if profile.maintain == true { defaults.set(true, forKey: Plan.maintainKey) }
        for (key, value) in zip(PlanProgress.keys, begin) { defaults.set(value, forKey: key) }
        Plan.refresh()
    }

    private func writeMeals(_ context: ModelContext) {
        for row in meals ?? [] {
            for ago in Self.days(row.days) {
                let date = Self.moment(ago, row.time)
                guard date <= .now else { continue }
                let kcal = Int((Double(row.kcal) * (1 + Self.wave(ago))).rounded())
                context.insert(Meal(date: date, name: row.name, kcal: kcal, protein: row.protein, carbs: row.carbs ?? 0, fat: row.fat ?? 0, fromPhoto: false))
            }
        }
    }

    private func writeTraining(_ context: ModelContext) {
        if let ownWorkouts {
            TrainingBook.shared.save(OwnTraining(workouts: ownWorkouts.enumerated().map {
                .init(key: "own-proba\($0.offset)", name: $0.element.name, list: $0.element.list)
            }))
        }
        for row in training ?? [] {
            let list = TrainingPlan.type(row.type).list
            for ago in Self.days(row.days) {
                for (exercise, lift) in row.lifts {
                    guard let slot = list.firstIndex(of: exercise) else { fatalError("Vežbe \(exercise) nema u treningu \(row.type).") }
                    let kg = max(0, lift.kg - ((lift.gain ?? 0) * Double(ago / 7)))
                    let log = ExerciseLog(day: Self.day(ago), type: row.type, slot: slot, exercise: exercise, setsDone: 0)
                    log.write(Array(repeating: SetEntry(kg: kg, reps: lift.reps), count: lift.sets))
                    context.insert(log)
                }
            }
        }
    }

    private func writeHabits() {
        let store = HabitStore.shared
        for row in habits ?? [] {
            guard let kind = Habit.Kind(rawValue: row.kind), var habit = store.add(kind, title: row.title ?? "", limit: row.limit) else {
                fatalError("Navika probnog korisnika nije ispravna: \(row.kind)")
            }
            habit.start = Self.day(row.started ?? 28)
            if let bed = row.bed {
                let minute = Self.minute(bed)
                habit.bedMinute = minute < 12 * 60 ? minute + 1440 : minute
            }
            store.update(habit)
            for ago in row.yes.map(Self.days) ?? [] { store.setAnswer(habit.id, true, on: Self.day(ago)) }
            for ago in row.no.map(Self.days) ?? [] { store.setAnswer(habit.id, false, on: Self.day(ago)) }
        }
    }

    // MARK: Health i kalendar

    private func writeOutside() async {
        await writeCalendar(calendar ?? [])
        do { try await writeHealth(health) } catch { print("Probni Health nije upisan: \(error)") }
    }

    private func writeHealth(_ rows: HealthRows?) async throws {
        let store = HKHealthStore()
        let heart = HKQuantityType(.heartRate), burn = HKQuantityType(.activeEnergyBurned)
        let kinds: Set<HKSampleType> = [
            HKQuantityType(.stepCount), burn, HKQuantityType(.bodyMass), HKQuantityType(.restingHeartRate), heart,
            HKCategoryType(.sleepAnalysis), .workoutType(),
        ]
        // Čitanje se traži zajedno sa upisom, da se sistemski list pojavi samo jednom.
        let read = kinds.union([HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.vo2Max)])
        // Bez svojih podataka samo briše one od prethodnog korisnika, a dozvolu ne traži: to radi aplikacija kad joj dođe red.
        if rows == nil {
            guard try await store.statusForAuthorizationRequest(toShare: kinds, read: read) == .unnecessary else { return }
        }
        try await store.requestAuthorization(toShare: kinds, read: read)
        for kind in kinds { _ = try? await store.deleteObjects(of: kind, predicate: HKQuery.predicateForObjects(from: .default())) }
        guard let rows else { return }

        var samples: [HKSample] = []
        func add(_ type: HKQuantityType, _ unit: HKUnit, _ value: Double, _ start: Date, _ end: Date) {
            guard end <= .now else { return }
            samples.append(HKQuantitySample(type: type, quantity: HKQuantity(unit: unit, doubleValue: value), start: start, end: end))
        }
        let perMinute = HKUnit.count().unitDivided(by: .minute())

        for row in rows.steps ?? [] {
            for ago in Self.days(row.days) {
                let minutes = row.walk == nil ? 0 : row.walkMinutes ?? 30
                // Šetnja ide u poljima od po pet minuta, kako je aplikacija i traži; ostatak dana po satu.
                if let walk = row.walk {
                    for part in 0..<(minutes / 5) {
                        let start = Self.moment(ago, walk).addingTimeInterval(Double(part) * 300)
                        add(HKQuantityType(.stepCount), .count(), 500, start, start.addingTimeInterval(299))
                    }
                }
                let rest = max(0, Double(row.count) * (1 + Self.wave(ago)) - Double(minutes / 5) * 500)
                for hour in 8..<20 {
                    let start = Self.moment(ago, "\(hour):00")
                    add(HKQuantityType(.stepCount), .count(), (rest / 12).rounded(), start, start.addingTimeInterval(3000))
                    add(burn, .kilocalorie(), Double(row.count) / 12 * 0.045, start, start.addingTimeInterval(3000))
                }
                if let pulse = rows.restingPulse {
                    let start = Self.moment(ago, "07:00")
                    add(HKQuantityType(.restingHeartRate), perMinute, pulse + (Self.wave(ago) * 20).rounded(), start, start)
                }
            }
        }
        if let weight = rows.weight {
            let all = Self.days(weight.days)
            let first = Double(all.min() ?? 0), last = Double(all.max() ?? 0)
            for ago in all {
                let part = last > first ? (last - Double(ago)) / (last - first) : 1
                let start = Self.moment(ago, "07:10")
                add(HKQuantityType(.bodyMass), .gramUnit(with: .kilo), weight.from + (weight.to - weight.from) * part, start, start)
            }
        }
        for row in rows.sleep ?? [] {
            for ago in Self.days(row.days) {
                let start = Self.moment(ago, row.from), end = start.addingTimeInterval(row.hours * 3600)
                guard end <= .now else { continue }
                // Tri faze zaredom, kao što ih upisuje sat: bez njih pregled sna ne bi imao duboki san.
                let parts: [(HKCategoryValueSleepAnalysis, Double)] = [(.asleepCore, 0.5), (.asleepDeep, 0.2), (.asleepREM, 0.3)]
                var from = start
                for (kind, share) in parts {
                    let to = kind == .asleepREM ? end : from.addingTimeInterval(row.hours * 3600 * share)
                    samples.append(HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: kind.rawValue, start: from, end: to))
                    from = to
                }
            }
        }
        if !samples.isEmpty { try await store.save(samples) }

        for row in rows.workouts ?? [] {
            for ago in Self.days(row.days) {
                let start = Self.moment(ago, row.time), end = start.addingTimeInterval(Double(row.minutes) * 60)
                guard end <= .now else { continue }
                let setup = HKWorkoutConfiguration()
                setup.activityType = .traditionalStrengthTraining
                let builder = HKWorkoutBuilder(healthStore: store, configuration: setup, device: nil)
                try await builder.beginCollection(at: start)
                var inside: [HKSample] = [HKQuantitySample(type: burn, quantity: HKQuantity(unit: .kilocalorie(), doubleValue: row.kcal), start: start, end: end)]
                for minute in 0..<row.minutes {
                    let at = start.addingTimeInterval(Double(minute) * 60)
                    inside.append(HKQuantitySample(type: heart, quantity: HKQuantity(unit: perMinute, doubleValue: 105 + Double(minute % 6) * 8), start: at, end: at))
                }
                try await builder.addSamples(inside)
                try await builder.endCollection(at: end)
                try await builder.finishWorkout()
            }
        }
    }

    private func writeCalendar(_ rows: [Event]) async {
        let store = EKEventStore()
        if rows.isEmpty, EKEventStore.authorizationStatus(for: .event) != .fullAccess { return }
        guard (try? await store.requestFullAccessToEvents()) == true else { return }
        let title = "Workfreak proba"
        for old in store.calendars(for: .event) where old.title == title { try? store.removeCalendar(old, commit: true) }
        guard !rows.isEmpty else { return }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = title
        calendar.source = store.defaultCalendarForNewEvents?.source ?? store.sources.first { $0.sourceType == .local }
        do {
            try store.saveCalendar(calendar, commit: true)
            for row in rows {
                let event = EKEvent(eventStore: store)
                event.calendar = calendar
                event.title = row.title
                event.startDate = Self.moment(0, row.from)
                event.endDate = Self.moment(0, row.to)
                try store.save(event, span: .thisEvent, commit: true)
            }
        } catch {
            print("Probni kalendar nije upisan: \(error)")
        }
    }
}
#endif
