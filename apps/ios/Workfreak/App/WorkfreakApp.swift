import SwiftData
import SwiftUI

@main
struct WorkfreakApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Meal.self, ExerciseLog.self])
    }
}
