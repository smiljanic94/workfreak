import SwiftData
import SwiftUI

@main
struct WorkfreakApp: App {
    /// Jedna baza za ekrane i za vezu sa satom, koja upisuje serije i kad stranica Trening nije otvorena.
    private let container: ModelContainer

    init() {
        #if DEBUG
        TestUser.prepare()
        #endif
        PlanProgress.restoreProfile()
        do {
            container = try Database.open()
        } catch {
            fatalError("Baza obroka i treninga nije mogla da se otvori: \(error)")
        }
        #if DEBUG
        TestUser.fill(container)
        #endif
        // Privremeno, samo u probnim verzijama: ključ iz Local.xcconfig povezuje asistenta.
        DevAccess.connect()
        WatchLink.shared.start(container: container)
        NotificationReceiver.shared.start(container: container)
        // Odgovor na naviku sa vidžeta: iOS za njega aplikaciju pokrene u pozadini.
        HabitAnswer.received = { answer in
            HabitStore.shared.sync()
            if answer.value == nil {
                await Reminders.restore(habit: answer.habit)
            } else {
                await Reminders.drop(habit: answer.habit, on: answer.noon)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Sat saznaje za svaku promenu treninga, sa koje god stranice da je nastala.
                .background(WatchSync())
                // Podsetnici prate ono što je upisano, pa se otkažu čim im nestane razlog.
                .background(ReminderSync())
                .background(WidgetSync())
                .background(AgentWatcher())
        }
        .modelContainer(container)
        .backgroundTask(.appRefresh(Reminders.checkID)) {
            await Reminders.check(container: container)
        }
    }
}
