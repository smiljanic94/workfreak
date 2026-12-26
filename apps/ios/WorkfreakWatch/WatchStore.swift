import Foundation
import Observation
import WatchConnectivity

/// Današnji trening na satu. Stanje stiže sa telefona, a serije urađene na satu se vraćaju njemu.
/// Bez telefona sat radi sam, iz poslednjeg poznatog stanja ili iz plana.
@Observable
@MainActor
final class WatchStore: NSObject, WCSessionDelegate {
    private static let storageKey = "training.snapshot"
    private static let shelfKey = "training.shelved"

    private(set) var snapshot: TrainingSnapshot
    /// Današnja stanja ostalih tipova, da se serije ne izgube kad se tip promeni pa vrati.
    private var shelved: [String: TrainingSnapshot] = [:]
    /// Ima izmena koje još nisu predate za slanje telefonu.
    private var unsent = false
    /// Vežba koju je korisnik sam izabrao u spisku; inače se radi prva nezavršena.
    var picked: Int?

    override init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(TrainingSnapshot.self, from: data) {
            snapshot = saved.isToday ? saved : .fresh(type: saved.type)
        } else {
            snapshot = .fresh(type: TrainingPlan.types[0].key)
        }
        if let data = defaults.data(forKey: Self.shelfKey),
           let saved = try? JSONDecoder().decode([String: TrainingSnapshot].self, from: data) {
            shelved = saved.filter { $0.value.isToday }
        }
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // MARK: Čitanje

    var type: TrainingType {
        TrainingPlan.types.first { $0.key == snapshot.type } ?? TrainingPlan.types[0]
    }

    var slots: [Int] { Array(snapshot.exercises.indices) }

    func exercise(_ slot: Int) -> Exercise {
        TrainingPlan.exercise(snapshot.exercises[slot])
    }

    func done(_ slot: Int) -> Int {
        min(snapshot.done[slot], exercise(slot).setCount)
    }

    func finished(_ slot: Int) -> Bool {
        done(slot) >= exercise(slot).setCount
    }

    var totalSets: Int { slots.reduce(0) { $0 + exercise($1).setCount } }
    var totalDone: Int { slots.reduce(0) { $0 + done($1) } }
    var allDone: Bool { totalDone >= totalSets }

    /// Vežba koja se sada radi: izabrana dok nije gotova, inače prva nezavršena.
    var current: Int? {
        if let picked, slots.contains(picked), !finished(picked) { return picked }
        return slots.first { !finished($0) }
    }

    // MARK: Izmene

    /// Upisuje sledeću seriju vežbe. Vraća true ako je to bila poslednja serija te vežbe.
    @discardableResult
    func completeSet(_ slot: Int) -> Bool {
        guard slots.contains(slot), !finished(slot) else { return true }
        snapshot.done[slot] = done(slot) + 1
        changed()
        return finished(slot)
    }

    /// Vraća poslednju upisanu seriju vežbe.
    func undoSet(_ slot: Int) {
        guard slots.contains(slot), done(slot) > 0 else { return }
        snapshot.done[slot] = done(slot) - 1
        changed()
    }

    func choose(_ type: TrainingType) {
        guard type.key != snapshot.type else { return }
        shelved[snapshot.type] = snapshot
        if let kept = shelved.removeValue(forKey: type.key), kept.isToday {
            snapshot = kept
        } else {
            // Telefon možda već ima serije za ovaj tip; `seen` 0 mu kaže da ih spoji umesto da ih pregazi.
            snapshot = .fresh(type: type.key)
        }
        picked = nil
        changed()
    }

    /// Nov dan počinje od nule, sa istim tipom.
    func rollOverIfNeeded() {
        if !snapshot.isToday {
            snapshot = .fresh(type: snapshot.type)
            shelved = [:]
            picked = nil
            save()
        }
    }

    private func changed() {
        snapshot.stamp = Date.now.timeIntervalSince1970
        save()
        send()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
        if let data = try? JSONEncoder().encode(shelved) {
            UserDefaults.standard.set(data, forKey: Self.shelfKey)
        }
    }

    // MARK: Veza sa telefonom

    private func send() {
        unsent = true
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        // Kontekst nosi samo poslednje stanje, pa telefon dobije tačan zbir i kad se javi kasnije.
        if (try? WCSession.default.updateApplicationContext(snapshot.dictionary)) != nil {
            unsent = false
        }
    }

    /// Prima stanje sa telefona ako je današnje i novije od onoga na satu.
    private func receive(_ incoming: TrainingSnapshot) {
        guard incoming.isToday else { return }
        guard !snapshot.isToday || incoming.stamp > snapshot.stamp else { return }
        guard !incoming.sameContent(as: snapshot) else { return }
        if incoming.type != snapshot.type {
            shelved[snapshot.type] = snapshot
            picked = nil
        }
        // Za taj tip sada važi ono što kaže telefon.
        shelved[incoming.type] = nil
        snapshot = incoming
        snapshot.seen = incoming.stamp
        unsent = false
        save()
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // Stanje koje je telefon poslao dok sat nije bio aktivan.
        let waiting = TrainingSnapshot(dictionary: session.receivedApplicationContext)
        Task { @MainActor in
            if let waiting { self.receive(waiting) }
            // Izmene nastale pre nego što je veza proradila.
            if self.unsent { self.send() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let incoming = TrainingSnapshot(dictionary: applicationContext) else { return }
        Task { @MainActor in
            self.receive(incoming)
        }
    }
}
