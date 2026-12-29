import EventKit
import Foundation
import Observation
import WidgetKit

/// Jedan događaj iz kalendara za danas.
struct DayEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
}

/// Slobodan termin između obaveza.
struct FreeSlot: Identifiable {
    let start: Date
    let end: Date
    var id: Date { start }
    var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
}

/// Čita današnje događaje iz kalendara na telefonu. Ništa ne upisuje.
@MainActor
@Observable
final class CalendarStore {
    enum Status {
        case unknown, denied, ready
    }

    var status: Status = .unknown
    var events: [DayEvent] = []

    private let store = EKEventStore()

    nonisolated init() {}

    func load(askIfNeeded: Bool) async {
        defer { publish() }
        #if DEBUG
        await TestUser.ready()
        #endif
        let current = EKEventStore.authorizationStatus(for: .event)
        if current == .notDetermined {
            guard askIfNeeded else {
                status = .unknown
                return
            }
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            guard granted else {
                status = .denied
                return
            }
        } else if current != .fullAccess {
            status = .denied
            return
        }

        let dayStart = Calendar.current.startOfDay(for: Date.now)
        let dayEnd = dayStart.addingTimeInterval(86_400)
        let predicate = store.predicateForEvents(withStart: dayStart, end: dayEnd, calendars: nil)
        events = store.events(matching: predicate)
            .map { event in
                DayEvent(
                    id: (event.eventIdentifier ?? UUID().uuidString) + "-\(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? L("Bez naziva"),
                    start: event.startDate,
                    end: event.endDate,
                    allDay: event.isAllDay
                )
            }
            .sorted { $0.start < $1.start }
        status = .ready
    }

    /// Promenilo se vreme gašenja ekrana, a sa njim i kraj termina. Bez ranije ostavljenih termina ne radi ništa,
    /// da ih brisanje svih podataka ne bi vratilo.
    func eveningChanged() {
        guard status == .ready, GlanceStore.read(SlotGlance.self, SlotGlance.key) != nil else { return }
        publish()
    }

    /// Ostavlja vidžetu današnje slobodne termine: samo vremena, bez naziva. Bez dozvole ne ostavlja ništa.
    private func publish() {
        let glance = status == .ready ? SlotGlance(
            day: Calendar.current.startOfDay(for: .now).timeIntervalSince1970,
            slots: slots(after: .distantPast).map { .init(start: $0.start.timeIntervalSince1970, end: $0.end.timeIntervalSince1970) }
        ) : nil
        guard glance != GlanceStore.read(SlotGlance.self, SlotGlance.key) else { return }
        GlanceStore.save(glance, SlotGlance.key)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.day)
    }

    /// Slobodni termini od sada do gašenja ekrana, najkasnije do 23:00, duži od 45 minuta.
    var freeSlots: [FreeSlot] { slots(after: .now) }

    private func slots(after now: Date) -> [FreeSlot] {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: Date.now)
        guard let open = calendar.date(byAdding: .hour, value: 8, to: dayStart),
              let close = calendar.date(byAdding: .minute, value: Evening.slotsEnd, to: dayStart)
        else { return [] }
        var cursor = max(open, now)
        var slots: [FreeSlot] = []
        for event in events where !event.allDay && event.end > cursor && event.start < close {
            if event.start.timeIntervalSince(cursor) >= 45 * 60 {
                slots.append(FreeSlot(start: cursor, end: event.start))
            }
            cursor = max(cursor, event.end)
        }
        if close.timeIntervalSince(cursor) >= 45 * 60 {
            slots.append(FreeSlot(start: cursor, end: close))
        }
        return slots
    }

    /// Koliko je danas ukupno zauzeto, u minutima; preklopljeni termini se broje jednom. `nil` kad kalendar nije dozvoljen.
    var busyMinutes: Int? {
        guard status == .ready else { return nil }
        var total = 0.0
        var cursor = Date.distantPast
        for event in events where !event.allDay {
            let start = max(event.start, cursor)
            total += max(0, event.end.timeIntervalSince(start))
            cursor = max(cursor, event.end)
        }
        return Int(total / 60)
    }

    /// Zauzeti i slobodni termini bez naziva: jedino što od kalendara ide asistentu.
    /// Slobodni termini mu trebaju da predloži kada danas može ono što je propušteno.
    var busyLine: String? {
        guard status == .ready else { return nil }
        let timed = events.filter { !$0.allDay }
        let busy = timed.isEmpty
            ? "Kalendar danas: nema sastanaka."
            : "Zauzeti termini danas: " + timed.map { Fmt.time($0.start) + "–" + Fmt.time($0.end) }.joined(separator: ", ") + "."
        let free = freeSlots
        let open = free.isEmpty
            ? "Do \(Habit.clock(Evening.slotsEnd)) danas više nema slobodnog termina dužeg od 45 minuta."
            : "Slobodno danas do \(Habit.clock(Evening.slotsEnd)): " + free.map { Fmt.time($0.start) + "–" + Fmt.time($0.end) }.joined(separator: ", ") + "."
        return busy + " " + open + " Sutrašnji raspored nije poznat."
    }
}
