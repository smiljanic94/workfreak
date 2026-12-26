import SwiftUI

/// Stranica Raspored: okvir dana iz plana, današnji sastanci i slobodni termini.
struct ScheduleView: View {
    let calendar: CalendarStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                frame
                eventsSection
                if calendar.status == .ready {
                    freeSection
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .underFloatingHeader()
        .refreshable { await calendar.load(askIfNeeded: false) }
    }

    // MARK: Okvir dana

    private var frame: some View {
        HStack(spacing: 6) {
            anchor(symbol: "sunrise", title: L("Ustajanje"), value: "08:00–09:30", tint: Theme.butter)
            anchor(symbol: "dumbbell", title: L("Trening"), value: L("pre posla"), tint: Theme.sage)
            anchor(symbol: "moon", title: L("Ekrani"), value: L("do \(Evening.clock)"), tint: Theme.lilac)
        }
    }

    private func anchor(symbol: String, title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                // Ikone nisu iste visine; stalna visina drži sve tri pločice jednakim.
                .frame(height: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.peachInk)
                Text(value)
                    .font(.system(size: 14, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(tint))
        .accessibilityElement(children: .combine)
    }

    // MARK: Sastanci

    @ViewBuilder
    private var eventsSection: some View {
        sectionTitle(L("Danas u kalendaru"))
        switch calendar.status {
        case .unknown:
            VStack(alignment: .leading, spacing: 10) {
                Text(L("Da vidiš sastanke i slobodne termine, dozvoli čitanje kalendara. Aplikacija ga samo čita, a asistent dobija jedino kad si zauzet, bez naziva sastanaka."))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                Button {
                    Task { await calendar.load(askIfNeeded: true) }
                } label: {
                    Text(L("Dozvoli kalendar"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ground)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 46)
                        .background(Capsule().fill(Theme.ink))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
        case .denied:
            note(L("Čitanje kalendara nije dozvoljeno. Uključi ga u Settings → Workfreak → Calendars."))
        case .ready:
            if calendar.events.isEmpty {
                note(L("Nema sastanaka danas."))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(calendar.events.enumerated()), id: \.element.id) { index, event in
                        if index > 0 {
                            Rectangle()
                                .fill(Theme.ground)
                                .frame(height: 1)
                                .padding(.horizontal, 14)
                        }
                        row(event)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
            }
        }
    }

    private func row(_ event: DayEvent) -> some View {
        let now = Date.now
        let past = event.end < now
        let live = event.start <= now && event.end >= now && !event.allDay
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(event.allDay ? L("Ceo dan") : Fmt.time(event.start))
                    .font(.system(size: 15, weight: .heavy))
                if !event.allDay {
                    Text(Fmt.time(event.end))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(width: 62, alignment: .leading)
            Text(event.title)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2)
            Spacer(minLength: 0)
            if live {
                Text(L("sada"))
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.peach))
            }
        }
        .foregroundStyle(past ? Theme.navIdle : Theme.ink)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Slobodno

    @ViewBuilder
    private var freeSection: some View {
        sectionTitle(L("Slobodno do \(Habit.clock(Evening.slotsEnd))"))
        let slots = calendar.freeSlots
        if slots.isEmpty {
            note(L("Nema slobodnog termina dužeg od 45 minuta."))
        } else {
            VStack(spacing: 6) {
                ForEach(slots) { slot in
                    HStack {
                        Text(Fmt.time(slot.start) + "–" + Fmt.time(slot.end))
                            .font(.system(size: 15, weight: .heavy))
                        Spacer(minLength: 8)
                        Text(duration(slot.minutes))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.peachInk)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.sage))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func duration(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15))
            .foregroundStyle(Theme.muted)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Theme.muted)
            .padding(.top, 4)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}
