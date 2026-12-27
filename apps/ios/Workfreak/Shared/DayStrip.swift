import SwiftUI

/// Koliko unazad se upis dodaje, menja i briše rukom.
enum PastDays {
    static let back = 7

    /// Dani koji mogu da se menjaju, od najstarijeg do današnjeg. `today` je početak današnjeg dana.
    static func days(to today: Date) -> [Date] {
        (0...back).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }
    }

    /// Izabrani dan dok još može da se menja, inače današnji.
    static func day(_ picked: Date?, today: Date) -> Date {
        guard let picked, days(to: today).contains(picked) else { return today }
        return picked
    }

    /// „petak, 25. decembar“
    static func name(_ day: Date) -> String {
        day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Fmt.locale))
    }

    /// „pet, 25. dec“, gde za ceo naziv nema mesta.
    static func short(_ day: Date) -> String {
        day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Fmt.locale))
    }
}

/// Današnji dan i sedam pre njega. Tačka ispod broja znači da za taj dan ima upisa.
struct DayStrip: View {
    let today: Date
    /// `nil` je današnji dan.
    @Binding var picked: Date?
    let filled: Set<Date>

    var body: some View {
        let selected = PastDays.day(picked, today: today)
        HStack(spacing: 0) {
            ForEach(PastDays.days(to: today), id: \.self) { day in
                let on = day == selected
                Button {
                    guard !on else { return }
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.25)) { picked = day == today ? nil : day }
                } label: {
                    VStack(spacing: 1) {
                        Text(Fmt.dayLetter(day))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(on ? Theme.ground.opacity(0.75) : Theme.muted)
                        Text("\(Calendar.current.component(.day, from: day))")
                            .font(.system(size: 15, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(on ? Theme.ground : Theme.ink)
                        Circle()
                            .fill(filled.contains(day) ? (on ? Theme.ground : Theme.ink) : .clear)
                            .frame(width: 4, height: 4)
                    }
                    .frame(width: 38, height: 48)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? Theme.ink : .clear))
                    // Današnji dan se vidi i kad je izabran neki raniji.
                    .overlay {
                        if day == today, !on {
                            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day == today ? L("Danas") : PastDays.name(day))
                .accessibilityValue(filled.contains(day) ? L("ima upisa") : L("nema upisa"))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Stranica se vraća na današnji dan čim se napusti ili kad se aplikacija skloni, da novi upis ne ode u pogrešan dan.
private struct BackToToday: ViewModifier {
    @Binding var picked: Date?
    @Environment(\.pageVisible) private var visible
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onChange(of: visible) { _, visible in if !visible { picked = nil } }
            .onChange(of: phase) { _, phase in if phase == .background { picked = nil } }
    }
}

extension View {
    func backToToday(_ picked: Binding<Date?>) -> some View { modifier(BackToToday(picked: picked)) }
}
