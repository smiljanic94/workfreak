#if os(iOS)
import AppIntents

/// Dodir na dugme navike u vidžetu. Nosi odgovor koji treba da važi, a ne „promeni“, pa dupli dodir ne pravi zbrku.
struct HabitTapIntent: AppIntent {
    static var title: LocalizedStringResource = "Workfreak"
    static var isDiscoverable = false

    @Parameter(title: "Habit") var habit: String
    /// 1 je desilo se, 0 nije, a −1 briše odgovor.
    @Parameter(title: "Answer") var answer: Int

    init() {}

    init(habit: String, answer: Bool?) {
        self.habit = habit
        self.answer = answer.map { $0 ? 1 : 0 } ?? -1
    }

    func perform() async throws -> some IntentResult {
        await HabitAnswer.record(habit, answer < 0 ? nil : answer == 1)
        return .result()
    }
}

/// Sa ovim iOS odgovor izvrši u samoj aplikaciji, u pozadini, pa se odmah otkaže i večerašnji podsetnik.
/// Ako ga ipak izvrši u vidžetu, odgovor čeka da se aplikacija otvori.
@available(iOSApplicationExtension, unavailable)
extension HabitTapIntent: ForegroundContinuableIntent {}
#endif
