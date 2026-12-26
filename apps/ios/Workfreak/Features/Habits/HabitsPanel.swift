import SwiftUI

/// Izbor navika: najviše tri, svako svoje. Otvara se sa početne i iz Naloga.
struct HabitsPanel: View {
    /// Navika koja se odmah otvara za izmenu.
    var focus: UUID?

    @State private var editing: UUID?
    /// Koja strana spiska se vidi: navike koje se smanjuju ili one koje se održavaju.
    @State private var side: Habit.Side = .reduce
    /// Izabrana nova navika dok su sva tri mesta zauzeta: pita se koju menja.
    @State private var wanted: Habit.Kind?
    @State private var naming = false
    @State private var ownName = ""
    @FocusState private var nameFocused: Bool
    @State private var removed: (habit: Habit, index: Int)?
    @AppStorage("reminders.on") private var remindersOn = false

    private var store: HabitStore { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("\(store.habits.count) / \(HabitStore.limit)")
                    .font(.system(size: 14, weight: .heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(store.isFull ? Theme.peach : Theme.card))
                    .accessibilityLabel(L("Aktivnih navika: \(store.habits.count) od najviše \(HabitStore.limit)"))
                Spacer(minLength: 0)
                settingsRoundButton("arrow.uturn.backward", label: L("Vrati uklonjenu naviku")) {
                    guard let removed else { return }
                    withAnimation(.snappy(duration: 0.25)) {
                        store.restore(removed.habit, at: removed.index)
                        self.removed = nil
                    }
                    Haptics.success()
                }
                .opacity(removed == nil || store.isFull ? 0 : 1)
                .allowsHitTesting(removed != nil && !store.isFull)
                .accessibilityHidden(removed == nil || store.isFull)
            }

            ForEach(store.habits) { habit in
                active(habit)
                    .transition(.opacity)
            }

            picker
        }
        .foregroundStyle(Theme.ink)
        .onAppear {
            editing = focus
            if let habit = focus.flatMap(store.find) { side = habit.side }
        }
    }

    // MARK: Izabrane

    private func active(_ habit: Habit) -> some View {
        let open = editing == habit.id && wanted == nil
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: habit.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(habit.tint))
                VStack(alignment: .leading, spacing: 1) {
                    Text(habit.name)
                        .font(.system(size: 16, weight: .heavy))
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: habit.side.symbol)
                            .font(.system(size: 10, weight: .black))
                            .accessibilityHidden(true)
                        Text(habit.rule)
                            .font(.system(size: 13))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if habit.isAuto {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 10))
                                .accessibilityLabel(L("Prati se samo, iz Apple Health-a"))
                        }
                    }
                    .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                if wanted != nil {
                    Button {
                        replace(habit)
                    } label: {
                        Label(L("Zameni"), systemImage: "arrow.left.arrow.right")
                            .font(.system(size: 14, weight: .heavy))
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(Capsule().fill(Theme.accent))
                    }
                    .buttonStyle(.plain)
                } else {
                    DetailRoundButton(symbol: open ? "checkmark" : "slider.horizontal.3", label: open ? L("Gotovo sa izmenom") : L("Izmeni"), active: open, fill: Theme.ground) {
                        Haptics.select()
                        withAnimation(.snappy(duration: 0.25)) {
                            editing = open ? nil : habit.id
                            side = habit.side
                        }
                    }
                    DetailRoundButton(symbol: "xmark", label: L("Ukloni naviku \(habit.name)"), fill: Theme.ground) {
                        Haptics.warning()
                        withAnimation(.snappy(duration: 0.25)) {
                            removed = (habit, store.habits.firstIndex(of: habit) ?? 0)
                            store.remove(habit.id)
                        }
                    }
                }
            }
            if open {
                editor(habit)
                    .transition(.opacity)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 12, y: 7))
        .overlay {
            if wanted != nil {
                RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2)
            }
        }
        .clipped()
    }

    @ViewBuilder
    private func editor(_ habit: Habit) -> some View {
        if habit.kind == .bed {
            StepTile(label: L("Leganje"), value: Habit.clock(habit.bedMinute), unit: L("najkasnije")) {
                change(habit) { $0.bedMinute = max(20 * 60, $0.bedMinute - 15) }
            } more: {
                change(habit) { $0.bedMinute = min(27 * 60, $0.bedMinute + 15) }
            }
        } else {
            StepTile(label: habit.isKeep ? L("Najmanje") : L("Granica"), value: "\(habit.limit)", unit: habit.isKeep ? L("najmanje puta nedeljno") : L("najviše puta nedeljno")) {
                change(habit) { $0.limit = max($0.limits.lowerBound, $0.limit - 1) }
            } more: {
                change(habit) { $0.limit = min($0.limits.upperBound, $0.limit + 1) }
            }
            // Ono što broji Health nema podsetnik: dok je aplikacija zatvorena, ne zna se da li je već urađeno.
            if !habit.isAuto {
                reminder(habit)
            }
        }
    }

    @ViewBuilder
    private func reminder(_ habit: Habit) -> some View {
        // Podsetnik: samo dani koje korisnik označi. Bez označenog dana ne stiže ništa.
        HStack(spacing: 0) {
            Image(systemName: habit.riskDays.isEmpty ? "bell.slash" : "bell.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(habit.riskDays.isEmpty ? Theme.muted : Theme.ink)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30)
                .accessibilityLabel(habit.isKeep ? L("Podsetnik") : L("Podsetnik za teške dane"))
            ForEach(1...7, id: \.self) { day in
                let on = habit.riskDays.contains(day)
                Button {
                    Haptics.select()
                    change(habit) { item in
                        if on { item.riskDays.removeAll { $0 == day } } else { item.riskDays = (item.riskDays + [day]).sorted() }
                    }
                    if !on, !remindersOn {
                        Task { remindersOn = await Reminders.enable() }
                    }
                } label: {
                    Text(Fmt.dayLetter(HabitStore.week.date(byAdding: .day, value: day - 1, to: HabitStore.weekStart(.now)) ?? .now))
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(on ? Theme.card : Theme.ink)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(on ? Theme.ink : Theme.ground))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.dayName(day))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        if !habit.riskDays.isEmpty {
            StepTile(label: L("Podsetnik"), value: Habit.clock(habit.riskMinute), unit: L("tim danima")) {
                change(habit) { $0.riskMinute = max(8 * 60, $0.riskMinute - 30) }
            } more: {
                change(habit) { $0.riskMinute = min(22 * 60 + 30, $0.riskMinute + 30) }
            }
            .transition(.opacity)
        }
    }

    private static func dayName(_ day: Int) -> String {
        let date = HabitStore.week.date(byAdding: .day, value: day - 1, to: HabitStore.weekStart(.now)) ?? .now
        return date.formatted(.dateTime.weekday(.wide).locale(Fmt.locale))
    }

    private func change(_ habit: Habit, _ edit: (inout Habit) -> Void) {
        guard var now = store.find(habit.id) else { return }
        edit(&now)
        withAnimation(.snappy(duration: 0.25)) { store.update(now) }
    }

    // MARK: Izbor

    private var picker: some View {
        settingsCard {
            VStack(spacing: 10) {
                sides
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(Habit.Kind.all(side), id: \.self) { kind in
                        pick(kind)
                    }
                }
                if naming {
                    HStack(spacing: 8) {
                        TextField(side == .keep ? L("Na primer: čitanje") : L("Na primer: kafa posle 16h"), text: $ownName)
                            .font(.system(size: 16, weight: .semibold))
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit(addOwn)
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .background(Capsule().fill(Theme.ground))
                        Button(action: addOwn) {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .bold))
                                .frame(width: 48, height: 48)
                                .background(Circle().fill(Theme.accent))
                        }
                        .buttonStyle(.plain)
                        .disabled(ownName.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel(L("Dodaj"))
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    /// Dve strane spiska. Obe imaju dva reda, pa se visina pri promeni ne menja.
    private var sides: some View {
        HStack(spacing: 3) {
            ForEach(Habit.Side.allCases, id: \.self) { item in
                let on = side == item
                Button {
                    guard !on else { return }
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.25)) {
                        side = item
                        wanted = nil
                        naming = false
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 14, weight: .black))
                        Text(item.name)
                            .font(.system(size: 15, weight: .heavy))
                    }
                    .foregroundStyle(on ? Theme.card : Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(on ? Theme.ink : .clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.ground))
    }

    private func pick(_ kind: Habit.Kind) -> some View {
        let taken = kind != .custom && store.habits.contains { $0.kind == kind }
        let asked = wanted == kind || (kind == .custom && naming)
        return Button {
            tap(kind, taken: taken)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: kind == .custom ? "plus" : kind.symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(height: 24)
                Text(kind.name)
                    .font(.system(size: 11.5, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 76)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(taken ? Habit(kind: kind, limit: 0).tint : Theme.ground))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(taken ? Theme.ink : (asked ? Theme.accent : .clear), lineWidth: 2)
            }
            // Srce: ovu naviku Health broji sam.
            .overlay(alignment: .topTrailing) {
                if kind.isAuto {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.muted)
                        .padding(9)
                        .accessibilityLabel(L("Prati se samo, iz Apple Health-a"))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(taken ? .isSelected : [])
    }

    private func tap(_ kind: Habit.Kind, taken: Bool) {
        Haptics.select()
        withAnimation(.snappy(duration: 0.25)) {
            if taken {
                // Već je izabrana: dodir otvara njenu izmenu, a ne briše je.
                editing = store.habits.first { $0.kind == kind }?.id
                wanted = nil
            } else if store.isFull {
                wanted = wanted == kind ? nil : kind
                naming = false
            } else if kind == .custom {
                naming.toggle()
                nameFocused = naming
            } else {
                editing = store.add(kind)?.id
                naming = false
            }
        }
    }

    private func addOwn() {
        guard let habit = store.add(.custom, title: ownName, side: side) else { return }
        Haptics.success()
        withAnimation(.snappy(duration: 0.25)) {
            ownName = ""
            naming = false
            nameFocused = false
            editing = habit.id
        }
    }

    private func replace(_ habit: Habit) {
        guard let kind = wanted else { return }
        Haptics.success()
        withAnimation(.snappy(duration: 0.25)) {
            store.remove(habit.id)
            wanted = nil
            if kind == .custom {
                naming = true
                nameFocused = true
            } else {
                editing = store.add(kind)?.id
            }
        }
    }
}
