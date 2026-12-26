import Foundation
import SwiftData
import SwiftUI
import WatchConnectivity

/// Veza sa satom: šalje mu današnji trening (tip, zamene, urađene serije) i prima serije urađene na satu.
/// Razmenjuje se samo to stanje treninga; ništa od toga ne ide van telefona i sata.
///
/// Telefon čuva serije za svaki tip, sat samo ono što trenutno prikazuje. Zato sat pobeđuje samo kad menja
/// baš ono što mu je telefon poslednje poslao (`seen`); inače se stanja spajaju tako da se nijedna upisana serija ne izgubi.
@MainActor
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()

    private enum Key {
        static let last = "watch.last"
        static let sent = "watch.sent"
        static let received = "watch.receivedByDay"
        static let erased = "watch.erased"
    }

    private let defaults = UserDefaults.standard
    private var container: ModelContainer?
    /// Poslednje stanje oko koga su se telefon i sat složili: poslato satu ili preuzeto od njega.
    private var last: TrainingSnapshot?
    /// Ima stanja koje još nije predato za slanje.
    private var unsent = false

    /// `stamp` poslednjeg stanja koje je telefon sam promenio i poslao.
    private var sentStamp: Double {
        get { defaults.double(forKey: Key.sent) }
        set { defaults.set(newValue, forKey: Key.sent) }
    }

    /// `stamp` poslednjeg stanja primljenog sa sata, po danu i tipu; isto stanje stiže ponovo pri svakom pokretanju, a primenjuje se jednom.
    private var receivedStamps: [String: Double] {
        get { defaults.dictionary(forKey: Key.received) as? [String: Double] ?? [:] }
        set { defaults.set(newValue, forKey: Key.received) }
    }

    /// Kada su obrisani svi podaci, ili 0.
    private var erasedStamp: Double {
        get { defaults.double(forKey: Key.erased) }
        set { defaults.set(newValue, forKey: Key.erased) }
    }

    /// Koliko dana unazad se primaju serije sa sata.
    private static let keptDays: Double = 14

    /// Kada je poslednji put pokušano uspostavljanje veze.
    private var lastAttempt = Date.distantPast

    func start(container: ModelContainer) {
        self.container = container
        if let data = defaults.data(forKey: Key.last) {
            last = try? JSONDecoder().decode(TrainingSnapshot.self, from: data)
        }
    }

    /// Uspostavlja vezu pri prvoj razmeni, i pokušava ponovo (najviše jednom u pet sekundi) dok ne uspe.
    private func connect() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState != .activated, Date.now.timeIntervalSince(lastAttempt) > 5 else { return }
        lastAttempt = Date.now
        session.delegate = self
        session.activate()
    }

    /// Javlja satu današnje stanje ako se promenilo od poslednje razmene. Poziva se posle svake izmene treninga.
    func push(force: Bool = false) {
        connect()
        guard let current = current() else { return }
        if force || !current.sameContent(as: last) {
            remember(current)
            sentStamp = current.stamp
            unsent = true
        }
        transmit()
    }

    /// Svi podaci su obrisani: ni sat više ne sme da vrati stare serije.
    func erase() {
        erasedStamp = Date.now.timeIntervalSince1970
        receivedStamps = [:]
        push(force: true)
    }

    /// Kontekst nosi samo poslednje stanje, pa ga sat dobije i kad se javi kasnije.
    private func transmit() {
        guard unsent, let last, WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        if (try? session.updateApplicationContext(last.dictionary)) != nil {
            unsent = false
        }
    }

    private func remember(_ snapshot: TrainingSnapshot) {
        last = snapshot
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: Key.last)
        }
    }

    /// Današnje stanje izabranog tipa, pročitano iz zapisa vežbi.
    private func current() -> TrainingSnapshot? {
        guard let container else { return nil }
        let key = defaults.string(forKey: "training.type") ?? "donji"
        let type = TrainingPlan.types.first { $0.key == key } ?? TrainingPlan.types[0]
        let logs = self.logs(type.key, on: Calendar.current.startOfDay(for: Date.now), in: container.mainContext)
        let exercises = type.list.indices.map { slot in
            logs.first { $0.slot == slot }?.exercise ?? type.list[slot]
        }
        let done = type.list.indices.map { slot in
            min(logs.first { $0.slot == slot }?.setsDone ?? 0, TrainingPlan.exercise(exercises[slot]).setCount)
        }
        return TrainingSnapshot(day: TrainingSnapshot.today, type: type.key, exercises: exercises, done: done, stamp: Date.now.timeIntervalSince1970, erased: erasedStamp > 0 ? erasedStamp : nil)
    }

    private func logs(_ type: String, on day: Date, in context: ModelContext) -> [ExerciseLog] {
        let descriptor = FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.day == day && $0.type == type })
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Upisuje stanje sa sata u zapise vežbi za dan kome pripada. Trening od sinoć stiže i kad se telefon otvori tek ujutru.
    private func receive(_ incoming: TrainingSnapshot) {
        let today = TrainingSnapshot.today
        let oldest = today - Self.keptDays * 86400
        let key = "\(Int(incoming.day))/\(incoming.type)"
        guard let container, incoming.isToday || (incoming.day < today && incoming.day > oldest),
              incoming.stamp > erasedStamp, incoming.stamp > receivedStamps[key] ?? 0
        else { return }
        guard let plan = TrainingPlan.types.first(where: { $0.key == incoming.type }),
              plan.list.count == incoming.exercises.count
        else { return }
        receivedStamps = receivedStamps.filter { (Double($0.key.split(separator: "/")[0]) ?? 0) > oldest }
        receivedStamps[key] = incoming.stamp

        let context = container.mainContext
        let day = Date(timeIntervalSince1970: incoming.day)
        let existing = logs(plan.key, on: day, in: context)
        // Sat je menjao baš ono što mu je telefon poslednje poslao: važi sve sa sata, i vraćena serija.
        let direct = incoming.seen > 0 && incoming.seen >= sentStamp
        for slot in incoming.exercises.indices {
            let count = max(0, incoming.done[slot])
            if let log = existing.first(where: { $0.slot == slot }) {
                if direct {
                    if log.exercise != incoming.exercises[slot] {
                        // Kilaže pripadaju prethodnoj vežbi.
                        log.exercise = incoming.exercises[slot]
                        log.write([])
                    }
                    // Sat ne šalje kilažu, pa nove serije ostaju bez nje.
                    log.setDone(count, fill: nil)
                } else if log.exercise == incoming.exercises[slot] {
                    // Sat je krenuo od starijeg stanja: ostaje veći broj, da se nijedna upisana serija ne izgubi.
                    log.setDone(max(log.setsDone, count), fill: nil)
                }
                // Vežba zamenjena na telefonu, za koju sat još ne zna, ostaje kakva jeste.
            } else if count > 0 {
                context.insert(ExerciseLog(day: day, type: plan.key, slot: slot, exercise: incoming.exercises[slot], setsDone: count))
            }
        }
        try? context.save()
        // Trening od sinoć menja ono što važi kao „prošli put“.
        LiftBook.shared.invalidate()
        guard incoming.isToday else { return }
        // Stranica Trening prati isti tip koji je izabran na satu.
        defaults.set(plan.key, forKey: "training.type")

        if direct, current()?.sameContent(as: incoming) == true {
            remember(incoming)
        } else {
            // Spojeno stanje se vraća satu, da obe strane pokazuju isto.
            push(force: true)
        }
    }

    /// Veza je proradila ili je aplikacija na satu upravo instalirana: sat treba da dobije poslednje stanje.
    private func resend() {
        unsent = true
        push()
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // Stanje koje je sat poslao dok telefon nije bio aktivan.
        let waiting = TrainingSnapshot(dictionary: session.receivedApplicationContext)
        Task { @MainActor in
            if let waiting { self.receive(waiting) }
            self.resend()
        }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.resend()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Posle zamene sata veza se uspostavlja iznova.
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let incoming = TrainingSnapshot(dictionary: applicationContext) else { return }
        Task { @MainActor in
            self.receive(incoming)
        }
    }

    /// Stanja prošlih dana, koja sat šalje redom.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let incoming = TrainingSnapshot(dictionary: userInfo) else { return }
        Task { @MainActor in
            self.receive(incoming)
        }
    }
}

/// Nevidljivi pratilac: javlja satu svaku promenu današnjeg treninga, sa koje god stranice da je nastala
/// (stranica Trening, brza radnja, asistent).
struct WatchSync: View {
    @Query(filter: ExerciseLog.today) private var logs: [ExerciseLog]
    @AppStorage("training.type") private var typeKey = "donji"
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onAppear { WatchLink.shared.push() }
            .onChange(of: key) { _, _ in WatchLink.shared.push() }
            .onChange(of: phase) { _, phase in
                // Povratak u aplikaciju, možda u novom danu.
                if phase == .active { WatchLink.shared.push() }
            }
    }

    /// Menja se kad se promeni bilo šta što sat prikazuje.
    private var key: String {
        let today = Calendar.current.startOfDay(for: Date.now)
        let rows = logs.filter { $0.day == today }
            .map { "\($0.type)/\($0.slot)/\($0.exercise)/\($0.setsDone)" }
            .sorted()
        return typeKey + "|" + rows.joined(separator: ",")
    }
}
