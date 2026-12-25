import EventKit
import Foundation
import Observation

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
                    title: event.title ?? "Bez naziva",
                    start: event.startDate,
                    end: event.endDate,
                    allDay: event.isAllDay
                )
            }
            .sorted { $0.start < $1.start }
        status = .ready
    }

    /// Slobodni termini od sada do 23:00, duži od 45 minuta.
    var freeSlots: [FreeSlot] {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: Date.now)
        guard let open = calendar.date(byAdding: .hour, value: 8, to: dayStart),
              let close = calendar.date(byAdding: .hour, value: 23, to: dayStart)
        else { return [] }
        var cursor = max(open, Date.now)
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

    /// Zauzeti termini bez naziva: jedino što od kalendara ide asistentu.
    var busyLine: String? {
        guard status == .ready else { return nil }
        let timed = events.filter { !$0.allDay }
        if timed.isEmpty { return "Kalendar danas: nema sastanaka." }
        return "Zauzeti termini danas: " + timed.map { Fmt.time($0.start) + "–" + Fmt.time($0.end) }.joined(separator: ", ") + "."
    }
}
