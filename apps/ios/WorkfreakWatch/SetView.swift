import SwiftUI
import WatchKit

/// Serija koja se sada radi: figura vežbe, koja je serija po redu, kilaža i ponavljanja.
/// Veliko dugme upisuje seriju i pokreće pauzu.
struct SetView: View {
    let store: WatchStore
    let workout: WorkoutManager

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                ElapsedText(workout: workout)
                Spacer(minLength: 4)
                PulseLabel(workout: workout)
            }
            .padding(.horizontal, 6)

            if let slot = store.current {
                card(slot)
                HStack(spacing: 8) {
                    Button {
                        store.undoSet(slot)
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.ground)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(Theme.darkTile))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.done(slot) == 0)
                    .opacity(store.done(slot) == 0 ? 0.45 : 1)
                    .accessibilityLabel(L("Vrati poslednju seriju"))

                    Button {
                        complete(slot)
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Serija gotova"))
                }
            } else {
                finished
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 2)
    }

    private func card(_ slot: Int) -> some View {
        let item = store.exercise(slot)
        let done = store.done(slot)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                FigureView(key: item.figure)
                    .frame(width: 58, height: 50)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.system(size: 14, weight: .heavy))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                    HStack(spacing: 3) {
                        // Serije kao tačke: pune su urađene, sledeća je obrubljena.
                        ForEach(0..<item.setCount, id: \.self) { index in
                            Circle()
                                .fill(index < done ? Theme.ink : Theme.ink.opacity(index == done ? 0.35 : 0.15))
                                .frame(width: 7, height: 7)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline) {
                Text(TrainingBook.shared.load(item))
                    .font(.system(size: 19, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                Text("× " + Self.reps(item))
                    .font(.system(size: 22, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.peach))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("\(item.name), serija \(min(done + 1, item.setCount)) od \(item.setCount), \(TrainingBook.shared.load(item)), \(Self.reps(item)) ponavljanja"))
    }

    /// Sve vežbe su gotove.
    private var finished: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .frame(width: 64, height: 64)
                .background(Circle().fill(Theme.sage))
            Text("\(store.totalDone) / \(store.totalSets)")
                .font(.system(size: 20, weight: .heavy))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Sve serije su urađene"))
    }

    /// Ponavljanja iz zapisa „4 × 6–8": deo posle znaka puta.
    static func reps(_ item: Exercise) -> String {
        let parts = item.prescription.split(separator: "×")
        return parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : item.prescription
    }

    /// Pauza po zahtevnosti vežbe: teže vežbe traže duži odmor.
    static func rest(_ item: Exercise) -> TimeInterval {
        switch item.demand {
        case 3: return 150
        case 2: return 105
        default: return 75
        }
    }

    private func complete(_ slot: Int) {
        let item = store.exercise(slot)
        let last = store.completeSet(slot)
        WKInterfaceDevice.current().play(last ? .success : .click)
        // Posle poslednje serije celog treninga pauze nema.
        if !store.allDone {
            workout.startRest(seconds: Self.rest(item), note: TrainingBook.shared.load(item) + " × " + Self.reps(item))
        }
    }
}

/// Pauza između serija: prsten koji se prazni, puls i šta je upravo urađeno. Kraj se oseti na ruci.
struct RestView: View {
    let workout: WorkoutManager

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "pause.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel(L("Pauza"))
                ElapsedText(workout: workout, size: 14)
                Spacer(minLength: 4)
                PulseLabel(workout: workout, size: 14)
            }
            .padding(.horizontal, 6)

            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let left = max(0, workout.restUntil?.timeIntervalSince(timeline.date) ?? 0)
                let part = workout.restTotal > 0 ? left / workout.restTotal : 0
                ZStack {
                    Circle()
                        .stroke(Theme.darkTile, lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: part)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.25), value: part)
                    Text(WatchFmt.clock(left.rounded(.up)))
                        .font(.system(size: 26, weight: .heavy))
                        .monospacedDigit()
                }
                .padding(4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Pauza, još \(Int(left.rounded(.up))) sekundi"))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 8) {
                Label(workout.restNote, systemImage: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.sage))
                    .accessibilityLabel(L("Urađeno: \(workout.restNote)"))

                Button {
                    workout.skipRest()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.ground)
                        .frame(width: 46, height: 44)
                        .background(Capsule().fill(Theme.darkTile))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Preskoči pauzu"))
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 2)
    }
}
