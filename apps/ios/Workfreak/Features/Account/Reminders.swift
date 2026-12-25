import Foundation
import UserNotifications

/// Tri dnevna podsetnika koje pravi sam telefon. Tišina je posle 23:00.
enum Reminders {
    private struct Item {
        let id: String
        let hour: Int
        let minute: Int
        let title: String
        let body: String
    }

    private static let items: [Item] = [
        Item(id: "workfreak.jutro", hour: 9, minute: 30, title: "Plan za danas", body: "Koraci, trening, 2.300 kcal. Kreni od šetnje pre posla."),
        Item(id: "workfreak.unos", hour: 15, minute: 0, title: "Unos", body: "Upiši šta si jeo do sada. Ono što nije upisano, ne možeš da vodiš."),
        Item(id: "workfreak.vece", hour: 22, minute: 30, title: "Ekrani se gase u 23:00", body: "Zatvori dan i idi na spavanje. Sutra se plan nastavlja."),
    ]

    /// Traži dozvolu i zakazuje podsetnike. Vraća false ako dozvola nije data.
    static func enable() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }
        disable()
        for item in items {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            var time = DateComponents()
            time.hour = item.hour
            time.minute = item.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
            try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
        return true
    }

    static func disable() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: items.map(\.id))
    }
}
