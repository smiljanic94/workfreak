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
    /// Sesija sa Apple Health-om nije krenula; puls i kalorije se tada ne mere.
    private(set) var withoutHealth = false

    /// Pauza između serija: kada se završava i koliko ukupno traje.
    private(set) var restUntil: Date?
    private(set) var restTotal: TimeInterval = 0
    /// Šta je urađeno u seriji pre pauze, na primer „100 kg × 5".
    private(set) var restNote = ""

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

    /// Završava trening i upisuje ga u Apple Health.
    func end() async {
        guard active else { return }
        skipRest()
        accumulated = elapsed(at: .now)
        resumedAt = nil
        active = false
        paused = false
        let session = self.session
        let builder = self.builder
        self.session = nil
        self.builder = nil
        guard let session, let builder else { return }
        let finish = Date.now
        session.end()
        do {
            try await builder.endCollection(at: finish)
            _ = try await builder.finishWorkout()
        } catch {
            // Trening je gotov i bez upisa; nema šta da se prikaže na satu.
        }
    }

    // MARK: Pauza između serija

    func startRest(seconds: TimeInterval, note: String) {
        restTask?.cancel()
        restTotal = seconds
        restNote = note
        restUntil = Date.now.addingTimeInterval(seconds)
        restTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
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
        var burned: Double?
        if collectedTypes.contains(heartType) {
            heart = workoutBuilder.statistics(for: heartType)?.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        }
        if collectedTypes.contains(energyType) {
            burned = workoutBuilder.statistics(for: energyType)?.sumQuantity()?.doubleValue(for: .kilocalorie())
        }
        Task { @MainActor in
            if let heart { self.heartRate = heart }
            if let burned { self.energy = burned }
        }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            // Sesija je pala: štoperica i serije nastavljaju bez merenja.
            self.session = nil
            self.builder = nil
            self.withoutHealth = true
        }
    }
}
