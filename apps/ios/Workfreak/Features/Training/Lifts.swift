import SwiftData
import SwiftUI

/// Jedan dan u kom je vežba rađena sa poznatom kilažom.
struct LiftSession: Identifiable, Equatable {
    let day: Date
    let sets: [SetEntry]
    /// Najjača serija tog dana.
    let best: SetEntry
    /// Koliko je serija bilo ukupno, i one bez kilaže.
    let count: Int
    var id: Date { day }
}

/// Računica iza kilaža: šta je rađeno prošli put, sa čim se počinje i kada ima smisla dodati.
enum Lifts {
    /// Dani u kojima je vežba rađena, od najstarijeg. `before` izostavlja taj dan i sve posle njega.
    static func sessions(_ key: String, logs: [ExerciseLog], before: Date? = nil) -> [LiftSession] {
        let item = TrainingPlan.exercise(key)
        let mine = logs.filter { $0.exercise == key && $0.setsDone > 0 && (before == nil || $0.day < before!) }
        return Dictionary(grouping: mine, by: \.day).compactMap { day, rows -> LiftSession? in
            let sets = rows.sorted { $0.type < $1.type }.flatMap { $0.entries.compactMap { $0 } }
            guard let best = sets.max(by: { strength($0, item) < strength($1, item) }) else { return nil }
            return LiftSession(day: day, sets: sets, best: best, count: rows.reduce(0) { $0 + $1.setsDone })
        }
        .sorted { $0.day < $1.day }
    }

    /// Sve serije i podignuti kilogrami.
    static func total(_ logs: [ExerciseLog]) -> (sets: Int, lifted: Double) {
        (logs.reduce(0) { $0 + $1.setsDone }, logs.reduce(0) { $0 + SetEntry.lifted(TrainingPlan.exercise($1.exercise), $1.entries) })
    }

    /// Snaga serije kao jedan broj, da se 100 × 6 i 102,5 × 5 mogu uporediti (Eplijeva procena jednog ponavljanja).
    static func strength(_ set: SetEntry, _ item: Exercise) -> Double {
        // Metri i sekunde: presuđuje kilaža, a dužina samo razdvaja iste kilaže.
        if !item.repUnit.isEmpty {
            return item.isBodyweight && set.kg == 0 ? Double(set.reps) : set.kg * (1 + Double(set.reps) / 300)
        }
        // Svojom težinom: stalnih 100 kg umesto prave težine, da mršavljenje ne izgleda kao pad snage.
        let kg = item.isBodyweight ? 100 + set.kg : set.kg
        return kg * (1 + Double(set.reps) / 30)
    }

    /// Kilaža sa kojom se počinje: ona iz poslednje serije prošlog puta, a prvi put ona odmerena po korisniku.
    static func startKg(_ item: Exercise, last: LiftSession?) -> Double {
        last?.sets.last?.kg ?? firstKg(item, body: Plan.startWeight, sex: Plan.sex, level: level)
    }

    /// Koliko je korisnik navikao na tegove. Dok ne kaže, računa se kao početnik.
    enum Level: String, CaseIterable {
        case new, some, regular

        static let key = "profile.lifting"

        var name: String {
            switch self {
            case .new: return L("Početnik")
            case .some: return L("Ponekad")
            case .regular: return L("Redovno")
            }
        }

        fileprivate var share: Double {
            switch self {
            case .new: return 0.5
            case .some: return 0.75
            case .regular: return 1
            }
        }
    }

    static var level: Level { UserDefaults.standard.string(forKey: Level.key).flatMap(Level.init) ?? .new }

    /// Kilaže u planu su za muškarca od 130 kg koji redovno trenira. Snaga raste sporije od težine tela, pa ide stepen 2/3.
    /// Nikad više od plana i nikad manje od prazne šipke, odnosno najlakše bučice.
    static func firstKg(_ item: Exercise, body: Double, sex: String, level: Level) -> Double {
        guard item.startKg > 0, !item.isOwn else { return item.startKg }
        let size = min(1, pow(body / 130, 2.0 / 3))
        let share = size * (sex == "m" ? 1 : sex == "z" ? 0.6 : 0.8) * level.share
        // Mali dodatak čuva pun broj od greške zaokruživanja: 100 kg ne sme da postane 97,5.
        let kg = (item.startKg * share / item.kgStep + 0.001).rounded(.down) * item.kgStep
        return min(item.startKg, max(item.leastKg, kg))
    }

    /// Ko je trenirao pre nego što se iskustvo pitalo, vodi se kao da redovno trenira.
    static func adoptLevel(_ context: ModelContext) {
        let asked = "profile.lifting.asked"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: asked) else { return }
        defaults.set(true, forKey: asked)
        guard defaults.string(forKey: Level.key) == nil else { return }
        var any = FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.setsDone > 0 })
        any.fetchLimit = 1
        if (try? context.fetchCount(any)) ?? 0 > 0 { defaults.set(Level.regular.rawValue, forKey: Level.key) }
    }

    /// Kada dodati: prošli put su sve serije iz plana urađene istom kilažom i do gornje granice ponavljanja.
    /// Posle tri nedelje pauze se ne dodaje.
    static func raise(_ item: Exercise, last: LiftSession?) -> Double? {
        guard let last, !item.isBodyweight, let kg = last.sets.first?.kg, kg > 0,
              last.sets.count == last.count, last.sets.count >= item.setCount,
              last.sets.allSatisfy({ $0.kg == kg && $0.reps >= item.repRange.upperBound }),
              (Calendar.current.dateComponents([.day], from: last.day, to: Date.now).day ?? 99) <= 21
        else { return nil }
        return kg + item.kgStep
    }

    /// „100 kg · 5, 5, 5, 4“; kad kilaža nije ista kroz trening, svaka serija nosi svoju.
    static func line(_ session: LiftSession, _ item: Exercise) -> String {
        let unit = item.repUnit.isEmpty ? "" : " " + item.repUnit
        if Set(session.sets.map(\.kg)).count <= 1 {
            return item.loadLabel(session.best.kg) + " · " + session.sets.map { "\($0.reps)" }.joined(separator: ", ") + unit
        }
        return session.sets.map { "\(Fmt.kilos($0.kg))×\($0.reps)" }.joined(separator: "  ") + unit
    }

    /// Promena od prvog do poslednjeg zapisa: „+10 kg · 6 ned.“. Bez promene kilaže gleda ponavljanja.
    static func change(_ sessions: [LiftSession], _ item: Exercise) -> (text: String, up: Bool)? {
        guard let first = sessions.first, let last = sessions.last, first.day != last.day else { return nil }
        let days = Calendar.current.dateComponents([.day], from: first.day, to: last.day).day ?? 0
        let time = days >= 14 ? L("\(days / 7) ned.") : (days == 1 ? L("1 dan") : L("\(days) dana"))
        let kg = last.best.kg - first.best.kg
        let sign = { (value: Double) in value > 0 ? "+" : "−" }
        if kg != 0 {
            return ("\(sign(kg))\(Fmt.kilos(abs(kg))) kg · \(time)", kg > 0)
        }
        let reps = last.best.reps - first.best.reps
        guard reps != 0 else { return (L("ista kilaža · \(time)"), false) }
        let unit = item.repUnit.isEmpty ? L("pon.") : item.repUnit
        return ("\(sign(Double(reps)))\(abs(reps)) \(unit) · \(time)", reps > 0)
    }
}

/// Ranije kilaže po vežbi. Prošli dani se ne menjaju dok se trenira, pa se svaka vežba čita iz baze jednom,
/// a ne pri svakom dodiru. Ko promeni zapis nekog ranijeg dana mora da pozove `invalidate()`.
@Observable
final class LiftBook {
    static let shared = LiftBook()

    /// Prikaz koji čita knjigu osveži se kad se ona isprazni.
    private var version = 0
    @ObservationIgnored private var day = Date.distantPast
    @ObservationIgnored private var sessions: [String: [LiftSession]] = [:]
    @ObservationIgnored private var lastDays: [String: Date?] = [:]
    @ObservationIgnored private var totals: [String: (sets: Int, lifted: Double)] = [:]

    func invalidate() {
        sessions = [:]
        lastDays = [:]
        totals = [:]
        version += 1
    }

    /// Promenjen je zapis za `day`. Današnji se ovde ne čuva, a raniji jeste, na primer kad se kartica od sinoć menja posle ponoći.
    func changed(on day: Date) {
        if day < self.day { invalidate() }
    }

    /// Dani u kojima je vežba rađena pre datog dana, od najstarijeg.
    func sessions(_ key: String, before day: Date, in context: ModelContext) -> [LiftSession] {
        open(day)
        if let known = sessions[key] { return known }
        let rows = (try? context.fetch(FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.exercise == key && $0.day < day && $0.setsDone > 0 }))) ?? []
        let result = Lifts.sessions(key, logs: rows)
        sessions[key] = result
        return result
    }

    /// Kad je taj tip treninga poslednji put rađen pre datog dana.
    func lastDay(of type: String, before day: Date, in context: ModelContext) -> Date? {
        open(day)
        if let known = lastDays[type] { return known }
        var descriptor = FetchDescriptor<ExerciseLog>(
            predicate: #Predicate { $0.type == type && $0.day < day && $0.setsDone > 0 },
            sortBy: [SortDescriptor(\.day, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        let result = (try? context.fetch(descriptor))?.first?.day
        lastDays[type] = .some(result)
        return result
    }

    /// Koliko je serija i kilograma bilo kad je taj tip treninga poslednji put rađen pre datog dana.
    func lastTotal(of type: String, before day: Date, in context: ModelContext) -> (sets: Int, lifted: Double)? {
        guard let last = lastDay(of: type, before: day, in: context) else { return nil }
        if let known = totals[type] { return known }
        let rows = (try? context.fetch(FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.type == type && $0.day == last && $0.setsDone > 0 }))) ?? []
        let result = Lifts.total(rows)
        totals[type] = result
        return result
    }

    /// Novi dan: jučerašnji trening postaje „prošli put“.
    private func open(_ day: Date) {
        _ = version
        guard day != self.day else { return }
        self.day = day
        sessions = [:]
        lastDays = [:]
        totals = [:]
    }
}

/// Broj sa minusom i plusom. Širina broja je stalna, pa se dugmad ne pomeraju.
struct StepTile: View {
    let label: String
    let value: String
    let unit: String
    let less: () -> Void
    let more: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("minus", L("\(label): manje"), action: less)
            VStack(spacing: 0) {
                Text(value)
                    .font(.app(.heading))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.app(.captionStrong))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label): \(value) \(unit)")
            button("plus", L("\(label): više"), action: more)
        }
        .padding(.horizontal, 6)
        .frame(height: 60)
        .background(Capsule().fill(Theme.ground))
    }

    private func button(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            withAnimation(.snappy(duration: 0.2)) { action() }
        } label: {
            Image(systemName: symbol)
                .font(.symbol(15, .bold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.card))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(name)
    }
}

/// Napredak jedne vežbe: linija snage kroz vreme. Stoji u istom polju u kom je figura.
struct LiftGraph: View {
    let sessions: [LiftSession]
    let item: Exercise

    private var recent: [LiftSession] { Array(sessions.suffix(16)) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            GeometryReader { box in
                let dots = points(in: box.size)
                if let first = dots.first, let last = dots.last {
                    Path { path in
                        path.move(to: CGPoint(x: first.x, y: box.size.height))
                        dots.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: last.x, y: box.size.height))
                    }
                    .fill(Theme.sage.opacity(0.7))
                    Path { $0.addLines(dots) }
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    ForEach(Array(dots.dropLast().enumerated()), id: \.offset) { _, dot in
                        Circle().fill(Theme.ink).frame(width: 7, height: 7).position(dot)
                    }
                    Circle()
                        .fill(Theme.accent)
                        .overlay(Circle().stroke(Theme.card, lineWidth: 2.5))
                        .frame(width: 15, height: 15)
                        .position(last)
                }
            }
            if let last = recent.last {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(item.loadLabel(last.best.kg)) · \(last.best.reps)" + (item.repUnit.isEmpty ? "" : " \(item.repUnit)"))
                        .font(.app(.card))
                    if let change = Lifts.change(recent, item) {
                        Text(change.text)
                            .font(.app(.label))
                            .foregroundStyle(change.up ? Theme.goodInk : Theme.muted)
                    }
                }
                .monospacedDigit()
                .padding(.leading, 16)
                .padding(.top, 12)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("Napredak: \(item.name)"))
    }

    /// Vodoravno je datum, uspravno snaga. Gornji deo ostaje slobodan za brojeve.
    private func points(in size: CGSize) -> [CGPoint] {
        guard let first = recent.first, let last = recent.last else { return [] }
        let values = recent.map { Lifts.strength($0.best, item) }
        let low = values.min() ?? 0, high = values.max() ?? 0
        let span = max(1, last.day.timeIntervalSince(first.day))
        let top = 74.0, bottom = size.height - 26, left = 22.0, right = size.width - 22
        return zip(recent, values).map { session, value in
            let x = left + (right - left) * session.day.timeIntervalSince(first.day) / span
            let y = high - low < 0.01 ? (top + bottom) / 2 : bottom - (bottom - top) * (value - low) / (high - low)
            return CGPoint(x: x, y: y)
        }
    }
}
