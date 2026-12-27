import SwiftUI

/// Pregled treninga: vreme, puls, aktivne kalorije i serije.
struct MetricsView: View {
    let store: WatchStore
    let workout: WorkoutManager

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                ElapsedText(workout: workout, size: 34)
                Spacer(minLength: 4)
                Text(store.type.name)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.navIdle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            row(symbol: "heart.fill", tint: Theme.peach, value: WatchFmt.pulse(workout.heartRate), unit: L("otk/min"), label: L("Puls"))
            row(symbol: "flame.fill", tint: Theme.butter, value: workout.withoutHealth ? "–" : String(Int(workout.energy.rounded())), unit: "kcal", label: L("Aktivne kalorije"))
            row(symbol: "checkmark", tint: Theme.sage, value: "\(store.totalDone) / \(store.totalSets)", unit: "", label: L("Serije"))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
    }

    private func row(symbol: String, tint: Color, value: String, unit: String, label: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 26, height: 26)
                .background(Circle().fill(tint))
            Text(value)
                .font(.system(size: 23, weight: .heavy))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(unit)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.navIdle)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value) \(unit)")
    }
}

/// Spisak vežbi današnjeg treninga. Dodir bira vežbu koja se radi sledeća.
struct ExerciseListView: View {
    let store: WatchStore
    var onPick: () -> Void

    var body: some View {
        List(store.slots, id: \.self) { slot in
            let item = store.exercise(slot)
            let isCurrent = store.current == slot
            Button {
                store.picked = slot
                onPick()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: store.finished(slot) ? "checkmark" : (isCurrent ? "play.fill" : "circle"))
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(store.finished(slot) ? Theme.ink : (isCurrent ? Theme.ink : Theme.navIdle))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(store.finished(slot) ? Theme.sage : (isCurrent ? Theme.accent : Color.clear)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name)
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        Text("\(store.done(slot)) / \(item.setCount) · \(TrainingBook.shared.load(item))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.navIdle)
                    }
                }
            }
            .accessibilityLabel(L("\(item.name), urađeno \(store.done(slot)) od \(item.setCount)"))
        }
    }
}

/// Pauziranje i kraj treninga.
struct ControlsView: View {
    let workout: WorkoutManager

    var body: some View {
        VStack(spacing: 10) {
            ElapsedText(workout: workout, size: 22)
            HStack(spacing: 12) {
                control(symbol: workout.paused ? "play.fill" : "pause.fill", fill: Theme.butter, label: workout.paused ? L("Nastavi trening") : L("Pauziraj trening")) {
                    workout.togglePause()
                }
                control(symbol: "xmark", fill: Theme.accent, label: L("Završi trening")) {
                    Task { await workout.end() }
                }
            }
        }
    }

    private func control(symbol: String, fill: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .heavy))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(Theme.ink)
                .frame(width: 64, height: 64)
                .background(Circle().fill(fill))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
