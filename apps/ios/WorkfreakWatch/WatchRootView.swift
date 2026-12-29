import SwiftUI
import WatchKit

/// Koren aplikacije na satu: pre treninga izbor i početak, tokom treninga stranice koje se listaju.
struct WatchRootView: View {
    let store: WatchStore
    let workout: WorkoutManager
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if workout.active {
                ActiveView(store: store, workout: workout)
            } else {
                StartView(store: store, workout: workout)
            }
        }
        .animation(.snappy(duration: 0.3), value: workout.active)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.rollOverIfNeeded() }
        }
    }
}

/// Pre treninga: šta se danas radi, koliko je urađeno i dugme za početak.
struct StartView: View {
    let store: WatchStore
    let workout: WorkoutManager
    @State private var choosing = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Button {
                    choosing = true
                } label: {
                    HStack(spacing: 6) {
                        Text(store.type.name)
                            .font(.system(size: 17, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Theme.ground)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(Capsule().fill(Theme.darkTile))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Šta radiš danas: \(store.type.name). Promeni."))

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(store.totalDone)")
                        .font(.system(size: 30, weight: .heavy))
                        .contentTransition(.numericText())
                    Text("/ \(store.totalSets)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.navIdle)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Theme.navIdle)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Urađeno \(store.totalDone) od \(store.totalSets) serija"))

                Spacer(minLength: 0)

                Button {
                    Task { await workout.start() }
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Počni trening"))
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            .sheet(isPresented: $choosing) {
                List(TrainingPlan.types) { item in
                    Button {
                        store.choose(item)
                        choosing = false
                    } label: {
                        HStack {
                            Text(item.name)
                                .font(.system(size: 16, weight: .bold))
                            Spacer()
                            if item.key == store.type.key {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Tokom treninga: levo upravljanje, u sredini serija ili pauza, desno spisak vežbi. Na kraju pregled.
struct ActiveView: View {
    enum Tab: Hashable {
        case controls, main, list
    }

    let store: WatchStore
    let workout: WorkoutManager
    @State private var tab: Tab = .main
    /// Otvoren pregled pre nego što su sve serije gotove.
    @State private var finishing = false

    var body: some View {
        NavigationStack {
            Group {
                if finishing || store.allDone || workout.finish != .none {
                    finish
                } else {
                    pages
                }
            }
            .toolbar {
                // Uz sat na vrhu, da ne zauzima red. Upravljanje ima svoje, veće vreme.
                ToolbarItem(placement: .topBarLeading) {
                    if tab != .controls || finishing || store.allDone {
                        ElapsedText(workout: workout, size: 15)
                    }
                }
            }
        }
    }

    private var pages: some View {
        TabView(selection: $tab) {
            ControlsView(workout: workout) {
                workout.skipRest()
                withAnimation(.snappy(duration: 0.3)) { finishing = true }
            }
            .tag(Tab.controls)
            Group {
                if workout.restUntil != nil {
                    RestView(store: store, workout: workout)
                } else if let slot = store.current {
                    SetView(store: store, workout: workout, slot: slot, visible: tab == .main)
                        // Nova vežba ili serija sa telefona je nov prikaz: krunica kreće od nule.
                        .id(slot)
                }
            }
            .animation(.snappy(duration: 0.3), value: workout.restUntil != nil)
            .tag(Tab.main)
            ExerciseListView(store: store) {
                workout.skipRest()
                withAnimation { tab = .main }
            }
            .tag(Tab.list)
        }
        .tabViewStyle(.page)
    }

    /// Ako su sve serije gotove, nazad znači vratiti poslednju; inače samo zatvoriti pregled.
    @ViewBuilder private var finish: some View {
        let undo = store.allDone
        FinishView(
            store: store, workout: workout,
            backSymbol: undo ? "arrow.uturn.backward" : "chevron.left",
            backLabel: undo ? L("Vrati poslednju seriju") : L("Nazad")
        ) {
            withAnimation(.snappy(duration: 0.3)) {
                if undo, let slot = store.undoable { store.undoSet(slot) }
                tab = .main
                finishing = false
            }
        }
    }
}

/// Satovi od 40 i 41 mm: isti raspored, a crteži i brojevi manji.
enum WatchSize {
    static let compact = WKInterfaceDevice.current().screenBounds.width < 180
}

/// Vreme kao 18:42, ili 1:05:20 posle jednog sata.
enum WatchFmt {
    static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return "\(hours):" + String(format: "%02d:%02d", minutes, seconds)
        }
        return "\(minutes):" + String(format: "%02d", seconds)
    }

    static func pulse(_ value: Double?) -> String {
        value.map { String(Int($0.rounded())) } ?? "–"
    }
}

/// Proteklo vreme treninga; osvežava se svake sekunde, a dok je trening pauziran stoji.
struct ElapsedText: View {
    let workout: WorkoutManager
    var size: CGFloat = 16

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            Text(WatchFmt.clock(workout.elapsed(at: timeline.date)))
                .font(.system(size: size, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(Theme.accent)
        }
        .accessibilityLabel(L("Vreme treninga"))
    }
}

/// Puls sa srcem. Kad merenja nema, stoji crtica.
struct PulseLabel: View {
    let workout: WorkoutManager
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "heart.fill")
                .font(.system(size: (size * 0.72).rounded(), weight: .bold))
                .foregroundStyle(Theme.accent)
            Text(WatchFmt.pulse(workout.heartRate))
                .font(.system(size: size, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(workout.heartRate == nil ? L("Puls se ne meri") : L("Puls \(WatchFmt.pulse(workout.heartRate))"))
    }
}
