import SwiftUI

/// Jedan događaj na liniji dana: buđenje, obrok, trening, šetnja, ono što sledi ili leganje.
struct LineEvent: Identifiable, Equatable {
    enum Kind {
        case wake, meal, training, walk
        /// Predlog za ono što sledi. Nema svoje vreme: stoji ispred crte „sada“.
        case next
        case bed
    }

    let id: String
    let kind: Kind
    let start: Date
    /// Kraj, za ono što traje.
    var end: Date?
    /// Veći obrok je veći krug.
    var big = false
    /// Vreme i vrsta, u redu iznad naziva.
    let head: String
    let name: String
    var facts = ""

    var symbol: String? {
        switch kind {
        case .meal: return "fork.knife"
        case .training: return "dumbbell.fill"
        case .walk: return "figure.walk"
        case .next: return "sparkles"
        case .wake, .bed: return nil
        }
    }
}

/// Šta je na liniji i od kada do kada ona ide.
struct DayLineData: Equatable {
    var events: [LineEvent]
    var from: Date
    var to: Date
    var now: Date

    /// Poslednje što se desilo; od njega kreće pregled događaja u razvijenoj kartici. Leganje je cilj, a ne događaj, pa se ne računa ni kad mu vreme prođe.
    var latest: String? {
        (events.last { $0.start <= now && $0.kind != .next && $0.kind != .bed } ?? events.first)?.id
    }

    var spoken: String {
        let parts = events.map { $0.head.replacingOccurrences(of: " · ", with: " ") }
        return L("Linija dana") + ": " + (parts + [L("sada je \(Fmt.time(now))")]).joined(separator: ", ")
    }

    /// Ceo sat pre prvog događaja do celog sata posle poslednjeg. Bez vremena leganja linija pokriva šesnaest sati.
    static func make(events: [LineEvent], now: Date, wake: Date?, bounds: Range<Date>) -> DayLineData {
        let calendar = Calendar.current
        let sorted = events.sorted { $0.start < $1.start }
        let hour = { (date: Date) in calendar.dateInterval(of: .hour, for: date)?.start ?? date }
        let first = ([now, wake] + sorted.map { Optional($0.start) }).compactMap { $0 }.min() ?? now
        let from = hour(first)
        var last = sorted.map { $0.end ?? $0.start }.max() ?? now
        last = max(last, now.addingTimeInterval(2 * 3600))
        if !sorted.contains(where: { $0.kind == .bed }) { last = max(last, from.addingTimeInterval(16 * 3600)) }
        last = min(last, max(bounds.upperBound, now.addingTimeInterval(3600)))
        let to = hour(last.addingTimeInterval(3599))
        return DayLineData(events: sorted, from: from, to: max(to, from.addingTimeInterval(3600)), now: now)
    }
}

/// Linija dana u gornjoj kartici: šta se desilo, gde je „sada“ i šta sledi. Puna linija je prošlo, isprekidana je ono što tek dolazi.
/// Ne prima dodir: cela kartica se razvija, a u njoj se kroz događaje ide strelicama.
struct DayLine: View {
    let data: DayLineData
    /// Događaj izabran u razvijenoj kartici.
    var picked: String?

    /// Mesto za sunce i mesec na krajevima.
    private let inset: CGFloat = 20
    private let lineY: CGFloat = 23
    static let height: CGFloat = 48

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let left = inset, right = max(inset + 1, width - inset)
            let span = max(1, data.to.timeIntervalSince(data.from))
            let place = { (date: Date) -> CGFloat in
                left + (right - left) * CGFloat(min(1, max(0, date.timeIntervalSince(data.from) / span)))
            }
            let nowX = place(data.now)

            ZStack(alignment: .topLeading) {
                Image(systemName: "sun.max")
                    .font(.symbol(11, .bold))
                    .position(x: 7, y: lineY)
                Image(systemName: "moon")
                    .font(.symbol(11, .bold))
                    .position(x: width - 7, y: lineY)

                Capsule().fill(Theme.ink)
                    .frame(width: max(0, nowX - left), height: 2)
                    .position(x: (left + nowX) / 2, y: lineY)
                Path { path in
                    path.move(to: CGPoint(x: nowX, y: lineY))
                    path.addLine(to: CGPoint(x: right, y: lineY))
                }
                .stroke(Theme.ink.opacity(0.4), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 5]))

                // Uveče „sledi“ i leganje stanu na isto mesto: tada ostaje samo „sledi“, a mesec na kraju već kaže da dolazi noć.
                let nextX = data.events.first { $0.kind == .next }.map { place($0.start) }
                ForEach(data.events) { event in
                    let at = place(event.start)
                    if !(event.kind == .bed && picked != event.id && nextX.map { abs(at - $0) < 14 } == true) {
                        mark(event, at: at, end: event.end.map(place))
                    }
                }
                ForEach(glyphs(place), id: \.id) { glyph in
                    Image(systemName: glyph.symbol)
                        .font(.symbol(9, .bold))
                        .position(x: glyph.x, y: 6)
                }

                Capsule().fill(Theme.ink)
                    .frame(width: 2, height: 20)
                    .position(x: nowX, y: lineY)

                // Vremena na krajevima se sklone kad bi ih „sada“ prekrilo.
                Text(Fmt.time(data.from))
                    .foregroundStyle(Theme.peachInk)
                    .opacity(nowX < 64 ? 0 : 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                Text(Fmt.time(data.to))
                    .foregroundStyle(Theme.peachInk)
                    .opacity(nowX > width - 64 ? 0 : 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                Text(Fmt.time(data.now))
                    .bold()
                    .position(x: min(max(nowX, 18), width - 18), y: Self.height - 7)
            }
            .font(.app(.micro))
            .monospacedDigit()
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(data.spoken)
    }

    @ViewBuilder
    private func mark(_ event: LineEvent, at: CGFloat, end: CGFloat?) -> some View {
        let on = picked == event.id
        switch event.kind {
        case .meal:
            let size: CGFloat = event.big ? 12 : 10
            Circle().fill(Theme.ink)
                .frame(width: size, height: size)
                .overlay { ring(Circle(), on: on) }
                .position(x: at, y: lineY)
        case .training, .walk:
            let width = max(6, (end ?? at) - at)
            Capsule().fill(Theme.ink)
                .frame(width: width, height: event.kind == .training ? 10 : 6)
                .overlay { ring(Capsule(), on: on) }
                .position(x: at + width / 2, y: lineY)
        case .wake:
            Circle().fill(Theme.ink)
                .frame(width: 6, height: 6)
                .overlay { ring(Circle(), on: on) }
                .position(x: at, y: lineY)
        case .next, .bed:
            // Prazan krug: još se nije desilo.
            let size: CGFloat = event.kind == .next ? 12 : 8
            Circle().fill(Theme.peach)
                .overlay { Circle().strokeBorder(Theme.ink, lineWidth: 2) }
                .frame(width: size, height: size)
                .overlay { ring(Circle(), on: on) }
                .position(x: at, y: lineY)
        }
    }

    /// Prsten oko izabranog događaja.
    private func ring(_ shape: some Shape, on: Bool) -> some View {
        shape
            .stroke(Theme.ink, lineWidth: 2)
            .padding(-4)
            .opacity(on ? 1 : 0)
    }

    /// Znak iznad događaja. Kad su dva preblizu, ostaje prvi.
    private func glyphs(_ place: (Date) -> CGFloat) -> [(id: String, symbol: String, x: CGFloat)] {
        var result: [(id: String, symbol: String, x: CGFloat)] = []
        for event in data.events {
            guard let symbol = event.symbol else { continue }
            var x = place(event.start)
            if let end = event.end { x += max(6, place(end) - x) / 2 }
            if let last = result.last, x - last.x < 13 { continue }
            result.append((event.id, symbol, x))
        }
        return result
    }
}

/// Jedan događaj sa linije, u razvijenoj kartici. Strelice idu na prethodni i sledeći, a linija iznad pokazuje koji je.
struct EventStrip: View {
    let events: [LineEvent]
    @Binding var picked: String?

    var body: some View {
        let index = events.firstIndex { $0.id == picked } ?? 0
        let event = events[index]
        HStack(spacing: 0) {
            step("chevron.left", L("Prethodni događaj"), to: index - 1)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    if event.kind == .next {
                        Image(systemName: "sparkles")
                            .font(.symbol(10, .bold))
                    }
                    Text(event.head)
                        .font(.app(.captionStrong))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(Theme.peachInk)
                Text(event.name)
                    .font(.app(.value))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                // Red ostaje i kad je prazan, da kartica ne menja visinu od događaja do događaja.
                Text(event.facts.isEmpty ? " " : event.facts)
                    .font(.app(.label))
                    .foregroundStyle(Theme.peachInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            step("chevron.right", L("Sledeći događaj"), to: index + 1)
        }
        .frame(minHeight: 68)
        .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.peachSoft))
    }

    private func step(_ symbol: String, _ label: String, to index: Int) -> some View {
        let can = events.indices.contains(index)
        return Button {
            Haptics.select()
            withAnimation(.snappy(duration: 0.2)) { picked = events[index].id }
        } label: {
            Image(systemName: symbol)
                .font(.symbol(14, .bold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!can)
        .opacity(can ? 1 : 0.3)
        .accessibilityLabel(label)
    }
}
