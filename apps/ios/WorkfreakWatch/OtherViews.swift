import SwiftUI

/// Jedan broj sa ikonom: puls, kalorije ili serije.
private struct MetricRow: View {
    let symbol: String
    let tint: Color
    let value: String
    let unit: String
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 24, height: 24)
                .background(Circle().fill(tint))
            Text(value)
                .font(.system(size: 20, weight: .heavy))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(unit)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.suggestionMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 28)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value) \(unit)")
    }
}

/// Bez dozvole ili kad drugi trening preuzme sat.
private struct NoHealthRow: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.slash.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.accent)
            Text(text)
                .font(.system(size: 13, weight: .bold))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 28)
        .accessibilityElement(children: .combine)
    }
}

/// Spisak vežbi današnjeg treninga. Dodir bira vežbu koja se radi sledeća, a gotovu otvara da se vidi ili ispravi.
struct ExerciseListView: View {
    let store: WatchStore
    var onPick: () -> Void

    private struct Opened: Identifiable { let id: Int }
    @State private var opened: Opened?

    var body: some View {
        List(store.slots, id: \.self) { slot in
            let item = store.exercise(slot)
            let isCurrent = store.current == slot
            Button {
                if store.finished(slot) {
                    opened = Opened(id: slot)
                } else {
                    store.picked = slot
                    onPick()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: store.finished(slot) ? "checkmark" : (isCurrent ? "play.fill" : "circle"))
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(store.finished(slot) || isCurrent ? Theme.ink : Theme.navIdle)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(store.finished(slot) ? Theme.sage : (isCurrent ? Theme.accent : Color.clear)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name)
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        Text("\(store.done(slot)) / \(item.setCount) · \(item.loadLabel(store.next(slot).kg))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.navIdle)
                    }
                }
            }
            .accessibilityLabel(L("\(item.name), urađeno \(store.done(slot)) od \(item.setCount)"))
        }
        .sheet(item: $opened) { ExerciseSheet(store: store, slot: $0.id) }
    }
}

/// Vreme, puls i kalorije, pa pauziranje i kraj treninga.
struct ControlsView: View {
    let workout: WorkoutManager
    /// Otvara pregled; trening se tek tamo završava.
    var onFinish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                ElapsedText(workout: workout, size: 38)
                if workout.withoutHealth {
                    NoHealthRow(text: L("Puls se ne meri"))
                } else {
                    MetricRow(symbol: "heart.fill", tint: Theme.peach, value: WatchFmt.pulse(workout.heartRate), unit: L("otk/min"), label: L("Puls"))
                    MetricRow(symbol: "flame.fill", tint: Theme.butter, value: String(Int(workout.energy.rounded())), unit: "kcal", label: L("Aktivne kalorije"))
                }
            }
            .padding(.horizontal, 8)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                control(workout.paused ? "play.fill" : "pause.fill", ink: Theme.ground, fill: Theme.darkTile, label: workout.paused ? L("Nastavi trening") : L("Pauziraj trening")) {
                    workout.togglePause()
                }
                control("flag.checkered", ink: Theme.ink, fill: Theme.accent, label: L("Završi trening"), action: onFinish)
            }
        }
        .padding(.horizontal, 4)
    }

    private func control(_ symbol: String, ink: Color, fill: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .heavy))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Capsule().fill(fill))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Kraj treninga: šta je urađeno, pa tek onda upis. Otvara se sam posle poslednje serije.
struct FinishView: View {
    let store: WatchStore
    let workout: WorkoutManager
    let backSymbol: String
    let backLabel: String
    var onBack: () -> Void

    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.type.name)
                    .font(.system(size: 16, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                MetricRow(symbol: "checkmark", tint: Theme.sage, value: "\(store.totalDone) / \(store.totalSets)", unit: L("serije"), label: L("Serije"))
                if workout.finish == .failed {
                    Text(L("Upis u Health nije uspeo. Serije su sačuvane."))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                } else if workout.canSave {
                    MetricRow(symbol: "heart.fill", tint: Theme.peach, value: WatchFmt.pulse(workout.averageHeart), unit: L("prosek"), label: L("Puls"))
                    MetricRow(symbol: "flame.fill", tint: Theme.butter, value: String(Int(workout.energy.rounded())), unit: "kcal", label: L("Aktivne kalorije"))
                } else {
                    NoHealthRow(text: L("Bez upisa u Health"))
                }
            }
            .padding(.horizontal, 8)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if workout.finish == .none {
                    small(backSymbol, backLabel, action: onBack)
                    if workout.canSave {
                        small("trash", L("Ne upisuj u Health")) { asking = true }
                    }
                }
                Button {
                    if workout.finish == .failed { workout.close() } else { Task { await workout.end() } }
                } label: {
                    Group {
                        if workout.finish == .saving {
                            ProgressView()
                                .tint(Theme.ink)
                        } else {
                            Image(systemName: "checkmark")
                                .font(.system(size: 22, weight: .heavy))
                                .foregroundStyle(Theme.ink)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(.plain)
                .disabled(workout.finish == .saving)
                .accessibilityLabel(workout.finish == .failed ? L("Zatvori") : L("Sačuvaj trening"))
            }
        }
        .padding(.horizontal, 4)
        .confirmationDialog(L("Trening se ne upisuje u Health. Serije ostaju."), isPresented: $asking, titleVisibility: .visible) {
            Button(L("Ne upisuj"), role: .destructive) { workout.discard() }
        }
    }

    private func small(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.ground)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.darkTile))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
