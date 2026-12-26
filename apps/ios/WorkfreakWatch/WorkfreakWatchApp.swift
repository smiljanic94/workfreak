import SwiftUI

/// Workfreak na satu: današnji trening, seriju po seriju, sa pulsom i pauzama.
@main
struct WorkfreakWatchApp: App {
    @State private var store = WatchStore()
    @State private var workout = WorkoutManager()

    var body: some Scene {
        WindowGroup {
            WatchRootView(store: store, workout: workout)
        }
    }
}
