import AppIntents
import SwiftUI
import WidgetKit

extension Date {
    /// Početak sledećeg dana.
    var nextMidnight: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: self)) ?? addingTimeInterval(86400)
    }
}

/// Krug ili traka ispod sadržaja. Kad korisnik zatamni ili oboji početni ekran, iOS sve boje svede na jednu,
/// pa bi pun krug progutao ikonu; tada je podloga samo providna.
struct Plate<Outline: InsettableShape>: View {
    let shape: Outline
    let color: Color
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        shape.fill(mode == .fullColor ? color : Color.white.opacity(0.18))
    }
}

/// Traka napretka: podloga providna i u obojenom prikazu, popunjen deo pun.
struct WidgetBar: View {
    let fraction: Double
    let track: Color
    var fill = Theme.ink

    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Plate(shape: Capsule(), color: track)
                if fraction > 0 {
                    Capsule().fill(fill).frame(width: max(6, box.size.width * min(1, fraction)))
                }
            }
        }
        .frame(height: 6)
    }
}

// MARK: Navike

struct HabitsEntry: TimelineEntry {
    let date: Date
    /// `nil` dok aplikacija ništa nije ostavila.
    let glance: HabitGlance?
}

struct HabitsProvider: TimelineProvider {
    /// Primer za galeriju vidžeta.
    private static var sample: HabitGlance {
        let week = HabitGlance.weekStart(.now)
        // Četvrtak, da se vidi i ono što je prošlo i ono što tek dolazi.
        let day = Calendar.current.date(byAdding: .day, value: 3, to: week) ?? week
        return HabitGlance(week: week.timeIntervalSince1970, day: day.timeIntervalSince1970, rows: [
            .init(id: "1", name: L("Alkohol"), symbol: "wineglass", tint: .butter, limit: 1, start: 0, happened: [], answer: nil),
            .init(id: "2", name: L("Istezanje"), symbol: "figure.flexibility", tint: .sage, limit: 3, start: 0, happened: [0, 3], answer: true, keep: true),
            .init(id: "3", name: L("Leganje"), symbol: "bed.double", tint: .lilac, limit: 0, start: 0, happened: [], answer: nil,
                  auto: .init(marks: [.ok, .miss, .ok, .none, .none, .none, .none], text: "23:20")),
        ])
    }

    func placeholder(in context: Context) -> HabitsEntry { HabitsEntry(date: .now, glance: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (HabitsEntry) -> Void) {
        completion(context.isPreview ? HabitsEntry(date: .now, glance: Self.sample) : entry(.now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HabitsEntry>) -> Void) {
        WidgetLanguage.follow()
        let now = Date.now
        completion(Timeline(entries: [entry(now), entry(now.nextMidnight)], policy: .after(now.nextMidnight.addingTimeInterval(3600))))
    }

    private func entry(_ date: Date) -> HabitsEntry {
        HabitsEntry(date: date, glance: GlanceStore.read(HabitGlance.self, HabitGlance.key)?.at(date))
    }
}

/// Navike: sedam dana i današnji odgovor, koji se upisuje na samom vidžetu.
struct HabitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.habits, provider: HabitsProvider()) { entry in
            HabitsWidgetView(glance: entry.glance)
                .widgetURL(AppLink.today.url)
                .containerBackground(Theme.card, for: .widget)
        }
        .configurationDisplayName(L("Navike"))
        .description(L("Ova nedelja i odgovor za danas, bez otvaranja aplikacije."))
        .contentMarginsDisabled()
        .supportedFamilies([.systemSmall])
    }
}

struct HabitsWidgetView: View {
    let glance: HabitGlance?

    var body: some View {
        if let glance, !glance.rows.isEmpty {
            VStack(spacing: 0) {
                ForEach(glance.rows) { row in
                    HabitWidgetRow(row: row, marks: glance.marks(row), today: glance.today, day: glance.day)
                        .frame(maxHeight: .infinity)
                }
            }
            .padding(12)
            .foregroundStyle(Theme.ink)
        } else {
            // Nijedna navika nije izabrana: dodir otvara početnu, gde se dodaje.
            VStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 48, height: 48)
                    .background(Plate(shape: Circle(), color: Theme.butter))
                Text(L("Dodaj naviku"))
                    .font(.system(size: 14, weight: .bold))
            }
            .foregroundStyle(Theme.ink)
            .accessibilityElement(children: .combine)
        }
    }
}

struct HabitWidgetRow: View {
    let row: HabitGlance.Row
    let marks: [HabitMark]
    let today: Int
    let day: Double

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: row.symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(Plate(shape: Circle(), color: row.tint.color))
                .accessibilityLabel(row.name)
            if row.keep == true {
                // Navika koja se održava: polja koja se pune do dogovora.
                HStack(spacing: 3) {
                    ForEach(0..<max(1, row.limit), id: \.self) { index in
                        if index < row.used ?? 0 {
                            Capsule().fill(Theme.ink).frame(height: 6)
                        } else {
                            Plate(shape: Capsule(), color: Theme.navIdle.opacity(0.4)).frame(height: 6)
                        }
                    }
                }
                .accessibilityHidden(true)
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                        if index > 0 { Spacer(minLength: 0) }
                        MarkDot(mark: mark).frame(width: 6, height: 6)
                    }
                }
                .accessibilityHidden(true)
            }
            if row.keep == true, row.auto != nil {
                Text(row.used.map { "\($0) / \(row.limit)" } ?? "–")
                    .font(.system(size: 12, weight: .heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 36)
            } else if let auto = row.auto {
                Text(auto.text)
                    .font(.system(size: 12, weight: .heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 36)
            } else {
                HabitAnswerButton(row: row, day: day, over: marks.indices.contains(today) && marks[today] == .miss)
            }
        }
    }
}

/// Oznaka dana. Kad iOS skloni boje, dan po dogovoru i dan preko granice se razlikuju oblikom: pun krug i prsten.
struct MarkDot: View {
    let mark: HabitMark
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        switch mark {
        case .ok: Circle().fill(Theme.ink)
        case .miss:
            if mode == .fullColor {
                Circle().fill(Theme.accent)
            } else {
                Circle().strokeBorder(Color.white, lineWidth: 1.5)
            }
        case .none, .open: Plate(shape: Circle(), color: Theme.navIdle.opacity(0.4))
        }
    }
}

/// Dugme za današnji odgovor. Svaki dodir ide na sledeći: prazno, „nije“, „jeste“, pa opet prazno.
struct HabitAnswerButton: View {
    let row: HabitGlance.Row
    /// Dan koji vidžet pokazuje.
    let day: Double
    /// Današnje „jeste“ prelazi granicu.
    let over: Bool
    @Environment(\.widgetRenderingMode) private var mode

    private var next: Bool? {
        // Navika koja se održava ima samo „urađeno“: nije urađena dok se ne uradi.
        if row.keep == true { return row.answer == true ? nil : true }
        switch row.answer {
        case nil: return false
        case false?: return true
        case true?: return nil
        }
    }

    private var spoken: String {
        if row.keep == true {
            return (row.answer == true ? L("\(row.name): danas urađeno") : L("\(row.name): danas još nije")) + ", \(row.used ?? 0) / \(row.limit)"
        }
        switch row.answer {
        case nil: return L("\(row.name): za danas još nije upisano")
        case false?: return L("\(row.name): danas nije")
        case true?: return L("\(row.name): danas jeste") + (over ? ", " + L("preko granice") : "")
        }
    }

    var body: some View {
        Button(intent: HabitTapIntent(habit: row.id, answer: next, day: day)) {
            Image(systemName: row.answer == true && row.keep != true ? row.symbol : "checkmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(isEmpty ? Theme.navIdle : isDark ? Color.white : Theme.ink)
                // Bez boja prazan odgovor mora da bude bleđi od datog.
                .opacity(isEmpty && mode != .fullColor ? 0.4 : 1)
                .frame(width: 36, height: 36)
                .background { plate }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // Od dodira do novog odgovora dugme treperi: aplikacija se za to vreme možda tek pokreće.
        .invalidatableContent()
        .accessibilityLabel(spoken)
        .accessibilityHint(L("Dodir menja odgovor."))
    }

    private var isEmpty: Bool { row.answer == nil || (row.keep == true && row.answer == false) }
    /// Tamnoplavo dugme sa kvačicom je dobar dan: „nije“ kod navike koja se smanjuje, „urađeno“ kod one koja se održava.
    private var isDark: Bool { row.keep == true ? row.answer == true : row.answer == false }

    @ViewBuilder
    private var plate: some View {
        if isEmpty {
            Circle().strokeBorder(Theme.navIdle, style: StrokeStyle(lineWidth: 1.5, dash: [3.5, 3]))
        } else if isDark {
            Plate(shape: Circle(), color: Theme.ink)
        } else {
            if over {
                Plate(shape: Circle(), color: Theme.accent)
            } else {
                Plate(shape: Circle(), color: row.tint.color)
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
            }
        }
    }
}

// MARK: Trening

struct TrainingEntry: TimelineEntry {
    let date: Date
    let training: TrainingGlance
}

struct TrainingProvider: TimelineProvider {
    private static func plan(_ done: [Int] = []) -> TrainingGlance {
        let list = TrainingPlan.builtIn[0].list
        let kg = list.map { TrainingPlan.exercise($0).startKg }
        return TrainingGlance(
            day: Calendar.current.startOfDay(for: .now).timeIntervalSince1970,
            type: TrainingPlan.builtIn[0].key,
            exercises: list,
            done: list.indices.map { done.indices.contains($0) ? done[$0] : 0 },
            kg: kg,
            plan: list,
            planKg: kg
        )
    }

    /// Primer za galeriju vidžeta: prva vežba gotova, druga u toku.
    private static var sample: TrainingGlance { plan([TrainingPlan.exercise(TrainingPlan.builtIn[0].list[0]).setCount, 2]) }

    func placeholder(in context: Context) -> TrainingEntry { TrainingEntry(date: .now, training: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (TrainingEntry) -> Void) {
        completion(context.isPreview ? TrainingEntry(date: .now, training: Self.sample) : entry(.now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TrainingEntry>) -> Void) {
        WidgetLanguage.follow()
        let now = Date.now
        completion(Timeline(entries: [entry(now), entry(now.nextMidnight)], policy: .after(now.nextMidnight.addingTimeInterval(3600))))
    }

    /// Pre prvog otvaranja aplikacije važi plan, bez ijedne serije.
    private func entry(_ date: Date) -> TrainingEntry {
        TrainingBook.shared.reload()
        return TrainingEntry(date: date, training: (GlanceStore.read(TrainingGlance.self, TrainingGlance.key) ?? Self.plan()).at(date))
    }
}

/// Trening: koliko je serija urađeno i šta je sledeće. Dodir otvara baš tu vežbu.
struct TrainingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.training, provider: TrainingProvider()) { entry in
            TrainingWidgetView(training: entry.training)
                .widgetURL(AppLink.training.url)
                .containerBackground(Theme.sky, for: .widget)
        }
        .configurationDisplayName(L("Trening"))
        .description(L("Urađene serije i sledeća vežba sa kilažom."))
        .contentMarginsDisabled()
        .supportedFamilies([.systemSmall])
    }
}

struct TrainingWidgetView: View {
    let training: TrainingGlance

    var body: some View {
        let items = training.items
        let next = training.next
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 5) {
                    Image(systemName: "dumbbell")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(height: 20)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(training.finished)")
                            .font(.system(size: 32, weight: .heavy))
                            .tracking(-1)
                        Text("/ \(training.total)")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.peachInk)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                Group {
                    if let next {
                        // Crtež ima prazan prostor oko figure, pa je malo veći od polja i iseče se.
                        FigureView(key: items[next].figure, still: true)
                            .frame(width: 73, height: 62)
                            .offset(y: -3)
                    } else {
                        Image(systemName: "checkmark")
                            .font(.system(size: 24, weight: .heavy))
                    }
                }
                .frame(width: 62, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .background(Plate(shape: RoundedRectangle(cornerRadius: 18, style: .continuous), color: Color.white.opacity(0.75)))
            }
            HStack(spacing: 3) {
                ForEach(items.indices, id: \.self) { slot in
                    WidgetBar(fraction: Double(training.done[slot]) / Double(max(1, items[slot].setCount)), track: Color.white.opacity(0.75))
                }
            }
            .padding(.top, 8)
            Spacer(minLength: 4)
            if let next {
                Text(items[next].name)
                    .font(.system(size: 13, weight: .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(items[next].loadLabel(training.kg[next]) + " · " + items[next].prescription)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 2)
            } else {
                Text(L("Trening je odrađen"))
                    .font(.system(size: 14, weight: .heavy))
                    .lineLimit(2)
            }
        }
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
        .padding(14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let sets = L("Urađeno \(training.finished) od \(training.total) serija")
        guard let next = training.next else { return sets }
        let item = training.items[next]
        return sets + ". " + item.name + ", " + item.loadLabel(training.kg[next]) + ", " + item.prescription
    }
}

// MARK: Dan

struct DayEntry: TimelineEntry {
    let date: Date
    let day: DaySnapshot
    /// Prvi slobodan termin; crtica kad ga nema ili se ne zna.
    let slot: String
}

struct DayProvider: TimelineProvider {
    private static let sample = DayEntry(
        date: .now,
        day: DaySnapshot(day: 0, eaten: 1030, goal: 2300, protein: 100, proteinGoal: 200, language: "sr"),
        slot: "17:00–18:30"
    )

    func placeholder(in context: Context) -> DayEntry { Self.sample }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(context.isPreview ? Self.sample : entry(.now))
    }

    /// Termin prolazi i dok aplikacija ne radi, pa je svaki prelaz unapred pripremljen.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        WidgetLanguage.follow()
        let now = Date.now
        let changes = GlanceStore.read(SlotGlance.self, SlotGlance.key)?.changes(after: now) ?? []
        // Termini se menjaju u ponoć, a unos u četiri ujutru.
        let dates = Set([now, now.nextMidnight, FoodDay.next(after: now)] + changes.filter { $0 < now.nextMidnight }).sorted()
        completion(Timeline(entries: dates.map(entry), policy: .after(now.nextMidnight.addingTimeInterval(3600))))
    }

    private func entry(_ date: Date) -> DayEntry {
        let slots = GlanceStore.read(SlotGlance.self, SlotGlance.key)
        return DayEntry(
            date: date,
            day: (DaySnapshot.read() ?? DaySnapshot(day: 0, eaten: 0, goal: 0, protein: 0, proteinGoal: 0, language: "")).at(date),
            slot: slots.flatMap { $0.isFor(date) ? $0.label(date) : nil } ?? "–"
        )
    }
}

/// Dan: šta je ostalo za unos, sledeći slobodan termin i tri najčešće radnje.
struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.day, provider: DayProvider()) { entry in
            DayWidgetView(entry: entry)
                .widgetURL(AppLink.today.url)
                .containerBackground(Theme.card, for: .widget)
        }
        .configurationDisplayName(L("Danas"))
        .description(L("Unos, slobodan termin i prečice za sliku, trening i asistenta."))
        .contentMarginsDisabled()
        .supportedFamilies([.systemMedium])
    }
}

struct DayWidgetView: View {
    let entry: DayEntry

    var body: some View {
        let day = entry.day
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 7) {
                    Image(systemName: "flame")
                        .font(.system(size: 20, weight: .semibold))
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(day.leftText)
                            .font(.system(size: 36, weight: .heavy))
                            .tracking(-1)
                        Text(day.left >= 0 ? L("kcal ostaje") : L("kcal preko cilja"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    HStack(spacing: 5) {
                        Image(systemName: "drop")
                            .font(.system(size: 12, weight: .bold))
                        Text(day.proteinText)
                            .font(.system(size: 14, weight: .heavy))
                    }
                    .fixedSize()
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(Plate(shape: Capsule(), color: Theme.ground))
                }
                .frame(height: 36)
                WidgetBar(fraction: day.fraction, track: Theme.ground, fill: day.left >= 0 ? Theme.ink : Theme.accent)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(day.spoken)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.system(size: 14, weight: .bold))
                    Text(entry.slot)
                        .font(.system(size: 13, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Plate(shape: Capsule(), color: Theme.sky))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Slobodno") + ": " + entry.slot)
                shortcut(.camera, "camera.fill", L("Slikaj obrok"), Theme.ground)
                shortcut(.training, "dumbbell", L("Trening"), Theme.ground)
                shortcut(.assistant, "sparkles", L("Asistent"), Theme.accent)
            }
        }
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
        .padding(14)
    }

    private func shortcut(_ link: AppLink, _ symbol: String, _ label: String, _ color: Color) -> some View {
        Link(destination: link.url) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 48, height: 48)
                .background(Plate(shape: Circle(), color: color))
        }
        .accessibilityLabel(label)
    }
}
