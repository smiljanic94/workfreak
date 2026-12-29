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
    /// Mesto na kom je upisana poslednja serija, da se vrati baš ona i kad je na redu već sledeća vežba.
    private(set) var latest: Int?

    /// Šta krunica menja.
    enum Field { case kg, reps }

    private struct Draft {
        var kg: Double?
        var reps: Int?
        var field: Field?
    }

    /// Namešteno za sledeću seriju, po vežbi. Važi dok se serija ne upiše.
    private var drafts: [String: Draft] = [:]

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

    var slots: [Int] { snapshot.slots }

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
    /// Podignuto do sada, u kilogramima.
    var lifted: Double { slots.reduce(0) { $0 + SetEntry.lifted(exercise($1), entries($1)) } }
    var allDone: Bool { totalDone >= totalSets }

    /// Vežba koja se sada radi: izabrana dok nije gotova, inače prva nezavršena.
    var current: Int? {
        if let picked, slots.contains(picked), !finished(picked) { return picked }
        return slots.first { !finished($0) }
    }

    // MARK: Izmene

    /// Urađene serije vežbe, najviše onoliko koliko ih plan ima.
    func entries(_ slot: Int) -> [SetEntry?] {
        Array(snapshot.entries(slot).prefix(exercise(slot).setCount))
    }

    /// Šta će upisati sledeća serija. Ista računica kao na telefonu.
    func next(_ slot: Int) -> SetEntry {
        let item = exercise(slot)
        let draft = drafts[item.key]
        return .next(item, done: entries(slot), last: TrainingBook.shared.lastSets(item), start: TrainingBook.shared.startKg(item), kg: draft?.kg, reps: draft?.reps)
    }

    /// Krunica menja kilažu, a kod vežbi svojom težinom ponavljanja, dok se ne dodirne drugi broj.
    func field(_ slot: Int) -> Field {
        let item = exercise(slot)
        return drafts[item.key]?.field ?? (item.isBodyweight ? .reps : .kg)
    }

    func choose(_ field: Field, _ slot: Int) {
        drafts[exercise(slot).key, default: Draft()].field = field
    }

    /// Pomera izabrani broj za toliko koraka, u istim granicama kao na telefonu.
    func adjust(_ slot: Int, by steps: Int) {
        let item = exercise(slot), value = next(slot)
        var draft = drafts[item.key] ?? Draft()
        switch field(slot) {
        case .kg:
            draft.kg = min(500, max(0, value.kg + Double(steps) * item.kgStep))
        case .reps:
            draft.reps = min(300, max(1, value.reps + steps * (item.repUnit.isEmpty ? 1 : 5)))
        }
        drafts[item.key] = draft
    }

    /// Upisuje sledeću seriju vežbe. Vraća true ako je to bila poslednja serija te vežbe.
    @discardableResult
    func completeSet(_ slot: Int) -> Bool {
        guard slots.contains(slot), !finished(slot) else { return true }
        let item = exercise(slot)
        snapshot.write(entries(slot) + [next(slot)], at: slot)
        // Kilaža važi i za sledeću seriju, a ponavljanja se vraćaju na plan.
        drafts[item.key] = drafts[item.key]?.field.map { Draft(field: $0) }
        latest = slot
        changed()
        return finished(slot)
    }

    /// Vraća poslednju upisanu seriju vežbe. Njeni brojevi ostaju namešteni, pa može samo da se ispravi.
    func undoSet(_ slot: Int) {
        guard slots.contains(slot), done(slot) > 0 else { return }
        var list = entries(slot)
        if let entry = list.removeLast() {
            let key = exercise(slot).key
            drafts[key] = Draft(kg: entry.kg, reps: entry.reps, field: drafts[key]?.field)
        }
        snapshot.write(list, at: slot)
        picked = slot
        latest = nil
        changed()
    }

    /// Mesto čija serija može da se vrati: ona upravo upisana, inače poslednja po redu.
    var undoable: Int? {
        if let latest, slots.contains(latest), done(latest) > 0 { return latest }
        return slots.last { done($0) > 0 }
    }

    /// Čime vežba na tom mestu može da se zameni; vežba iz plana je na kraju, ako je već zamenjena.
    func swaps(_ slot: Int) -> [String] {
        guard type.list.indices.contains(slot) else { return [] }
        let base = type.list[slot], current = snapshot.exercises[slot]
        var keys: [String] = []
        for key in TrainingPlan.swaps(TrainingPlan.exercise(base)) + [base] where key != current && !keys.contains(key) {
            keys.append(key)
        }
        return keys
    }

    /// Menja vežbu na tom mestu. Kao i na telefonu, kreće se od prve serije.
    func swap(_ slot: Int, to key: String) {
        guard slots.contains(slot) else { return }
        snapshot.exercises[slot] = key
        snapshot.write([], at: slot)
        snapshot.swapped = Array(Set(snapshot.swapped ?? []).union([slot])).sorted()
        if latest == slot { latest = nil }
        picked = slot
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
        latest = nil
        changed()
    }

    /// Nov dan počinje od nule, sa istim tipom. Ono što je juče urađeno na satu ide telefonu.
    func rollOverIfNeeded() {
        guard !snapshot.isToday else { return }
        archivePast()
        snapshot = .fresh(type: snapshot.type)
        picked = nil
        latest = nil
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
        latest = nil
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
            latest = nil
        } else if incoming.type != snapshot.type {
            shelved[snapshot.type] = snapshot
            picked = nil
            latest = nil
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
