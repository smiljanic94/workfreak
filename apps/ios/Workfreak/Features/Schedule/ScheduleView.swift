import SwiftUI

/// Stranica Raspored: okvir dana iz plana, današnji sastanci i slobodni termini.
struct ScheduleView: View {
    let calendar: CalendarStore

    @AppStorage(DayPlan.wakeKey) private var wake = 0
    @AppStorage(DayPlan.trainingKey) private var training = ""
    @State private var editing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.cards) {
                frame
                eventsSection
                if calendar.status == .ready {
                    freeSection
                }
            }
            .padding(.horizontal, Space.page)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .underFloatingHeader()
        .refreshable { await calendar.load(askIfNeeded: false) }
        .sheet(isPresented: $editing) { DayPlanSheet() }
    }

    // MARK: Okvir dana

    /// Ustajanje i trening unosi korisnik, pa se te dve pločice dodiruju. Ekrani prate naviku leganja.
    private var frame: some View {
        HStack(spacing: 6) {
            Button { edit() } label: {
                anchor(symbol: "sunrise", title: L("Ustajanje"), value: wake > 0 ? Habit.clock(wake) : L("izaberi"), tint: Theme.butter)
            }
            .buttonStyle(.plain)
            Button { edit() } label: {
                anchor(symbol: "dumbbell", title: L("Trening"), value: DayPlan.Training(rawValue: training)?.name ?? L("izaberi"), tint: Theme.sky)
            }
            .buttonStyle(.plain)
            anchor(symbol: "moon", title: L("Ekrani"), value: L("do \(Evening.clock)"), tint: Theme.lilac)
        }
    }

    private func edit() {
        Haptics.tap()
        editing = true
    }

    private func anchor(symbol: String, title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.symbol(17))
                // Ikone nisu iste visine; stalna visina drži sve tri pločice jednakim.
                .frame(height: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.app(.captionStrong))
                    .foregroundStyle(Theme.peachInk)
                Text(value)
                    .font(.app(.action))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(tint))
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
                    .font(.app(.body))
                    .foregroundStyle(Theme.muted)
                Button {
                    Task { await calendar.load(askIfNeeded: true) }
                } label: {
                    Text(L("Dozvoli kalendar"))
                        .font(.app(.value))
                        .foregroundStyle(Theme.ground)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 46)
                        .background(Capsule().fill(Theme.ink))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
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
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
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
                    .font(.app(.value))
                if !event.allDay {
                    Text(Fmt.time(event.end))
                        .font(.app(.caption))
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(width: 62, alignment: .leading)
            Text(event.title)
                .font(.app(.medium))
                .lineLimit(2)
            Spacer(minLength: 0)
            if live {
                Text(L("sada"))
                    .font(.app(.micro))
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
                            .font(.app(.value))
                        Spacer(minLength: 8)
                        Text(duration(slot.minutes))
                            .font(.app(.label))
                            .foregroundStyle(Theme.peachInk)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.sage))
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
            .font(.app(.reading))
            .foregroundStyle(Theme.muted)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.app(.label))
            .foregroundStyle(Theme.muted)
            .padding(.top, 4)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}
