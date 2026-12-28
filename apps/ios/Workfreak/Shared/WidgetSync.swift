import SwiftData
import SwiftUI
import WidgetKit

/// Nevidljivi pratilac: kad se promeni unos, cilj, trening, navika ili jezik, vidžeti dobijaju novo stanje.
struct WidgetSync: View {
    @Query(filter: Meal.recent) private var meals: [Meal]
    @Query(filter: ExerciseLog.today) private var logs: [ExerciseLog]
    @AppStorage("plan.kcal") private var goal = Plan.Defaults.kcal
    @AppStorage("plan.protein") private var proteinGoal = Plan.Defaults.protein
    @AppStorage("training.type") private var typeKey = "donji"
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let day = self.day
        let training = self.training
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: day, initial: true) { _, day in send(day) }
            .onChange(of: training, initial: true) { _, training in send(training) }
            // Naziv i broj serija sopstvene vežbe vidžet čita iz spiska treninga, a ne iz stanja.
            .onChange(of: TrainingBook.shared.own) { _, _ in WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.training) }
            // Vidžetu ide i naziv navike, a on se menja sa jezikom.
            .onChange(of: AppLanguage.shared.current, initial: true) { _, _ in HabitStore.shared.sync() }
            // Povratak u aplikaciju, možda u novom danu ili posle odgovora na vidžetu.
            .onChange(of: phase) { _, phase in
                guard phase == .active else { return }
                send(day.at(.now))
                send(training.at(.now))
                HabitStore.shared.sync()
            }
    }

    private var day: DaySnapshot {
        let today = meals.eatenToday
        return DaySnapshot(
            day: FoodDay.start(of: .now).timeIntervalSince1970,
            eaten: today.totalKcal,
            goal: goal,
            protein: today.totalProtein,
            proteinGoal: proteinGoal,
            language: AppLanguage.shared.current.rawValue
        )
    }

    /// Kilaža je ona koju nudi i stranica Trening: kao u prošloj seriji, inače kao prošli put, inače iz plana.
    private var training: TrainingGlance {
        let today = Calendar.current.startOfDay(for: .now)
        let type = TrainingPlan.type(typeKey)
        let mine = logs.filter { $0.day == today && $0.type == type.key }
        let rows = type.list.indices.map { slot in mine.first { $0.slot == slot } }
        let items = zip(rows, type.list).map { TrainingPlan.exercise($0?.exercise ?? $1) }
        let start = { (item: Exercise) in Lifts.startKg(item, last: LiftBook.shared.sessions(item.key, before: today, in: context).last) }
        let kg = zip(rows, items).map { row, item in row?.entries.compactMap { $0 }.last?.kg ?? start(item) }
        return TrainingGlance(
            day: today.timeIntervalSince1970,
            type: type.key,
            exercises: items.map(\.key),
            done: zip(rows, items).map { min($0?.setsDone ?? 0, $1.setCount) },
            kg: kg,
            plan: type.list,
            planKg: type.list.indices.map { items[$0].key == type.list[$0] ? kg[$0] : start(TrainingPlan.exercise(type.list[$0])) }
        )
    }

    private func send(_ day: DaySnapshot) {
        let old = DaySnapshot.read()
        guard day != old else { return }
        day.save()
        if day.language == old?.language {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.intake)
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.day)
        } else {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func send(_ training: TrainingGlance) {
        guard training != GlanceStore.read(TrainingGlance.self, TrainingGlance.key) else { return }
        GlanceStore.save(training, TrainingGlance.key)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.training)
    }
}
