import Foundation
import HealthKit
import Observation
import WatchKit

/// Trening na satu: vreme, puls i aktivne kalorije iz sesije treninga, koja se na kraju upisuje u Apple Health.
/// Ako dozvole nema ili sesija ne krene, radi samo štoperica, a serije i pauze rade kao i inače.
@Observable
@MainActor
final class WorkoutManager: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    private(set) var active = false
    private(set) var paused = false
    /// Poslednji izmeren puls, otkucaja u minuti.
    private(set) var heartRate: Double?
    /// Aktivne kalorije od početka treninga.
    private(set) var energy: Double = 0
    /// Prosečan puls od početka treninga.
    private(set) var averageHeart: Double?
    /// Najniži i najviši puls od početka treninga.
    private(set) var lowHeart: Double?
    private(set) var highHeart: Double?
    /// Upis završenog treninga u Apple Health.
    enum Finish { case none, saving, failed }
    private(set) var finish: Finish = .none
    /// Sesija sa Apple Health-om nije krenula ili je prekinuta; puls i kalorije se tada ne mere.
    private(set) var withoutHealth = false

    /// Pauza između serija: kada se završava i koliko ukupno traje.
    private(set) var restUntil: Date?
    private(set) var restTotal: TimeInterval = 0
    /// Toliko pre kraja pauze ruka oseti najavu.
    private static let warning: TimeInterval = 10

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    /// Koji je trening po redu, da se prepozna onaj koji je završen dok je još počinjao.
    private var run = 0
    private var accumulated: TimeInterval = 0
    private var resumedAt: Date?
    private var restTask: Task<Void, Never>?

    // MARK: Vreme

    /// Proteklo vreme treninga, bez pauziranih delova.
    func elapsed(at date: Date) -> TimeInterval {
        accumulated + (resumedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    // MARK: Početak i kraj

    func start() async {
        guard !active else { return }
        active = true
        run += 1
        paused = false
        heartRate = nil
        averageHeart = nil
        lowHeart = nil
        highHeart = nil
        energy = 0
        accumulated = 0
        resumedAt = .now
        withoutHealth = false
        let current = run
        let started = await startSession(current)
        if current == run { withoutHealth = !started }
    }

    private func startSession(_ current: Int) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
        ]
        do {
            try await store.requestAuthorization(toShare: share, read: read)
            guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return false }
            guard active, current == run else { return false }
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .traditionalStrengthTraining
            configuration.locationType = .indoor
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
            session.delegate = self
            builder.delegate = self
            let begin = Date.now
            session.startActivity(with: begin)
            do {
                try await builder.beginCollection(at: begin)
            } catch {
                session.end()
                throw error
            }
            // Završen je dok je sesija kretala: bez ovoga bi ostala da radi, a niko je više ne bi zaustavio.
            guard active, current == run else {
                session.end()
                builder.discardWorkout()
                return false
            }
            self.session = session
            self.builder = builder
            return true
        } catch {
            return false
        }
    }

    func togglePause() {
        guard active else { return }
        if paused {
            paused = false
            resumedAt = .now
            session?.resume()
        } else {
            paused = true
            accumulated = elapsed(at: .now)
            resumedAt = nil
            session?.pause()
        }
    }

    /// Ima šta da se upiše u Apple Health.
    var canSave: Bool { builder != nil }

    /// Završava trening i upisuje ga u Apple Health. Ako upis ne uspe, ekran ostaje otvoren i kaže to.
    func end() async {
        guard active, finish == .none else { return }
        skipRest()
        guard let builder else { return close() }
        accumulated = elapsed(at: .now)
        resumedAt = nil
        finish = .saving
        let current = run
        // Upis ume i da ne odgovori, a trening mora da može da se zatvori.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard let self, self.run == current, self.finish == .saving else { return }
            self.finish = .failed
        }
        let stop = Date.now
        session?.end()
        do {
            try await builder.endCollection(at: stop)
            _ = try await builder.finishWorkout()
            if active, run == current { close() }
        } catch {
            if active, run == current { finish = .failed }
        }
    }

    /// Završava trening bez upisa u Apple Health. Serije ostaju upisane.
    func discard() {
        guard active else { return }
        session?.end()
        builder?.discardWorkout()
        close()
    }

    /// Zatvara trening na satu.
    func close() {
        skipRest()
        session = nil
        builder = nil
        accumulated = 0
        resumedAt = nil
        paused = false
        finish = .none
        active = false
    }

    // MARK: Pauza između serija

    func startRest(seconds: TimeInterval) {
        restTotal = seconds
        count(to: Date.now.addingTimeInterval(seconds))
    }

    func extendRest(by seconds: TimeInterval) {
        guard let restUntil else { return }
        restTotal += seconds
        count(to: restUntil.addingTimeInterval(seconds))
    }

    private func count(to end: Date) {
        restTask?.cancel()
        restUntil = end
        restTask = Task { [weak self] in
            let left = end.timeIntervalSinceNow
            if left > Self.warning {
                try? await Task.sleep(for: .seconds(left - Self.warning))
                guard !Task.isCancelled else { return }
                WKInterfaceDevice.current().play(.directionUp)
            }
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            // Kraj pauze se oseti na ruci.
            WKInterfaceDevice.current().play(.notification)
            self?.restUntil = nil
        }
    }

    func skipRest() {
        restTask?.cancel()
        restTask = nil
        restUntil = nil
    }

    // MARK: Podaci iz sesije

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heartType = HKQuantityType(.heartRate)
        let energyType = HKQuantityType(.activeEnergyBurned)
        var heart: Double?
        var average: Double?
        var low: Double?
        var high: Double?
        var burned: Double?
        if collectedTypes.contains(heartType) {
            let unit = HKUnit.count().unitDivided(by: .minute())
            let statistics = workoutBuilder.statistics(for: heartType)
            heart = statistics?.mostRecentQuantity()?.doubleValue(for: unit)
            average = statistics?.averageQuantity()?.doubleValue(for: unit)
            low = statistics?.minimumQuantity()?.doubleValue(for: unit)
            high = statistics?.maximumQuantity()?.doubleValue(for: unit)
        }
        if collectedTypes.contains(energyType) {
            burned = workoutBuilder.statistics(for: energyType)?.sumQuantity()?.doubleValue(for: .kilocalorie())
        }
        Task { @MainActor in
            if let heart { self.heartRate = heart }
            if let average { self.averageHeart = average }
            if let low { self.lowHeart = low }
            if let high { self.highHeart = high }
            if let burned { self.energy = burned }
        }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            // Sesija je pala, na primer jer je pokrenut Apple Trening: štoperica i serije nastavljaju bez merenja,
            // a ono što je dotle izmereno upisuje se na kraju.
            guard workoutSession === self.session else { return }
            self.session = nil
            self.heartRate = nil
            self.withoutHealth = true
        }
    }
}
