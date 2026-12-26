import SwiftUI
import WidgetKit

@main
struct WorkfreakWidgets: WidgetBundle {
    init() {
        // Jezik je onaj iz aplikacije; dok ga nema, važi jezik telefona.
        AppLanguage.shared.chosen = DaySnapshot.read().flatMap { AppLang(rawValue: $0.language) }
    }

    var body: some Widget {
        IntakeWidget()
    }
}

struct IntakeEntry: TimelineEntry {
    let date: Date
    let day: DaySnapshot
}

struct IntakeProvider: TimelineProvider {
    /// Primer za galeriju vidžeta.
    private static let sample = DaySnapshot(day: 0, eaten: 1030, goal: 2300, protein: 96, proteinGoal: 200, language: "sr")

    func placeholder(in context: Context) -> IntakeEntry {
        IntakeEntry(date: .now, day: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (IntakeEntry) -> Void) {
        completion(IntakeEntry(date: .now, day: context.isPreview ? Self.sample : current(.now)))
    }

    /// Aplikacija osvežava vidžet kad se unos promeni; sam od sebe se menja samo u ponoć.
    func getTimeline(in context: Context, completion: @escaping (Timeline<IntakeEntry>) -> Void) {
        AppLanguage.shared.chosen = DaySnapshot.read().flatMap { AppLang(rawValue: $0.language) }
        let now = Date.now
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now.addingTimeInterval(86400)
        completion(Timeline(entries: [
            IntakeEntry(date: now, day: current(now)),
            IntakeEntry(date: midnight, day: current(midnight)),
        ], policy: .after(midnight.addingTimeInterval(3600))))
    }

    private func current(_ date: Date) -> DaySnapshot {
        (DaySnapshot.read() ?? DaySnapshot(day: 0, eaten: 0, goal: 0, protein: 0, proteinGoal: 0, language: "")).at(date)
    }
}

/// Koliko je kalorija i proteina ostalo za danas: na zaključanom i na početnom ekranu.
struct IntakeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "me.workfreak.app.unos", provider: IntakeProvider()) { entry in
            IntakeWidgetView(day: entry.day)
        }
        .configurationDisplayName(L("Ostaje za danas"))
        .description(L("Kalorije i proteini do cilja."))
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct IntakeWidgetView: View {
    let day: DaySnapshot
    @Environment(\.widgetFamily) private var family

    /// Preko cilja piše sa plusom, da se ne pročita kao ostatak.
    private var left: String { day.isEmpty ? "–" : day.left >= 0 ? Fmt.number(day.left) : "+" + Fmt.number(-day.left) }

    private var protein: String { day.isEmpty ? "– g" : "\(day.proteinLeft) g" }

    private var spoken: String {
        guard !day.isEmpty else { return L("Još nema podataka.") }
        let kcal = day.left >= 0 ? L("ostaje \(left) kcal") : L("preko cilja \(Fmt.number(-day.left)) kcal")
        return kcal + ", " + L("proteina još \(day.proteinLeft) g")
    }

    var body: some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: day.fraction) {
                Image(systemName: "flame")
            } currentValueLabel: {
                Text(left)
                    .font(.system(size: 14, weight: .heavy))
                    .minimumScaleFactor(0.6)
            }
            .gaugeStyle(.accessoryCircular)
            .containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: "flame")
                        .font(.system(size: 14, weight: .bold))
                    Text(left)
                        .font(.system(size: 22, weight: .heavy))
                    Text("kcal")
                        .font(.system(size: 13, weight: .semibold))
                }
                HStack(spacing: 4) {
                    Image(systemName: "drop")
                        .font(.system(size: 12, weight: .bold))
                    Text(protein)
                        .font(.system(size: 14, weight: .bold))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(.clear, for: .widget)
        case .accessoryInline:
            Label("\(left) kcal · \(protein)", systemImage: "flame")
                .containerBackground(.clear, for: .widget)
        default:
            small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "flame")
                .font(.system(size: 20, weight: .semibold))
            Spacer(minLength: 0)
            Text(left)
                .font(.system(size: 38, weight: .heavy))
                .tracking(-1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(day.left >= 0 ? L("kcal ostaje") : L("kcal preko cilja"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.peachInk)
            GeometryReader { box in
                Capsule().fill(Color.white.opacity(0.7))
                    .overlay(alignment: .leading) {
                        Capsule().fill(day.left >= 0 ? Theme.ink : Theme.accent).frame(width: max(6, box.size.width * day.fraction))
                    }
            }
            .frame(height: 6)
            .padding(.vertical, 9)
            HStack(spacing: 5) {
                Image(systemName: "drop")
                    .font(.system(size: 13, weight: .bold))
                Text(protein)
                    .font(.system(size: 15, weight: .heavy))
            }
        }
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(Theme.peach, for: .widget)
    }
}
