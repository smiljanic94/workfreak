import SwiftUI

/// Koliko unazad otvorena kartica gleda.
enum DepthRange: Int, CaseIterable {
    case week, month, long

    /// Dana koje taj opseg traži.
    var days: Int {
        switch self {
        case .week: return 7
        case .month: return 28
        case .long: return 91
        }
    }
}

/// Šta je u otvorenoj kartici izabrano: opseg i, ako je dodirnut, jedan stubić.
struct DepthChoice: Equatable {
    var range: DepthRange = .week
    var pick: Int?
}

/// Jedan stubić: dan, nedelja ili nedelja plana.
struct DepthBar: Identifiable, Equatable {
    let id: Int
    var value: Double?
    /// Težina po planu na kraju te nedelje; samo u opsegu „Plan“.
    var target: Double?
    /// Ispod stubića. Prazno kad ih je previše da bi svaki imao natpis.
    var label: String
    /// Kratko ime razdoblja, za lice kockice.
    var short: String
    /// Puno ime, za čitač ekrana i red ispod polja.
    var name: String
    var from: Date
    /// Prvi dan posle razdoblja.
    var to: Date
    /// Današnji dan ili nedelja koja traje.
    var isCurrent = false
}

/// Sve što otvorena kartica jednog broja prikazuje: stubići, tri polja, red značenja i izvor.
/// Računa telefon iz onoga što je pročitano iz Apple Health-a; ništa od ovoga ne ide asistentu.
@MainActor
struct MetricDepth {
    let metric: Metric
    let health: HealthStore
    let choice: DepthChoice
    /// Vrednost sa kockice i dan kome pripada.
    let current: Double?
    let day: Date?

    private var calendar: Calendar { .current }
    private var today: Date { calendar.startOfDay(for: .now) }

    // MARK: Plan

    /// Plan mršavljenja koji staje u stubiće: do pola godine. Ko čuva težinu ili ima duži rok, gleda trinaest nedelja kao i ostali brojevi.
    var plan: PlanProgress? {
        guard metric == .weight, PlanProgress.began != nil,
              let plan = PlanProgress.now(health: health.weightLatest, measuredAt: health.weightLatestDate),
              !plan.maintain, plan.startKg > plan.targetKg, (2...26).contains(plan.weeks) else { return nil }
        return plan
    }

    var thirdTitle: String { plan == nil ? L("13 nedelja") : L("Plan") }

    private var showsPlan: Bool { choice.range == .long && plan != nil }

    /// Koliko dana treba pročitati za izabrani opseg.
    var daysNeeded: Int {
        guard showsPlan, let plan else { return choice.range.days }
        return min(200, max(DepthRange.long.days, plan.day + 8))
    }

    // MARK: Stubići

    private func dayText(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.defaultDigits).locale(Fmt.locale))
    }

    private func span(_ from: Date, _ to: Date) -> String {
        let last = calendar.date(byAdding: .day, value: -1, to: to) ?? to
        return dayText(from) + "–" + dayText(last)
    }

    /// Dnevne vrednosti za poslednjih `count` dana; prazno dok duži niz nije pročitan.
    private func daily(_ count: Int) -> [DayValue] {
        var days: [DayValue] = []
        if count <= 7 {
            days = health.week(metric)
        } else if let long = health.long[metric], long.count >= count, long.last?.date == today {
            // Duži niz se čita ređe od početne. Poslednje dane zato uzima iz niza koji se osvežava sa njom,
            // a niz pročitan juče se ne prikazuje kao da se završava danas.
            let fresh = Dictionary((health.history[metric] ?? []).map { ($0.date, $0) }, uniquingKeysWith: { first, _ in first })
            days = long.suffix(count).map { fresh[$0.date] ?? $0 }
        }
        // Težina upisana u aplikaciji nije u Apple Health-u: broj sa kockice staje na svoj dan, da stubići ne ostanu prazni.
        if metric == .weight, let current, let day,
           let index = days.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: day) }), days[index].value == nil {
            days[index] = DayValue(date: days[index].date, value: current)
        }
        return days
    }

    /// Zbir za šetnju, prosek za ostalo. Dani bez podatka se ne računaju.
    private func fold(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sum = values.reduce(0, +)
        return metric == .walk ? sum : sum / Double(values.count)
    }

    var bars: [DepthBar] {
        switch choice.range {
        case .week:
            let week = daily(7)
            return week.enumerated().map { index, item in
                let isToday = index == week.count - 1
                let weekday = item.date.formatted(.dateTime.weekday(.wide).locale(Fmt.locale))
                return DepthBar(
                    id: index, value: item.value, label: Fmt.dayLetter(item.date),
                    short: isToday ? metric.when(day) : item.date.formatted(.dateTime.weekday(.abbreviated).locale(Fmt.locale)),
                    name: weekday, from: item.date, to: calendar.date(byAdding: .day, value: 1, to: item.date) ?? item.date, isCurrent: isToday
                )
            }
        case .month:
            return weeks(4)
        case .long:
            if let plan, let began = PlanProgress.began { return planWeeks(plan, began: calendar.startOfDay(for: began)) }
            return weeks(13)
        }
    }

    /// Nedelje koje se završavaju danas, od najstarije. Dok niz nije pročitan, stubići su prazni, ali su na svom mestu.
    private func weeks(_ count: Int) -> [DepthBar] {
        let all = daily(count * 7)
        var month = -1
        return (0..<count).map { index in
            let back = (count - index) * 7 - 1
            let from = calendar.date(byAdding: .day, value: -back, to: today) ?? today
            let to = calendar.date(byAdding: .day, value: 7, to: from) ?? from
            let part = all.count == count * 7 ? Array(all[(index * 7)..<(index * 7 + 7)]) : []
            var label = dayText(from)
            if count > 4 {
                // Trinaest stubića: natpis samo tamo gde počinje novi mesec.
                let now = calendar.component(.month, from: from)
                label = now == month ? "" : from.formatted(.dateTime.month(.abbreviated).locale(Fmt.locale))
                month = now
            }
            return DepthBar(
                id: index, value: fold(part.compactMap(\.value)), label: label, short: dayText(from),
                name: span(from, to), from: from, to: to, isCurrent: index == count - 1
            )
        }
    }

    /// Nedelje plana, od prve do poslednje. Prošle nose poslednje merenje u nedelji, a sve nose težinu po planu.
    private func planWeeks(_ plan: PlanProgress, began: Date) -> [DepthBar] {
        let all = health.long[.weight] ?? []
        return (1...plan.weeks).map { week in
            let from = calendar.date(byAdding: .day, value: 7 * (week - 1), to: began) ?? began
            let to = calendar.date(byAdding: .day, value: 7, to: from) ?? from
            let isCurrent = today >= from && today < to
            var value = all.last { $0.date >= from && $0.date < to && $0.value != nil }?.value
            // Nedelja koja traje nosi broj sa kockice: on važi i kad je težina upisana u aplikaciji.
            if isCurrent, let current { value = current }
            return DepthBar(
                id: week - 1, value: from > today ? nil : value,
                target: plan.startKg - (plan.startKg - plan.targetKg) * Double(week) / Double(plan.weeks),
                label: plan.weeks > 13 && week % 2 == 0 ? "" : "\(week)", short: L("ned. \(week)"),
                name: span(from, to), from: from, to: to, isCurrent: isCurrent
            )
        }
    }

    var picked: DepthBar? {
        guard let pick = choice.pick else { return nil }
        return bars.first { $0.id == pick }
    }

    // MARK: Lice kockice

    /// Broj na licu kockice dok je izabran stubić. Kod nedelje plana koja tek dolazi to je težina po planu.
    var faceValue: Double? { picked.map { $0.value ?? ($0.from > today ? $0.target : nil) } ?? current }

    var faceWhen: String { picked?.short ?? metric.when(day) }

    // MARK: Tri polja

    private func signed(_ value: Double, digits: Int? = nil) -> String {
        let count = digits ?? metric.digits
        let limit = 0.5 * pow(10, -Double(count))
        let mark = abs(value) < limit ? "" : value > 0 ? "+" : "−"
        return mark + Fmt.number(abs(value), digits: count)
    }

    private func withUnit(_ text: String) -> String {
        metric.unit.isEmpty || text == "–" ? text : text + " " + metric.unit
    }

    /// Dnevne vrednosti unutar razdoblja jednog stubića.
    private func inside(_ bar: DepthBar) -> [DayValue] {
        daily(choice.range.days).filter { $0.date >= bar.from && $0.date < bar.to }
    }

    var stats: [DetailStat] {
        let bars = self.bars
        let known = bars.compactMap(\.value)
        let average = known.isEmpty ? nil : known.reduce(0, +) / Double(known.count)
        guard let bar = picked else {
            return summary(bars: bars, known: known, average: average)
        }
        if showsPlan { return planWeek(bar) }
        if choice.range == .week { return oneDay(bar) }

        let days = inside(bar).compactMap(\.value)
        switch metric {
        case .walk:
            return [
                DetailStat(label: L("Ukupno"), value: metric.textWithUnit(bar.value)),
                DetailStat(label: L("Dana u hodu"), value: bar.value == nil ? "–" : L("\(days.filter { $0 > 0 }.count) od 7")),
                DetailStat(label: L("Po danu"), value: metric.textWithUnit(bar.value.map { $0 / 7 })),
            ]
        case .sleep:
            return [
                DetailStat(label: L("Prosek"), value: metric.textWithUnit(bar.value)),
                DetailStat(label: L("Najduža noć"), value: metric.textWithUnit(days.max())),
                DetailStat(label: L("Najkraća noć"), value: metric.textWithUnit(days.min())),
            ]
        default:
            return [
                DetailStat(label: L("Prosek"), value: metric.textWithUnit(bar.value)),
                DetailStat(label: L("Najviše"), value: metric.textWithUnit(days.max())),
                DetailStat(label: L("Najmanje"), value: metric.textWithUnit(days.min())),
            ]
        }
    }

    /// Bez izabranog stubića: pregled celog opsega.
    private func summary(bars: [DepthBar], known: [Double], average: Double?) -> [DetailStat] {
        if showsPlan, let plan {
            let gap = plan.currentKg - plan.plannedKg
            return [
                DetailStat(label: L("Nedelja"), value: L("\(plan.week) od \(plan.weeks)")),
                DetailStat(label: gap > 0 ? L("Iza plana") : L("Ispred plana"), value: Fmt.number(abs(gap), digits: 1) + " kg"),
                DetailStat(label: L("Do cilja"), value: Fmt.number(max(0, plan.currentKg - plan.targetKg), digits: 1) + " kg"),
            ]
        }
        let first = bars.first { $0.value != nil }?.value, last = bars.last { $0.value != nil }?.value
        let change = first.flatMap { from in last.map { $0 - from } }
        switch choice.range {
        case .week:
            switch metric {
            case .restingHR:
                return [
                    DetailStat(label: L("Prosek 7 dana"), value: metric.text(average)),
                    DetailStat(label: "HRV", value: health.hrvLatest.map { Fmt.number($0) + " ms" } ?? "–"),
                    DetailStat(label: L("Kondicija"), value: health.vo2MaxLatest.map { Fmt.number($0, digits: 1) } ?? "–"),
                ]
            case .walk:
                let walks = bars.flatMap { health.walks[$0.from] ?? [] }
                return [
                    DetailStat(label: L("Ukupno 7 dana"), value: metric.textWithUnit(known.isEmpty ? nil : known.reduce(0, +))),
                    DetailStat(label: L("Dana u hodu"), value: known.isEmpty ? "–" : L("\(known.filter { $0 > 0 }.count) od 7")),
                    DetailStat(label: L("Najduža"), value: metric.textWithUnit(walks.map { Double($0.minutes) }.max())),
                ]
            default:
                return [
                    DetailStat(label: L("Prosek 7 dana"), value: metric.textWithUnit(average)),
                    DetailStat(label: L("Najviše"), value: metric.textWithUnit(known.max())),
                    DetailStat(label: L("Najmanje"), value: metric.textWithUnit(known.min())),
                ]
            }
        case .month:
            if metric == .weight {
                let steps = max(1, bars.filter { $0.value != nil }.count - 1)
                return [
                    DetailStat(label: L("Za 4 nedelje"), value: withUnit(change.map { signed($0) } ?? "–")),
                    DetailStat(label: L("Po nedelji"), value: withUnit(change.map { signed($0 / Double(steps)) } ?? "–")),
                    DetailStat(label: L("Najniže"), value: metric.textWithUnit(daily(28).compactMap(\.value).min())),
                ]
            }
            return [
                DetailStat(label: metric == .walk ? L("Nedeljno") : L("Prosek 4 ned."), value: metric.textWithUnit(average)),
                DetailStat(label: L("Najviše"), value: metric.textWithUnit(known.max())),
                DetailStat(label: L("Najmanje"), value: metric.textWithUnit(known.min())),
            ]
        case .long:
            let head = bars.prefix(4).compactMap(\.value), tail = bars.suffix(4).compactMap(\.value)
            let mean = { (values: [Double]) -> Double? in values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }
            return [
                DetailStat(label: L("Ceo period"), value: metric.textWithUnit(average)),
                DetailStat(label: L("Prve 4 ned."), value: metric.textWithUnit(mean(head))),
                DetailStat(label: L("Zadnje 4 ned."), value: metric.textWithUnit(mean(tail))),
            ]
        }
    }

    /// Izabran je jedan dan: ono što taj broj objašnjava.
    private func oneDay(_ bar: DepthBar) -> [DetailStat] {
        switch metric {
        case .sleep:
            let night = health.nights[bar.from]
            return [
                DetailStat(label: L("Leganje"), value: night.map { Fmt.time($0.start) } ?? "–"),
                DetailStat(label: L("Buđenje"), value: night.map { Fmt.time($0.end) } ?? "–"),
                DetailStat(label: L("Duboki san"), value: night?.deep.map { Fmt.number($0, digits: 1) + " h" } ?? "–"),
            ]
        case .restingHR:
            let pulse = bar.isCurrent ? health.pulseToday : health.dayPulse[bar.from]
            return [
                DetailStat(label: L("Najmanje"), value: pulse.map { Fmt.number($0.low) } ?? "–", note: pulse.map { Fmt.time($0.lowAt) } ?? " "),
                DetailStat(label: L("Prosek dana"), value: pulse.map { Fmt.number($0.average) } ?? "–", note: L("ceo dan")),
                DetailStat(label: L("Najviše"), value: pulse.map { Fmt.number($0.high) } ?? "–", note: pulse.map { Fmt.time($0.highAt) } ?? " "),
            ]
        case .walk:
            let walks = health.walks[bar.from] ?? []
            let steps = health.week(.steps).first { $0.date == bar.from }?.value
            return [
                DetailStat(label: L("Šetnji"), value: bar.value == nil ? "–" : Fmt.number(walks.count)),
                DetailStat(label: L("Najduža"), value: metric.textWithUnit(walks.map { Double($0.minutes) }.max())),
                DetailStat(label: L("Koraka"), value: Metric.steps.text(steps)),
            ]
        default:
            let before = (health.long[metric] ?? health.week(metric)).last { $0.date < bar.from && $0.value != nil }?.value
            let start = PlanProgress.beganKg ?? Plan.startWeight
            var items = [
                DetailStat(label: L("Od prethodnog"), value: withUnit(bar.value.flatMap { value in before.map { signed(value - $0) } } ?? "–")),
            ]
            if metric == .weight {
                items.append(DetailStat(label: Plan.maintains ? L("Od cilja") : L("Do cilja"), value: withUnit(bar.value.map { signed($0 - Plan.targetWeight) } ?? "–")))
                items.append(DetailStat(label: L("Od početka"), value: withUnit(bar.value.map { signed($0 - start) } ?? "–")))
            }
            return items
        }
    }

    /// Izabrana je nedelja plana: izmereno prema planu, a za nedelju koja tek dolazi samo plan.
    private func planWeek(_ bar: DepthBar) -> [DetailStat] {
        let kg = { (value: Double?) in value.map { Fmt.number($0, digits: 1) + " kg" } ?? "–" }
        guard let target = bar.target else { return [] }
        guard let value = bar.value else {
            return [
                DetailStat(label: L("Izmereno"), value: "–"),
                DetailStat(label: L("Plan"), value: kg(target)),
                DetailStat(label: L("Od danas"), value: current.map { signed(target - $0, digits: 1) + " kg" } ?? "–"),
            ]
        }
        return [
            DetailStat(label: L("Izmereno"), value: kg(value)),
            DetailStat(label: L("Plan"), value: kg(target)),
            DetailStat(label: value > target ? L("Iza plana") : L("Ispred plana"), value: kg(abs(value - target))),
        ]
    }

    // MARK: Šta to znači

    /// Jedan red ispod polja. Kad nema šta da kaže, prazan je, a mesto ostaje.
    var note: String {
        let bars = self.bars
        let known = bars.compactMap(\.value)
        if let bar = picked {
            guard choice.range == .week else { return bar.name }
            guard let value = bar.value, known.count >= 3 else { return bar.name }
            if metric == .walk, value == 0 { return L("Dan bez šetnje od 20 minuta.") }
            if value == known.max(), value != known.min() { return metric == .sleep ? L("Najduža noć u nedelji.") : L("Najviše u ovih 7 dana.") }
            if value == known.min(), value != known.max() { return metric == .sleep ? L("Najkraća noć u nedelji.") : L("Najmanje u ovih 7 dana.") }
            return compare(value, to: known)
        }
        if showsPlan, let plan {
            let kg = { (value: Double) in Fmt.number(value, digits: 1) }
            switch plan.state {
            case .early: return L("Prerano je za ocenu tempa.")
            case .unmeasured(let days): return L("Nema merenja \(days) dana, pa se tempo ne zna.")
            case .onPlan: return L("Tempo je po planu.")
            case .behind(let gap): return L("Iza plana \(kg(gap)) kg.")
            case .ahead(let gap): return L("Ispred plana \(kg(gap)) kg.")
            case .reached: return L("Cilj je dostignut.")
            case .expired: return L("Rok je prošao.")
            case .noGoal, .holding, .drifted: return ""
            }
        }
        switch choice.range {
        case .week:
            guard let value = bars.last?.value, known.count >= 3 else { return "" }
            return compare(value, to: known)
        case .month, .long:
            guard let first = bars.first(where: { $0.value != nil })?.value, let last = bars.last(where: { $0.value != nil })?.value,
                  known.count >= 2 else { return "" }
            return L("Od prve do poslednje nedelje: \(withUnit(signed(last - first))).")
        }
    }

    private func compare(_ value: Double, to known: [Double]) -> String {
        let gap = value - known.reduce(0, +) / Double(known.count)
        let limit = 0.5 * pow(10, -Double(metric.digits))
        if abs(gap) < limit { return L("U proseku nedelje.") }
        let text = withUnit(Fmt.number(abs(gap), digits: metric.digits))
        return gap > 0 ? L("\(text) iznad proseka nedelje.") : L("\(text) ispod proseka nedelje.")
    }

    // MARK: Izvor

    /// Ko je izmerio i kada, u dnu kartice.
    var source: (symbol: String, text: String) {
        switch metric {
        case .weight:
            let fromHealth = health.weightLatestDate.map { $0.timeIntervalSince1970 >= UserDefaults.standard.double(forKey: WeightSync.dateKey) } ?? false
            if fromHealth { return ("heart", L("Apple Health, \(metric.when(day))")) }
            return ("person.fill", day == nil ? L("Iz tvog profila") : L("Tvoj unos, \(metric.when(day))"))
        case .sleep:
            // Izabrana noć pokazuje svoje sate, a ne sinoćne.
            let shown = (choice.range == .week ? picked?.from : nil) ?? day.map { calendar.startOfDay(for: $0) } ?? today
            guard let night = health.nights[shown] else { return ("heart", L("Apple Health")) }
            let hours = Fmt.time(night.start) + "–" + Fmt.time(night.end)
            return night.fromWatch ? ("applewatch", L("Sat, \(hours)")) : ("heart", L("Apple Health, \(hours)"))
        case .restingHR:
            return ("heart", L("Apple Health, prosek dana"))
        case .walk:
            return ("figure.walk", L("Šetnje od bar 20 minuta, po koracima"))
        case .steps, .burn:
            return ("heart", L("Apple Health"))
        }
    }

    func spoken(_ bar: DepthBar) -> String {
        if let value = bar.value { return bar.name + ": " + metric.textWithUnit(value) }
        if let target = bar.target { return bar.name + ": " + L("plan \(Fmt.number(target, digits: 1)) kg") }
        return bar.name + ": " + L("nema podatka")
    }
}

/// Sedam crtica ispod broja na kockici: oblik nedelje pre nego što se kockica otvori. Današnja je tamna.
struct TileTrace: View {
    let week: [DayValue]
    let startsAtZero: Bool

    var body: some View {
        let values = week.compactMap(\.value)
        let top = values.max() ?? 0
        let low = startsAtZero ? 0 : values.min() ?? 0
        let span = max(top - low, 0.0001)
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(week) { day in
                let isToday = day.id == week.last?.id
                Capsule()
                    .fill(Theme.ink.opacity(isToday && day.value != nil ? 1 : 0.22))
                    .frame(width: 4, height: day.value.map { 3 + 9 * CGFloat(($0 - low) / span) } ?? 2)
            }
        }
        .frame(height: 12, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// Izbor opsega u otvorenoj kartici. Izabrani je taman, kao i svaki drugi izbor u aplikaciji.
struct RangePicker: View {
    @Binding var choice: DepthChoice
    /// Treći opseg se zove po onome što pokazuje: „Plan“ ili „13 nedelja“.
    let third: String
    let fill: Color

    var body: some View {
        HStack(spacing: 0) {
            ForEach(DepthRange.allCases, id: \.self) { range in
                let on = choice.range == range
                Button {
                    guard !on else { return }
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.25)) { choice = DepthChoice(range: range) }
                } label: {
                    Text(title(range))
                        .font(.app(.action))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Theme.ground : Theme.ink)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(Capsule().fill(on ? Theme.ink : Theme.ink.opacity(0)))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .background(Capsule().fill(fill))
    }

    private func title(_ range: DepthRange) -> String {
        switch range {
        case .week: return L("7 dana")
        case .month: return L("4 nedelje")
        case .long: return third
        }
    }
}

/// Stubići otvorene kartice. Dodir na stubić bira to razdoblje, a ponovni dodir vraća pregled celog opsega.
/// Nedelja koja tek dolazi je isprekidan okvir do težine po planu; crtica preko prošle pokazuje gde je plan bio.
struct DepthBars: View {
    let bars: [DepthBar]
    let metric: Metric
    let barColor: Color
    @Binding var pick: Int?
    let spoken: (DepthBar) -> String

    private let area: CGFloat = 56

    var body: some View {
        let dense = bars.count > 7
        let known = bars.compactMap(\.value) + bars.compactMap(\.target)
        let top = known.max() ?? 0
        let low = known.min() ?? 0
        let base = metric.startsAtZero ? 0 : max(0, low - max((top - low) * 0.5, 1))
        let span = max(top - base, 0.0001)
        let height = { (value: Double) -> CGFloat in max(6, area * CGFloat(min(1, max(0, (value - base) / span)))) }

        HStack(alignment: .bottom, spacing: dense ? 3 : Space.row) {
            ForEach(bars) { bar in
                let hot = pick == bar.id || (pick == nil && bar.isCurrent)
                Button {
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.2)) { pick = pick == bar.id ? nil : bar.id }
                } label: {
                    VStack(spacing: 4) {
                        Text(valueText(bar, hot: hot, dense: dense))
                            .font(.app(.micro))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(dense ? 1 : 0.6)
                            .fixedSize(horizontal: dense, vertical: false)
                            .frame(width: dense ? 0 : nil)
                        ZStack(alignment: .bottom) {
                            if let value = bar.value {
                                if value == 0, metric.startsAtZero {
                                    // Dan bez šetnje: niska bleda crta, da se vidi da je dan tu.
                                    Capsule().fill(Theme.ink.opacity(hot ? 1 : 0.18)).frame(height: 3)
                                } else {
                                    RoundedRectangle(cornerRadius: Radius.bar, style: .continuous)
                                        .fill(hot ? Theme.ink : barColor)
                                        .frame(height: height(value))
                                }
                                if let target = bar.target, !hot {
                                    Capsule().fill(Theme.ink).frame(height: 2).offset(y: 1 - height(target))
                                }
                            } else if let target = bar.target {
                                RoundedRectangle(cornerRadius: Radius.bar, style: .continuous)
                                    .strokeBorder(Theme.ink.opacity(hot ? 1 : 0.4), style: StrokeStyle(lineWidth: hot ? 2 : 1.5, dash: hot ? [] : [3, 3]))
                                    .frame(height: height(target))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: area, alignment: .bottom)
                        Text(bar.label.isEmpty ? " " : bar.label)
                            .font(.app(.captionStrong))
                            .foregroundStyle(hot || bar.isCurrent ? Theme.ink : Theme.muted)
                            .lineLimit(1)
                            .fixedSize(horizontal: dense, vertical: false)
                            .frame(width: dense ? 0 : nil)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spoken(bar))
                .accessibilityAddTraits(pick == bar.id ? .isSelected : [])
            }
        }
        .frame(height: area + 40, alignment: .bottom)
    }

    /// Iznad stubića. Kad ih je trinaest, broj stoji samo iznad izabranog ili današnjeg.
    private func valueText(_ bar: DepthBar, hot: Bool, dense: Bool) -> String {
        if dense, !hot { return " " }
        if let value = bar.value { return metric.text(value) }
        if hot, let target = bar.target { return metric.text(target) }
        return " "
    }
}
