import CoreTransferable
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import WidgetKit

/// Brisanje svega što aplikacija zna o korisniku, osim onoga u Apple Health-u.
enum DataErase {
    /// Ovo ostaje. Oznaka prvog pokretanja: skida je `ContentView` tek kad se Nalog zatvori, jer se početni ekran ne diže preko njega.
    /// Stanje veze sa satom („watch.“): bez njega bi sat vratio obrisane serije, a sadržaj mu čisti `WatchLink.erase`.
    private static func stays(_ key: String) -> Bool {
        key == "onboarding.v2.done" || key.hasPrefix("watch.")
    }

    /// Nalog na serveru se briše pre ovoga, dok telefon još ima token.
    @MainActor
    static func erasePhone(_ context: ModelContext) {
        // Prvo pristanak: prekida zahteve u toku, da zakasneli odgovor ne upiše nešto posle brisanja.
        AssistantConsent.withdraw()
        FamilyServer.round += 1
        // Zapis po zapis: grupno brisanje ne javlja ekranima promenu, pa bi vidžet zadržao obrisane brojeve.
        ((try? context.fetch(FetchDescriptor<Meal>())) ?? []).forEach(context.delete)
        ((try? context.fetch(FetchDescriptor<ExerciseLog>())) ?? []).forEach(context.delete)
        try? context.save()
        LiftBook.shared.invalidate()
        TrainingBook.shared.removeAll()
        ChatArchive.removeAll()
        AssistantMemory.shared.removeAll()
        WeekPacts.shared.removeAll()
        HabitStore.shared.removeAll()
        // Navike i trening vidžeti dobiju prazne čim se promene, a termini tek posle novog čitanja kalendara.
        GlanceStore.save(SlotGlance?.none, SlotGlance.key)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.day)
        Reminders.disable()
        // Isporučeno obaveštenje nosi naziv navike.
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        KeychainStore.deleteToken()
        KeychainStore.deleteKey()
        AgentSync.shared.links.forEach { AgentSync.shared.forget($0.id) }
        AppLanguage.shared.chosen = nil

        // Profil, ciljevi, pristanak, predlozi i podešavanja. Ključ po ključ, da ekrani odmah vide promenu.
        let defaults = UserDefaults.standard
        let saved = Bundle.main.bundleIdentifier.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
        for key in saved.keys where !stays(key) {
            defaults.removeObject(forKey: key)
        }
        // Na kraju, da sat dobije već prazno stanje.
        WatchLink.shared.erase()
    }
}

/// Sve što je na telefonu, kao čitljiv JSON. API ključ i token se ne izvoze.
struct DataExport: Transferable {
    let container: ModelContainer

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try await $0.json() }
            .suggestedFileName("workfreak.json")
    }

    private struct File: Encodable {
        struct Profile: Encodable {
            var weightKg: Double, targetKg: Double, heightCm: Int, sex: String, birthYear: Int?, lifting: String?, weeks: Int
            var keepsWeight: Bool, withDoctor: Bool, wakeUp: String?, trainingTime: String?
            var kcalGoal: Int, proteinGoal: Int
            var planStart: Date?, planStartKg: Double?
        }

        struct AgentRow: Encodable {
            var computer: String, connected: Date
            var canWrite: Bool, sharesHealth: Bool
            var actions: [AgentLink.Deed]
        }

        struct MealRow: Encodable {
            var date: Date, name: String
            var kcal: Int, protein: Int, carbs: Int, fat: Int
            var fromPhoto: Bool
        }

        struct ExerciseRow: Encodable {
            var day: Date, type: String, exercise: String, setsDone: Int
            /// Kilaža i ponavljanja po seriji, na primer „100.0x5;102.5x4“.
            var sets: String
        }

        var exported = Date.now
        var profile: Profile
        var meals: [MealRow]
        var training: [ExerciseRow]
        /// Treninzi i vežbe koje je korisnik sastavio.
        var ownTraining: OwnTraining
        var habits: HabitStore.Book
        var notes: [MemoryNote]
        /// Prihvaćene promene po nedeljama.
        var weekPacts: [WeekPacts.Pact]
        /// Razgovori po danu.
        var conversations: [String: [StoredChatItem]]
        var assistantConsent: Date?
        /// Firma na koju se pristanak odnosi.
        var assistantCompany: String?
        var agents: [AgentRow]
        var serverName: String?
        var remindersOn: Bool
        var language: String
    }

    @MainActor
    func json() throws -> Data {
        let context = container.mainContext
        let defaults = UserDefaults.standard
        let file = try File(
            profile: .init(
                weightKg: Plan.startWeight,
                targetKg: Plan.targetWeight,
                heightCm: defaults.object(forKey: "profile.height") as? Int ?? Plan.Defaults.height,
                sex: Plan.sex,
                birthYear: defaults.object(forKey: "profile.birthYear") as? Int,
                lifting: defaults.string(forKey: Lifts.Level.key),
                weeks: Plan.weeks,
                keepsWeight: Plan.maintains,
                withDoctor: Plan.withDoctor,
                wakeUp: DayPlan.wake.map(Habit.clock),
                trainingTime: DayPlan.training?.rawValue,
                kcalGoal: Plan.kcalGoal,
                proteinGoal: Plan.proteinGoal,
                planStart: PlanProgress.began,
                planStartKg: PlanProgress.beganKg
            ),
            meals: context.fetch(FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.date)])).map {
                .init(date: $0.date, name: $0.name, kcal: $0.kcal, protein: $0.protein, carbs: $0.carbs, fat: $0.fat, fromPhoto: $0.fromPhoto)
            },
            training: context.fetch(FetchDescriptor<ExerciseLog>(sortBy: [SortDescriptor(\.day), SortDescriptor(\.slot)])).map {
                .init(day: $0.day, type: $0.type, exercise: $0.exercise, setsDone: $0.setsDone, sets: $0.detail)
            },
            ownTraining: TrainingBook.shared.own,
            habits: HabitStore.shared.book,
            notes: AssistantMemory.shared.notes,
            weekPacts: WeekPacts.shared.list,
            conversations: ChatArchive.all(),
            assistantConsent: AssistantConsent.date(for: AssistantConsent.company),
            assistantCompany: AssistantConsent.given ? AssistantConsent.company.name : nil,
            agents: AgentSync.shared.links.map { .init(computer: $0.name, connected: $0.connected, canWrite: $0.canWrite, sharesHealth: $0.sharesHealth, actions: $0.deeds) },
            serverName: FamilyServer.memberName,
            remindersOn: defaults.bool(forKey: "reminders.on"),
            language: AppLanguage.shared.current.rawValue
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }
}
