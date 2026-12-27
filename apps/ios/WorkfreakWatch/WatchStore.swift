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
    private static let outboxKey = "training.outbox"

    private(set) var snapshot: TrainingSnapshot
    /// Današnja stanja ostalih tipova, da se serije ne izgube kad se tip promeni pa vrati.
    private var shelved: [String: TrainingSnapshot] = [:]
    /// Stanja prošlih dana koja telefon možda nije dobio. Šalju se redom, pa ih novi dan ne prepiše.
    private var outbox: [TrainingSnapshot] = []
    /// Ima izmena koje još nisu predate za slanje telefonu.
    private var unsent = false
    /// Vežba koju je korisnik sam izabrao u spisku; inače se radi prva nezavršena.
    var picked: Int?

    override init() {
        func saved<Value: Decodable>(_ key: String) -> Value? {
            UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
        }
        snapshot = saved(Self.storageKey) ?? .fresh(type: TrainingPlan.builtIn[0].key)
        shelved = saved(Self.shelfKey) ?? [:]
        outbox = saved(Self.outboxKey) ?? []
        super.init()
        rollOverIfNeeded()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // MARK: Čitanje

    var type: TrainingType {
        TrainingPlan.type(snapshot.type)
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

    /// Nov dan počinje od nule, sa istim tipom. Ono što je juče urađeno na satu ide telefonu.
    func rollOverIfNeeded() {
        guard !snapshot.isToday else { return }
        archivePast()
        snapshot = .fresh(type: snapshot.type)
        picked = nil
        save()
        sendPast()
    }

    /// Sopstveni trening je obrisan na telefonu: sat prelazi na trening iz plana, a serije koje su već urađene idu telefonu.
    private func leaveDeleted() {
        guard snapshot.type.hasPrefix("own-"), !TrainingPlan.types.contains(where: { $0.key == snapshot.type }) else { return }
        archivePast()
        if snapshot.isToday, snapshot.changedOnWatch { outbox.append(snapshot) }
        let next = TrainingSnapshot.fresh(type: snapshot.type)
        snapshot = shelved.removeValue(forKey: next.type) ?? next
        picked = nil
        unsent = false
        save()
        sendPast()
    }

    private func archivePast() {
        outbox += ([snapshot] + shelved.values).filter { !$0.isToday && $0.changedOnWatch }
        shelved = shelved.filter { $0.value.isToday }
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
        if let data = try? JSONEncoder().encode(outbox) {
            UserDefaults.standard.set(data, forKey: Self.outboxKey)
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

    /// Za razliku od konteksta, ovo se ne prepisuje: svako stanje stigne telefonu i kad se javi tek sutra.
    private func sendPast() {
        guard !outbox.isEmpty, WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        outbox.forEach { WCSession.default.transferUserInfo($0.dictionary) }
        outbox = []
        save()
    }

    /// Prima stanje sa telefona ako je današnje i novije od onoga na satu.
    private func receive(_ incoming: TrainingSnapshot) {
        if let erased = incoming.erased {
            shelved = shelved.filter { $0.value.stamp > erased }
            outbox.removeAll { $0.stamp <= erased }
            save()
        }
        guard incoming.isToday else { return }
        guard !snapshot.isToday || incoming.stamp > snapshot.stamp else { return }
        // I kad je sadržaj isti, `seen` mora da se osveži: po njemu telefon prihvata i vraćenu seriju.
        if !snapshot.isToday {
            archivePast()
            picked = nil
        } else if incoming.type != snapshot.type {
            shelved[snapshot.type] = snapshot
            picked = nil
        }
        // Za taj tip sada važi ono što kaže telefon.
        shelved[incoming.type] = nil
        snapshot = incoming
        snapshot.seen = incoming.stamp
        unsent = false
        save()
        sendPast()
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // Stanje koje je telefon poslao dok sat nije bio aktivan.
        let waiting = TrainingSnapshot(dictionary: session.receivedApplicationContext)
        let catalog = TrainingCatalog(dictionary: session.receivedApplicationContext)
        Task { @MainActor in
            if let catalog { TrainingBook.shared.adopt(catalog) }
            if let waiting { self.receive(waiting) }
            self.leaveDeleted()
            // Izmene nastale pre nego što je veza proradila.
            if self.unsent { self.send() }
            self.sendPast()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let incoming = TrainingSnapshot(dictionary: applicationContext) else { return }
        let catalog = TrainingCatalog(dictionary: applicationContext)
        Task { @MainActor in
            // Prvo treninzi, pa stanje koje se na njih poziva.
            if let catalog { TrainingBook.shared.adopt(catalog) }
            self.receive(incoming)
            self.leaveDeleted()
        }
    }
}
