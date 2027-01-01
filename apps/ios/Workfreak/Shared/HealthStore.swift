import Foundation
import HealthKit
import Observation

/// Trening iz Apple Health-a: kada je počeo i koliko je trajao. Asistent po tome zna da li je danas treniran.
struct WorkoutToday: Equatable {
    let start: Date
    let minutes: Int
    /// Aktivne kalorije tog treninga, ako ih je izvor upisao.
    var energy: Double?
}

/// Jedna noć: kada je san počeo i završio. Noć pripada danu u kome si se probudio.
struct Night: Equatable {
    let start: Date
    let end: Date
    /// Sati dubokog sna; `nil` kad izvor ne razlikuje faze.
    let deep: Double?
    /// Izmerio ju je sat, a ne telefon.
    let fromWatch: Bool
}

/// Šetnja od bar 20 minuta, prepoznata po koracima.
struct Walk: Equatable {
    let start: Date
    let minutes: Int
    let steps: Int
}

/// Puls u nekom razdoblju: najniži i najviši sa minutom kad su izmereni, i prosek celog razdoblja.
struct PulseRange: Equatable {
    let low: Double
    let lowAt: Date
    let average: Double
    let high: Double
    let highAt: Date

    /// Od minuta sa bar jednim merenjem. Kad se isti broj ponovi, važi prvi put.
    static func make(average: Double, minutes: [(start: Date, low: Double, high: Double)]) -> PulseRange? {
        let sorted = minutes.sorted { $0.start < $1.start }
        guard var low = sorted.first, var high = sorted.first else { return nil }
        for minute in sorted {
            if minute.low < low.low { low = minute }
            if minute.high > high.high { high = minute }
        }
        return PulseRange(low: low.low, lowAt: low.start, average: average, high: high.high, highAt: high.start)
    }
}

/// Završen trening snage iz Apple Health-a, onako kako ga je sat upisao.
struct GymSession: Identifiable, Equatable {
    let id: UUID
    let start: Date
    let end: Date
    /// Trajanje bez pauziranih delova.
    let minutes: Int
    let energy: Double?
    let pulse: PulseRange?
    /// Prosek po minutima, za grafikon.
    let line: [DayValue]
}

/// Vrednost jednog dana. `nil` znači da za taj dan nema podatka u Health-u.
struct DayValue: Identifiable, Equatable {
    let date: Date
    let value: Double?
    var id: Date { date }
}

/// Brojevi koji se vide na ekranu Danas.
enum Metric: String, CaseIterable, Identifiable {
    case steps
    case burn
    case weight
    case restingHR
    case sleep
    case walk

    var id: String { rawValue }
}

/// Čita podatke iz Apple Health-a: današnje vrednosti i sedam dana unazad.
/// Ništa ne upisuje u Health i ništa ne šalje van telefona.
@Observable
final class HealthStore {
    enum Status: Equatable {
        case idle
        /// Korisnik nije dozvolio čitanje ni pitan, jer je taj korak preskočio.
        case notAsked
        case unavailable
        case loading
        case loaded
        case failed(String)
    }

    var status: Status = .idle
    /// Sedam dana za svaki broj, od najstarijeg do današnjeg.
    var series: [Metric: [DayValue]] = [:]
    /// Isto, `span` dana unazad: iz ovoga se pravi pregled nedelje.
    var history: [Metric: [DayValue]] = [:]
    /// Koliko dana se čita: nedelja o kojoj se govori, ona pre nje i dani tekuće do srede.
    static let span = 17
    /// Dani sa bar jednim treningom u poslednjih `span` dana.
    var workoutDays: Set<Date> = []
    var workoutEnergyToday: Double?
    /// Današnji treninzi, od najranijeg.
    var workoutsToday: [WorkoutToday] = []
    /// Treninzi dana ishrane koji traje. Posle ponoći su tu i sinoćni, jer se taj dan okreće tek u 04:00; po njima crta linija dana.
    var workoutsDay: [WorkoutToday] = []
    /// U Health-u postoji bar jedan trening koji aplikacija vidi. Bez toga prazan dan može da znači i da čitanje nije dozvoljeno.
    var workoutsReadable = false
    var weightLatest: Double?
    /// Kada je to merenje upisano; po njemu se odlučuje da li važi ono ili unos u aplikaciji.
    var weightLatestDate: Date?
    var hrvLatest: Double?
    var vo2MaxLatest: Double?
    /// Puls od ponoći do sada, i na treningu i u snu.
    var pulseToday: PulseRange?
    /// Težina po danu, osam nedelja unazad, za napredak na treningu.
    var weightHistory: [DayValue] = []
    /// Završeni treninzi snage za dane koji se vide na stranici Trening, od najranijeg.
    var gymSessions: [GymSession] = []
    /// Noći poslednjih `span` dana, po danu buđenja.
    var nights: [Date: Night] = [:]
    /// Šetnje poslednjih `span` dana, po danu.
    var walks: [Date: [Walk]] = [:]
    /// Duži niz po danu, za preglede od četiri i trinaest nedelja. Čita se tek kad se kartica otvori.
    var long: [Metric: [DayValue]] = [:]
    /// Puls po danu za dane koje je korisnik otvorio u pregledu.
    var dayPulse: [Date: PulseRange] = [:]
    @ObservationIgnored private var longRead: [Metric: (day: Date, count: Int)] = [:]

    private let store = HKHealthStore()
    private let calendar = Calendar.current

    private var readTypes: Set<HKObjectType> {
        [
            HKQuantityType(.stepCount),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.bodyMass),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRate),
            HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.vo2Max),
            HKCategoryType(.sleepAnalysis),
            HKObjectType.workoutType(),
        ]
    }

    /// Današnja vrednost: poslednji dan u nizu.
    func today(_ metric: Metric) -> Double? {
        series[metric]?.last?.value
    }

    /// Poslednja poznata vrednost u sedam dana, sa danom kome pripada. Puls u mirovanju Apple Watch izračuna tek tokom dana,
    /// pa ujutru važi jučerašnji.
    func recent(_ metric: Metric) -> DayValue? {
        series[metric]?.last { $0.value != nil }
    }

    func week(_ metric: Metric) -> [DayValue] {
        series[metric] ?? []
    }

    private static let askedKey = "health.asked"

    /// Sistemski upit se otvara samo kad korisnik dodirne dugme (`ask`). Ko je već jednom odgovorio, dobija ga sam
    /// samo ako nova verzija čita još nešto.
    @MainActor
    func load(ask: Bool = false) async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = .unavailable
            return
        }
        status = .loading
        #if DEBUG
        await TestUser.ready()
        #endif
        let defaults = UserDefaults.standard
        if !ask, !defaults.bool(forKey: Self.askedKey) {
            // Ko je na starijoj verziji već odgovorio, ovde se prepozna po tome što upit više nije potreban.
            guard (try? await store.statusForAuthorizationRequest(toShare: [], read: readTypes)) == .unnecessary else {
                // Bez Health-a se broji samo ono što je upisano u aplikaciji, pa vidžet sme i da smanji broj.
                HabitStore.shared.adopt(workouts: nil)
                status = .notAsked
                return
            }
        }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            defaults.set(true, forKey: Self.askedKey)
        } catch {
            status = .failed(error.localizedDescription)
            return
        }

        let perMinute = HKUnit.count().unitDivided(by: .minute())
        var next: [Metric: [DayValue]] = [:]
        next[.steps] = await quietly { try await self.dailySeries(.stepCount, unit: .count(), options: .cumulativeSum) } ?? []
        next[.burn] = await quietly { try await self.dailySeries(.activeEnergyBurned, unit: .kilocalorie(), options: .cumulativeSum) } ?? []
        next[.weight] = await quietly { try await self.dailySeries(.bodyMass, unit: .gramUnit(with: .kilo), options: .discreteAverage) } ?? []
        next[.restingHR] = await quietly { try await self.dailySeries(.restingHeartRate, unit: perMinute, options: .discreteAverage) } ?? []
        let slept = await quietly { try await self.sleepData(self.recentDays()) }
        next[.sleep] = slept?.values ?? []
        let walked = await quietly { try await self.walkData(self.recentDays()) }
        next[.walk] = walked?.values ?? []

        let workout = await quietly { try await self.workoutEnergyTodayValue() }
        let workouts = await quietly { try await self.workoutsTodayValue() }
        let readable = await quietly { try await self.hasAnyWorkout() }
        let weight = await quietly { try await self.latestSample(.bodyMass, unit: .gramUnit(with: .kilo)) }
        let hrv = await quietly { try await self.latest(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli)) }
        let weights = await quietly { try await self.dailySeries(.bodyMass, unit: .gramUnit(with: .kilo), options: .discreteAverage, days: 7 * TrainingProgress.weekCount) }
        let midnight = calendar.startOfDay(for: .now)
        let pulse = await quietly { try await self.pulse(from: midnight, to: .now)?.range }
        let vo2 = await quietly { try await self.latest(.vo2Max, unit: HKUnit(from: "ml/kg*min")) }

        // Četiri nedelje za navike; ostatak aplikacije gleda dve.
        let trained = await quietly { try await self.workoutDaysValue(28) }
        HabitStore.shared.bedtimes = await quietly { try await self.bedtimesValue() } ?? [:]

        history = next
        series = next.mapValues { Array($0.suffix(7)) }
        nights = slept?.nights ?? [:]
        walks = walked?.walks ?? [:]
        // Duži nizovi se čitaju ponovo kad zatrebaju, da novo merenje ne ostane van njih.
        longRead = [:]
        let twoWeeks = recentDays().first ?? .distantPast
        workoutDays = (trained ?? []).filter { $0 >= twoWeeks }
        workoutEnergyToday = workout ?? nil
        let lineDay = FoodDay.range(FoodDay.start(of: .now))
        workoutsToday = (workouts ?? []).filter { $0.start >= midnight }
        workoutsDay = (workouts ?? []).filter { lineDay.contains($0.start) }
        workoutsReadable = readable ?? false
        weightLatest = (weight ?? nil)?.value
        weightLatestDate = (weight ?? nil)?.date
        hrvLatest = hrv ?? nil
        vo2MaxLatest = vo2 ?? nil
        pulseToday = pulse ?? nil
        weightHistory = weights ?? []
        await loadSessions()
        watchWorkouts()
        HabitStore.shared.adopt(workouts: readable == true ? trained : nil)
        await loadWalks()
        status = .loaded
    }

    // MARK: Puls i završeni treninzi

    @ObservationIgnored private var workoutObserver: HKObserverQuery?
    /// Puls treninga koji su odavno gotovi; ne menja se, pa se ne čita ponovo.
    @ObservationIgnored private var knownPulse: [UUID: (range: PulseRange, line: [DayValue])] = [:]

    /// Trening sa sata stigne na telefon koji minut posle kraja. Dok je aplikacija otvorena, kartica se pojavi sama.
    private func watchWorkouts() {
        guard workoutObserver == nil else { return }
        let query = HKObserverQuery(sampleType: .workoutType(), predicate: nil) { [weak self] _, done, error in
            done()
            guard error == nil else { return }
            Task { await self?.loadSessions() }
        }
        workoutObserver = query
        store.execute(query)
    }

    @MainActor
    private func loadSessions() async {
        guard let found = await quietly({ try await self.gymSessionsValue() }) else { return }
        if found != gymSessions { gymSessions = found }
    }

    @MainActor
    private func gymSessionsValue() async throws -> [GymSession] {
        guard let from = PastDays.days(to: calendar.startOfDay(for: .now)).first else { return [] }
        let kinds: Set<HKWorkoutActivityType> = [.traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining, .crossTraining]
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate)])
        var result: [GymSession] = []
        for workout in try await descriptor.result(for: store) where kinds.contains(workout.workoutActivityType) {
            var measured = knownPulse[workout.uuid]
            if measured == nil {
                measured = await quietly { try await self.pulse(from: workout.startDate, to: workout.endDate) } ?? nil
                // Merenja umeju da stignu posle samog treninga, pa se pamti tek kad prođe sat vremena.
                if let measured, workout.endDate.timeIntervalSinceNow < -3600 { knownPulse[workout.uuid] = measured }
            }
            result.append(GymSession(
                id: workout.uuid, start: workout.startDate, end: workout.endDate,
                minutes: Int((workout.duration / 60).rounded()),
                energy: workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()),
                pulse: measured?.range, line: measured?.line ?? []
            ))
        }
        return result
    }

    /// Prosek računa Health. Najniži i najviši se traže po minutima, jer Health uz njih ne daje vreme.
    private func pulse(from: Date, to: Date) async throws -> (range: PulseRange, line: [DayValue])? {
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        let samples = HKSamplePredicate.quantitySample(
            type: HKQuantityType(.heartRate),
            predicate: HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
        )
        let whole = try await HKStatisticsQueryDescriptor(predicate: samples, options: .discreteAverage).result(for: store)
        guard let average = whole?.averageQuantity()?.doubleValue(for: perMinute) else { return nil }
        let found = try await HKStatisticsCollectionQueryDescriptor(
            predicate: samples,
            options: [.discreteMin, .discreteMax, .discreteAverage],
            anchorDate: from,
            intervalComponents: DateComponents(minute: 1)
        ).result(for: store).statistics()
        let minutes = found.compactMap { item -> (start: Date, low: Double, high: Double)? in
            guard let low = item.minimumQuantity(), let high = item.maximumQuantity() else { return nil }
            return (item.startDate, low.doubleValue(for: perMinute), high.doubleValue(for: perMinute))
        }
        guard let range = PulseRange.make(average: average, minutes: minutes) else { return nil }
        let line = found.compactMap { item in
            item.averageQuantity().map { DayValue(date: item.startDate, value: $0.doubleValue(for: perMinute)) }
        }
        return (range, line)
    }

    /// Dani pre jučerašnjeg, pročitani jednom dnevno. Juče se čita svaki put, jer šetnja sa sata može da stigne kasnije.
    @ObservationIgnored private var pastWalks: (today: Date, days: Set<Date>)?

    /// Šetnje se čitaju samo kad je korisnik šetnju izabrao kao naviku.
    @MainActor
    func loadWalks() async {
        guard HabitStore.shared.habits.contains(where: { $0.kind == .walk }), HKHealthStore.isHealthDataAvailable() else { return }
        let today = calendar.startOfDay(for: .now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        if let past = pastWalks, past.today == today {
            let now = await quietly { try await self.walkDaysValue(from: yesterday) }
            guard let now else { return }
            HabitStore.shared.adopt(walks: past.days.union(now.days))
            return
        }
        guard let from = calendar.date(byAdding: .day, value: -27, to: today),
              let found = await quietly({ try await self.walkDaysValue(from: from) }) else { return }
        // Bez ijednog koraka za četiri nedelje: čitanje verovatno nije dozvoljeno.
        guard found.seen else { return HabitStore.shared.adopt(walks: nil) }
        pastWalks = (today, found.days.filter { $0 < yesterday })
        HabitStore.shared.adopt(walks: found.days)
    }

    private func walkDaysValue(from: Date) async throws -> (days: Set<Date>, seen: Bool) {
        let steps = try await stepsByFive(from: from)
        return (Set(Self.walks(steps).map { calendar.startOfDay(for: $0.start) }), !steps.isEmpty)
    }

    /// Koraci u poljima od po pet minuta, samo ona u kojima ih ima.
    private func stepsByFive(from: Date) async throws -> [(start: Date, steps: Double)] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: predicate),
            options: .cumulativeSum,
            anchorDate: from,
            intervalComponents: DateComponents(minute: 5)
        )
        return try await descriptor.result(for: store).statistics().compactMap { item in
            item.sumQuantity().map { (start: item.startDate, steps: $0.doubleValue(for: .count())) }
        }
    }

    /// Šetnje od bar 20 minuta, sa početkom i trajanjem, iz koraka po pet minuta. Šetnja je najmanje četiri takva polja zaredom sa po 200 koraka
    /// i 1.500 ukupno. Toliko ima i spora šetnja, a kretanje po stanu nema.
    static func walks(_ steps: [(start: Date, steps: Double)]) -> [Walk] {
        var result: [Walk] = []
        var begin: Date?, last = Date.distantPast, count = 0, total = 0.0
        func close() {
            if let begin, count >= 4, total >= 1500 { result.append(Walk(start: begin, minutes: count * 5, steps: Int(total.rounded()))) }
            begin = nil
            count = 0
            total = 0
        }
        for item in steps.sorted(by: { $0.start < $1.start }) {
            guard item.steps >= 200 else { close(); continue }
            if begin == nil || item.start.timeIntervalSince(last) > 301 {
                close()
                begin = item.start
            }
            last = item.start
            count += 1
            total += item.steps
        }
        close()
        return result
    }

    /// Večeri u poslednje četiri nedelje i kada je korisnik tada zaspao. Leganje posle ponoći pripada prethodnoj večeri.
    private func bedtimesValue() async throws -> [Date: Date] {
        let today = calendar.startOfDay(for: .now)
        guard let from = calendar.date(byAdding: .day, value: -29, to: today) else { return [:] }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        var result: [Date: Date] = [:]
        for sample in try await descriptor.result(for: store) where asleep.contains(sample.value) {
            // Od 20:00 do 05:00; dnevno dremanje se ne računa kao leganje.
            let hour = calendar.component(.hour, from: sample.startDate)
            guard hour >= 20 || hour < 5 else { continue }
            let day = calendar.startOfDay(for: sample.startDate)
            let evening = hour < 5 ? calendar.date(byAdding: .day, value: -1, to: day) ?? day : day
            if result[evening] == nil { result[evening] = sample.startDate }
        }
        return result
    }

    private func workoutDaysValue(_ count: Int = HealthStore.span) async throws -> Set<Date> {
        guard let from = calendar.date(byAdding: .day, value: 1 - count, to: calendar.startOfDay(for: .now)) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate)])
        return Set(try await descriptor.result(for: store).map { calendar.startOfDay(for: $0.startDate) })
    }

    /// Stanje treninga za podsetnik, pročitano u pozadini. `nil` znači da se ne zna (telefon je zaključan ili čitanje nije dozvoljeno).
    func trainingState() async -> (days: Set<Date>, readable: Bool)? {
        guard HKHealthStore.isHealthDataAvailable(),
              let days = await quietly({ try await self.workoutDaysValue() }),
              let readable = await quietly({ try await self.hasAnyWorkout() })
        else { return nil }
        return (days, readable)
    }

    /// Jedan upit koji ne uspe ne sme da obori ostale, pa greška postaje „nema podatka".
    private func quietly<T>(_ work: () async throws -> T) async -> T? {
        do {
            return try await work()
        } catch {
            return nil
        }
    }

    private func recentDays(_ count: Int = HealthStore.span) -> [Date] {
        let today = calendar.startOfDay(for: .now)
        return (0..<count).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }

    /// Dnevne vrednosti za sedam dana. Zbir za korake i potrošnju, prosek za težinu i puls.
    private func dailySeries(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        options: HKStatisticsOptions,
        days count: Int = HealthStore.span
    ) async throws -> [DayValue] {
        let days = recentDays(count)
        guard let start = days.first, let last = days.last,
              let end = calendar.date(byAdding: .day, value: 1, to: last) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: predicate),
            options: options,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )
        let collection = try await descriptor.result(for: store)
        let useSum = options.contains(.cumulativeSum)
        var byDay: [Date: Double] = [:]
        for statistics in collection.statistics() {
            let quantity = useSum ? statistics.sumQuantity() : statistics.averageQuantity()
            if let quantity {
                byDay[calendar.startOfDay(for: statistics.startDate)] = quantity.doubleValue(for: unit)
            }
        }
        return days.map { DayValue(date: $0, value: byDay[$0]) }
    }

    /// Poslednje upisano merenje, bez obzira na dan.
    private func latest(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async throws -> Double? {
        try await latestSample(identifier, unit: unit)?.value
    }

    /// Poslednje upisano merenje sa trenutkom kada je izmereno.
    private func latestSample(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async throws -> (value: Double, date: Date)? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        guard let sample = try await descriptor.result(for: store).first else { return nil }
        return (sample.quantity.doubleValue(for: unit), sample.endDate)
    }

    /// Sati sna po noći, i za svaku noć kada je počela i završila. Noć pripada danu u kome si se probudio:
    /// računa se od 18:00 prethodnog dana do 18:00 tog dana.
    /// Preklapanja telefona i sata se spajaju, da se isti san ne računa dva puta.
    private func sleepData(_ days: [Date]) async throws -> (values: [DayValue], nights: [Date: Night]) {
        guard let first = days.first,
              let windowStart = calendar.date(byAdding: .hour, value: -6, to: first) else { return ([], [:]) }
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: .now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let samples = try await descriptor.result(for: store)
        let asleepValues = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let asleep = samples.filter { asleepValues.contains($0.value) }
        // Izvor koji upisuje samo „spava“ ne razlikuje faze, pa dubok san tada nije nula nego nepoznat.
        let staged: Set<Int> = [HKCategoryValueSleepAnalysis.asleepCore.rawValue, HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepREM.rawValue]

        var nights: [Date: Night] = [:]
        let values = days.map { day -> DayValue in
            guard let from = calendar.date(byAdding: .hour, value: -6, to: day),
                  let to = calendar.date(byAdding: .hour, value: 18, to: day) else {
                return DayValue(date: day, value: nil)
            }
            let night = asleep.filter { $0.startDate >= from && $0.startDate < to }
            let hours = mergedDuration(night.map { DateInterval(start: $0.startDate, end: $0.endDate) }) / 3600
            guard hours > 0, let main = mainSleep(night.map { DateInterval(start: $0.startDate, end: $0.endDate) }) else {
                return DayValue(date: day, value: nil)
            }
            let start = main.start, end = main.end
            let deep = night.filter { $0.value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue }
            nights[day] = Night(
                start: start, end: end,
                deep: night.contains { staged.contains($0.value) } ? mergedDuration(deep.map { DateInterval(start: $0.startDate, end: $0.endDate) }) / 3600 : nil,
                fromWatch: night.contains { $0.sourceRevision.productType?.hasPrefix("Watch") == true }
            )
            return DayValue(date: day, value: hours)
        }
        return (values, nights)
    }

    /// Glavni san noći: najduži niz spavanja bez prekida dužeg od sat i po. Dremka tog dana zato ne pomera ni leganje ni buđenje.
    private func mainSleep(_ intervals: [DateInterval]) -> DateInterval? {
        var blocks: [[DateInterval]] = []
        var end = Date.distantPast
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            if blocks.isEmpty || interval.start.timeIntervalSince(end) > 90 * 60 {
                blocks.append([interval])
            } else {
                blocks[blocks.count - 1].append(interval)
            }
            end = max(end, interval.end)
        }
        guard let best = blocks.max(by: { mergedDuration($0) < mergedDuration($1) }),
              let start = best.map(\.start).min(), let finish = best.map(\.end).max() else { return nil }
        return DateInterval(start: start, end: finish)
    }

    private func mergedDuration(_ intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var current: DateInterval?
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            if let open = current, interval.start <= open.end {
                current = DateInterval(start: open.start, end: max(open.end, interval.end))
            } else {
                if let open = current { total += open.duration }
                current = interval
            }
        }
        if let open = current { total += open.duration }
        return total
    }

    /// Minuti šetnje po danu, istim pravilom kao navika „Šetnja“, i same šetnje. Dan bez šetnje je 0, a dan bez ijednog koraka se ne zna.
    private func walkData(_ days: [Date]) async throws -> (values: [DayValue], walks: [Date: [Walk]]) {
        guard let from = days.first else { return ([], [:]) }
        let steps = try await stepsByFive(from: from)
        var byDay = Dictionary(steps.map { (calendar.startOfDay(for: $0.start), 0.0) }, uniquingKeysWith: { first, _ in first })
        var found: [Date: [Walk]] = [:]
        for walk in Self.walks(steps) {
            let day = calendar.startOfDay(for: walk.start)
            byDay[day, default: 0] += Double(walk.minutes)
            found[day, default: []].append(walk)
        }
        return (days.map { DayValue(date: $0, value: byDay[$0]) }, found)
    }

    // MARK: Duži nizovi i puls jednog dana

    /// Čita `count` dana unazad za jedan broj. Jednom dnevno, osim ako se traži duži niz nego što je već pročitan.
    @MainActor
    func loadLong(_ metric: Metric, days count: Int) async {
        guard status == .loaded else { return }
        let today = calendar.startOfDay(for: .now)
        if let have = longRead[metric], have.day == today, have.count >= count { return }
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        let found: [DayValue]?
        switch metric {
        case .steps: found = await quietly { try await self.dailySeries(.stepCount, unit: .count(), options: .cumulativeSum, days: count) }
        case .burn: found = await quietly { try await self.dailySeries(.activeEnergyBurned, unit: .kilocalorie(), options: .cumulativeSum, days: count) }
        case .weight: found = await quietly { try await self.dailySeries(.bodyMass, unit: .gramUnit(with: .kilo), options: .discreteAverage, days: count) }
        case .restingHR: found = await quietly { try await self.dailySeries(.restingHeartRate, unit: perMinute, options: .discreteAverage, days: count) }
        case .sleep: found = await quietly { try await self.sleepData(self.recentDays(count)).values }
        case .walk: found = await quietly { try await self.walkData(self.recentDays(count)).values }
        }
        guard let found else { return }
        long[metric] = found
        longRead[metric] = (today, count)
    }

    /// Najniži, prosečan i najviši puls jednog prošlog dana. Čita se kad korisnik taj dan izabere u pregledu.
    @MainActor
    func loadPulse(on day: Date) async {
        guard status == .loaded, dayPulse[day] == nil, let end = calendar.date(byAdding: .day, value: 1, to: day) else { return }
        if let found = await quietly({ try await self.pulse(from: day, to: min(end, .now))?.range }) ?? nil {
            dayPulse[day] = found
        }
    }

    /// Podaci su već pročitani. Važi i dok se čitaju ponovo, da osvežavanje ne izgleda kao da se ništa ne zna.
    var hasData: Bool { status == .loaded || (status == .loading && !history.isEmpty) }

    /// Pre koliko dana je stigao poslednji podatak, po bilo kom broju: 0 je danas. `nil` znači da u poslednjih `span` dana nema ničega.
    var freshness: Int? {
        history.values.compactMap { days -> Int? in
            guard let index = days.lastIndex(where: { $0.value != nil }) else { return nil }
            return days.count - 1 - index
        }.min()
    }

    /// Početak i trajanje treninga od ponoći, a do 04:00 i od početka dana ishrane koji još traje.
    private func workoutsTodayValue() async throws -> [WorkoutToday] {
        let start = min(calendar.startOfDay(for: .now), FoodDay.range(FoodDay.start(of: .now)).lowerBound)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let workouts = try await descriptor.result(for: store)
        let energy = HKQuantityType(.activeEnergyBurned)
        return workouts.map {
            WorkoutToday(
                start: $0.startDate, minutes: Int(($0.duration / 60).rounded()),
                energy: $0.statistics(for: energy)?.sumQuantity()?.doubleValue(for: .kilocalorie())
            )
        }
    }

    private func hasAnyWorkout() async throws -> Bool {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout()],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1
        )
        return try await !descriptor.result(for: store).isEmpty
    }

    /// Aktivne kalorije iz današnjih treninga. Ostatak dnevne potrošnje vodi se kao kretanje.
    private func workoutEnergyTodayValue() async throws -> Double? {
        let start = calendar.startOfDay(for: .now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let workouts = try await descriptor.result(for: store)
        guard !workouts.isEmpty else { return nil }
        let energyType = HKQuantityType(.activeEnergyBurned)
        return workouts.reduce(0.0) { total, workout in
            total + (workout.statistics(for: energyType)?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0)
        }
    }
}
