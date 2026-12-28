import SwiftUI
import WatchKit

/// Serija koja se sada radi: figura, kilaža i ponavljanja. Krunica menja podvučen broj. Dodir bira koji je to
/// i umesto pulsa pokazuje minus i plus, za ruke koje nisu na krunici.
/// Veliko dugme upisuje seriju i pokreće pauzu.
struct SetView: View {
    let store: WatchStore
    let workout: WorkoutManager
    let slot: Int
    /// Da li je ova stranica na ekranu; krunica tada pripada njoj.
    let visible: Bool

    @State private var showing = false
    @State private var editing = false
    @State private var crown = 0.0
    @State private var turned = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 6) {
            card
            HStack(spacing: 6) {
                if editing {
                    step("minus", L("\(fieldName): manje"), by: -1)
                    step("plus", L("\(fieldName): više"), by: 1)
                } else if !workout.withoutHealth {
                    // Najvažniji broj tokom treninga posle kilaže, pa se čita iz daljine.
                    PulseLabel(workout: workout, size: WatchSize.compact ? 22 : 25)
                        .frame(width: WatchSize.compact ? 68 : 78)
                }
                Button(action: complete) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Serija gotova"))
            }
        }
        .padding(.horizontal, 4)
        .focusable()
        .focused($focused)
        .digitalCrownRotation($crown, from: -10000, through: 10000, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .digitalCrownAccessory(.hidden)
        .onChange(of: crown) { _, value in
            // Krunica broji korake od početka, a menja se samo za razliku: tako prelazak na drugi broj ne pomera ništa.
            let step = Int(value.rounded())
            guard step != turned else { return }
            store.adjust(slot, by: step - turned)
            turned = step
        }
        .onAppear { focused = visible }
        .onChange(of: visible) { _, now in focused = now }
        .sheet(isPresented: $showing, onDismiss: { focused = visible }) {
            ExerciseSheet(store: store, slot: slot)
        }
    }

    private var card: some View {
        let item = store.exercise(slot)
        let entry = store.next(slot)
        let field = store.field(slot)
        return VStack(spacing: 0) {
            Button { showing = true } label: {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 14, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.muted)
                }
                .frame(minHeight: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("\(item.name). Prikaži vežbu i zamene."))

            HStack(alignment: .lastTextBaseline, spacing: 4) {
                FigureView(key: item.figure)
                    .frame(width: WatchSize.compact ? 40 : 54, height: WatchSize.compact ? 34 : 46)
                number(
                    (item.isBodyweight ? "+" : "") + Fmt.kilos(entry.kg), unit: item.isPair ? "2 × kg" : "kg",
                    label: L("Kilaža"), .kg, chosen: field == .kg
                )
                .frame(maxWidth: .infinity)
                number(
                    "\(entry.reps)", unit: item.repUnit.isEmpty ? L("pon.") : item.repUnit,
                    label: item.repUnit.isEmpty ? L("Ponavljanja") : L("Dužina serije"), .reps, chosen: field == .reps
                )
                .frame(width: WatchSize.compact ? 34 : 40)
            }
            .frame(maxHeight: .infinity)

            SetBar(done: store.done(slot), total: item.setCount)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 12)
        .padding(.top, 5)
        .padding(.bottom, 11)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.peach))
    }

    private func number(_ value: String, unit: String, label: String, _ field: WatchStore.Field, chosen: Bool) -> some View {
        Button {
            WKInterfaceDevice.current().play(.click)
            withAnimation(.snappy(duration: 0.2)) {
                // Drugi dodir na isti broj sklanja minus i plus.
                editing = !(editing && chosen)
                store.choose(field, slot)
            }
            focused = true
        } label: {
            VStack(spacing: 4) {
                Text(value)
                    .font(.system(size: WatchSize.compact ? 22 : 26, weight: .heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .overlay(alignment: .bottom) {
                        Capsule()
                            .fill(chosen ? Theme.accent : .clear)
                            .frame(height: 3)
                            .offset(y: 1)
                    }
                Text(unit)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.peachInk)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(value) \(unit)")
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityAdjustableAction { direction in
            store.choose(field, slot)
            store.adjust(slot, by: direction == .increment ? 1 : -1)
        }
    }

    private var fieldName: String {
        if store.field(slot) == .kg { return L("Kilaža") }
        return store.exercise(slot).repUnit.isEmpty ? L("Ponavljanja") : L("Dužina serije")
    }

    private func step(_ symbol: String, _ label: String, by steps: Int) -> some View {
        Button {
            WKInterfaceDevice.current().play(.click)
            withAnimation(.snappy(duration: 0.15)) { store.adjust(slot, by: steps) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(Theme.ground)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.darkTile))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    /// Pauza po zahtevnosti vežbe: teže vežbe traže duži odmor.
    static func rest(_ item: Exercise) -> TimeInterval {
        switch item.demand {
        case 3: return 150
        case 2: return 105
        default: return 75
        }
    }

    private func complete() {
        let item = store.exercise(slot)
        let last = store.completeSet(slot)
        WKInterfaceDevice.current().play(last ? .success : .click)
        // Posle poslednje serije celog treninga pauze nema.
        if !store.allDone {
            workout.startRest(seconds: Self.rest(item))
        }
    }
}

/// Serije kao crtice: pune su urađene, narandžasta je na redu.
struct SetBar: View {
    let done: Int
    let total: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index < done ? Theme.ink : (index == done ? Theme.accent : Theme.ink.opacity(0.15)))
                    .frame(height: 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Serija \(min(done + 1, total)) od \(total)"))
    }
}

/// Pauza između serija: koliko je ostalo i šta sledi. Kraj se oseti na ruci, a deset sekundi ranije najava.
struct RestView: View {
    let store: WatchStore
    let workout: WorkoutManager

    var body: some View {
        VStack(spacing: 7) {
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let left = max(0, workout.restUntil?.timeIntervalSince(timeline.date) ?? 0)
                let part = workout.restTotal > 0 ? min(1, left / workout.restTotal) : 0
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(WatchFmt.clock(left.rounded(.up)))
                            .font(.system(size: WatchSize.compact ? 36 : 42, weight: .heavy))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .accessibilityLabel(L("Pauza, još \(Int(left.rounded(.up))) sekundi"))
                        Spacer(minLength: 4)
                        if !workout.withoutHealth {
                            PulseLabel(workout: workout, size: WatchSize.compact ? 22 : 25)
                        }
                    }
                    .frame(height: 38)
                    GeometryReader { box in
                        Capsule().fill(Theme.darkTile)
                        Capsule().fill(Theme.accent)
                            .frame(width: max(6, box.size.width * part))
                            .animation(.linear(duration: 0.25), value: part)
                    }
                    .frame(height: 6)
                    .accessibilityHidden(true)
                }
                .padding(.horizontal, 8)
            }

            if let slot = store.current {
                upcoming(slot)
            }

            HStack(spacing: 6) {
                action("arrow.uturn.backward", L("Vrati poslednju seriju")) {
                    guard let slot = store.undoable else { return }
                    store.undoSet(slot)
                    workout.skipRest()
                }
                Button {
                    WKInterfaceDevice.current().play(.click)
                    workout.extendRest(by: 30)
                } label: {
                    Text(verbatim: "+30")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(Theme.ground)
                        .frame(maxWidth: .infinity)
                        .frame(height: WatchSize.compact ? 40 : 44)
                        .background(Capsule().fill(Theme.darkTile))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Produži pauzu 30 sekundi"))
                action("forward.fill", L("Preskoči pauzu"), bright: true) { workout.skipRest() }
            }
        }
        .padding(.horizontal, 4)
    }

    private func upcoming(_ slot: Int) -> some View {
        let item = store.exercise(slot)
        let entry = store.next(slot)
        return HStack(spacing: 8) {
            // Na najmanjem satu ime vežbe je važnije od crteža.
            if !WatchSize.compact {
                FigureView(key: item.figure)
                    .frame(width: 40, height: 34)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(verbatim: "\(store.done(slot) + 1)/\(item.setCount)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.peachInk)
                }
                Text(entry.label(item))
                    .font(.system(size: 15, weight: .heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, WatchSize.compact ? 12 : 8)
        .padding(.trailing, 12)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.sage))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Sledi: \(item.name), serija \(store.done(slot) + 1) od \(item.setCount), \(entry.label(item))"))
    }

    private func action(_ symbol: String, _ label: String, bright: Bool = false, run: @escaping () -> Void) -> some View {
        Button {
            WKInterfaceDevice.current().play(.click)
            run()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(bright ? Theme.ink : Theme.ground)
                .frame(maxWidth: .infinity)
                .frame(height: WatchSize.compact ? 40 : 44)
                .background(Capsule().fill(bright ? Color.white : Theme.darkTile))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Vežba izbliza: pokret, urađene serije i zamene, za kad je sprava zauzeta.
struct ExerciseSheet: View {
    let store: WatchStore
    let slot: Int
    @Environment(\.dismiss) private var dismiss
    /// Zamena koja bi obrisala urađene serije, dok se ne potvrdi.
    @State private var pending: String?

    var body: some View {
        let item = store.exercise(slot)
        let done = store.entries(slot)
        ScrollView {
            VStack(spacing: 6) {
                VStack(spacing: 2) {
                    FigureView(key: item.figure)
                        .frame(height: 78)
                    Text(item.name)
                        .font(.system(size: 14, weight: .heavy))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.peach))

                if !done.isEmpty { log(item, done) }

                ForEach(store.swaps(slot), id: \.self) { key in
                    option(TrainingPlan.exercise(key), needsConsent: !done.isEmpty)
                }
            }
            .padding(.horizontal, 4)
        }
        .confirmationDialog(L("Urađene serije ove vežbe se brišu."), isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button(L("Zameni"), role: .destructive) {
                if let pending { swap(to: pending) }
            }
        }
    }

    private func log(_ item: Exercise, _ done: [SetEntry?]) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(done.enumerated()), id: \.offset) { index, entry in
                    HStack(spacing: 6) {
                        Text(verbatim: "\(index + 1)")
                            .foregroundStyle(Theme.peachInk)
                        Text(entry?.label(item) ?? "✓")
                    }
                    .font(.system(size: 14, weight: .heavy))
                    .monospacedDigit()
                }
            }
            Spacer(minLength: 0)
            Button {
                WKInterfaceDevice.current().play(.click)
                store.undoSet(slot)
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Vrati poslednju seriju"))
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.sage))
    }

    private func option(_ item: Exercise, needsConsent: Bool) -> some View {
        Button {
            if needsConsent { pending = item.key } else { swap(to: item.key) }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.system(size: 14, weight: .heavy))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(item.prescription + " · " + TrainingBook.shared.load(item))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.suggestionMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.suggestionMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.darkTile))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("Zameni sa: \(item.name), \(item.prescription), \(TrainingBook.shared.load(item)), zahtevnost \(item.demandName)"))
    }

    private func swap(to key: String) {
        WKInterfaceDevice.current().play(.success)
        store.swap(slot, to: key)
        dismiss()
    }
}
