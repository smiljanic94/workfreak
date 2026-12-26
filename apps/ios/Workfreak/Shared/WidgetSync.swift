import SwiftData
import SwiftUI
import WidgetKit

/// Nevidljivi pratilac: kad se promeni unos, cilj ili jezik, vidžet dobija nove zbirove.
struct WidgetSync: View {
    @Query(filter: Meal.recent) private var meals: [Meal]
    @AppStorage("plan.kcal") private var goal = 2300
    @AppStorage("plan.protein") private var proteinGoal = 200
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let today = meals.eatenToday
        let day = DaySnapshot(
            day: Calendar.current.startOfDay(for: .now).timeIntervalSince1970,
            eaten: today.totalKcal,
            goal: goal,
            protein: today.totalProtein,
            proteinGoal: proteinGoal,
            language: AppLanguage.shared.current.rawValue
        )
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: day, initial: true) { _, day in send(day) }
            // Povratak u aplikaciju, možda u novom danu.
            .onChange(of: phase) { _, phase in
                if phase == .active { send(day.at(.now)) }
            }
    }

    private func send(_ day: DaySnapshot) {
        guard day != DaySnapshot.read() else { return }
        day.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
