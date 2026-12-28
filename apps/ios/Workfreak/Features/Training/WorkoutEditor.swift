import SwiftData
import SwiftUI

/// Šta uređivač treninga otvara: nov, sopstveni ili kopiju treninga iz plana.
struct WorkoutDraft: Identifiable {
    var key: String
    var name: String
    var list: [String]
    let isNew: Bool
    var id: String { key }

    static var blank: WorkoutDraft { .init(key: OwnTraining.newKey(), name: "", list: [], isNew: true) }

    init(key: String, name: String, list: [String], isNew: Bool) {
        self.key = key
        self.name = name
        self.list = list
        self.isNew = isNew
    }

    /// Sopstveni trening se menja, a od onog iz plana se pravi kopija.
    init(_ type: TrainingType) {
        self.init(key: type.isOwn ? type.key : OwnTraining.newKey(), name: type.name, list: type.order.map { type.list[$0] }, isNew: !type.isOwn)
    }
}

/// Sopstveni trening: naziv i vežbe, redom kojim se rade.
struct WorkoutEditor: View {
    /// Javlja ključ treninga koji treba da ostane izabran; `nil` kad je obrisan.
    var onDone: (String?) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: WorkoutDraft
    @State private var adding = false
    @State private var confirmDelete = false

    init(draft: WorkoutDraft, onDone: @escaping (String?) -> Void) {
        _draft = State(initialValue: draft)
        self.onDone = onDone
    }

    private var name: String { String(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }

    var body: some View {
        NavigationStack {
            List {
                Section(L("Naziv")) {
                    TextField(L("Moj trening"), text: $draft.name)
                        .font(.system(size: 17, weight: .bold))
                        .submitLabel(.done)
                }
                Section(L("Vežbe")) {
                    ForEach(draft.list, id: \.self) { key in
                        ExerciseLine(item: TrainingPlan.exercise(key))
                    }
                    .onMove { draft.list.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { draft.list.remove(atOffsets: $0) }
                    if draft.list.count < OwnTraining.maxExercises {
                        Button {
                            adding = true
                        } label: {
                            Label(L("Dodaj vežbe"), systemImage: "plus")
                                .font(.system(size: 16, weight: .bold))
                                .frame(minHeight: 44)
                        }
                    }
                }
                if !draft.isNew {
                    Button(L("Obriši trening"), role: .destructive) { confirmDelete = true }
                        .frame(minHeight: 44)
                }
            }
            // Ručice za redosled i brisanje su uvek vidljive.
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle(draft.isNew ? L("Nov trening") : L("Izmena treninga"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Otkaži")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Sačuvaj")) { save() }
                        .fontWeight(.bold)
                        .disabled(draft.list.isEmpty)
                }
            }
            .sheet(isPresented: $adding) {
                ExercisePicker(list: $draft.list)
            }
            .confirmationDialog(L("Obriši trening?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(L("Obriši trening"), role: .destructive) { delete() }
            } message: {
                Text(L("Upisane serije i kilaže ostaju."))
            }
        }
        .tint(Theme.ink)
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
    }

    private func save() {
        var own = TrainingBook.shared.own
        let next = OwnTraining.Workout(key: draft.key, name: name.isEmpty ? L("Moj trening") : name, list: draft.list)
        if let index = own.workouts.firstIndex(where: { $0.key == draft.key }) {
            ExerciseLog.follow(draft.key, from: own.workouts[index].list, to: draft.list, in: context)
            own.workouts[index] = next
        } else {
            own.workouts.append(next)
        }
        TrainingBook.shared.save(own)
        Haptics.success()
        onDone(draft.key)
        dismiss()
    }

    private func delete() {
        var own = TrainingBook.shared.own
        own.workouts.removeAll { $0.key == draft.key }
        TrainingBook.shared.save(own)
        Haptics.warning()
        onDone(nil)
        dismiss()
    }
}

extension ExerciseLog {
    /// Zapisi dana koji se još menjaju prate vežbe kad se sopstveni trening izmeni: nov redosled ne sme da prebaci serije na drugu vežbu,
    /// a urađeno ostaje i kad se vežba skloni sa spiska.
    static func follow(_ type: String, from old: [String], to new: [String], in context: ModelContext) {
        let rows = ((try? context.fetch(FetchDescriptor(predicate: ExerciseLog.editable))) ?? []).filter { $0.type == type }
        for day in Dictionary(grouping: rows, by: \.day).values {
            follow(day, from: old, to: new, in: context)
        }
        try? context.save()
    }

    /// Isto, za zapise jednog dana.
    private static func follow(_ rows: [ExerciseLog], from old: [String], to new: [String], in context: ModelContext) {
        var taken = Set<Int>()
        for log in rows.sorted(by: { $0.setsDone > $1.setsDone }) {
            // Zamenjena vežba ide za mestom na kom je bila ona iz treninga.
            let base = old.indices.contains(log.slot) ? old[log.slot] : log.exercise
            if let slot = new.firstIndex(of: base) ?? new.firstIndex(of: log.exercise), taken.insert(slot).inserted {
                log.slot = slot
            } else if log.setsDone == 0 {
                context.delete(log)
            } else if log.slot < offPlan {
                log.slot += offPlan
            }
        }
    }
}

/// Red sa vežbom: crtež, naziv i osnovno.
private struct ExerciseLine: View {
    let item: Exercise

    var body: some View {
        HStack(spacing: 10) {
            FigureView(key: item.figure, animated: false)
                .frame(width: 48, height: 41)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 15, weight: .bold))
                    .lineLimit(2)
                Text(item.prescription + " · " + item.equipment)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Biranje vežbi iz plana i sopstvenih. Dodir dodaje ili sklanja.
private struct ExercisePicker: View {
    @Binding var list: [String]

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var editing: OwnTraining.Item?

    private func matches(_ item: Exercise) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty || [item.name, item.muscles, item.equipment].contains { $0.localizedStandardContains(query) }
    }

    private var own: [OwnTraining.Item] {
        TrainingBook.shared.own.exercises.filter { $0.hidden != true && matches($0.exercise) }
    }

    private var known: [Exercise] {
        TrainingPlan.pool.values.filter(matches).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(L("Moje vežbe")) {
                    ForEach(own) { item in
                        row(item.exercise)
                            .swipeActions {
                                Button(L("Obriši"), role: .destructive) { hide(item) }
                                Button(L("Izmeni")) { editing = item }
                            }
                    }
                    Button {
                        editing = .init(key: OwnTraining.newKey(), name: search.trimmingCharacters(in: .whitespaces), gear: .dumbbell, sets: 3, amount: 10, count: .reps, kg: 10)
                    } label: {
                        Label(L("Nova vežba"), systemImage: "plus")
                            .font(.system(size: 16, weight: .bold))
                            .frame(minHeight: 44)
                    }
                }
                Section(L("Vežbe iz plana")) {
                    ForEach(known, id: \.key) { row($0) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.ground.ignoresSafeArea())
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Naziv, mišić ili oprema"))
            .navigationTitle(L("Dodaj vežbe"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Gotovo")) { dismiss() }
                        .fontWeight(.bold)
                }
            }
            .sheet(item: $editing) { item in
                ExerciseForm(item: item) { saved in
                    var own = TrainingBook.shared.own
                    if let index = own.exercises.firstIndex(where: { $0.key == saved.key }) {
                        own.exercises[index] = saved
                    } else {
                        own.exercises.append(saved)
                        if list.count < OwnTraining.maxExercises { list.append(saved.key) }
                    }
                    TrainingBook.shared.save(own)
                    search = ""
                }
            }
        }
        .tint(Theme.ink)
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
    }

    private func row(_ item: Exercise) -> some View {
        let on = list.contains(item.key)
        return Button {
            if on {
                list.removeAll { $0 == item.key }
            } else if list.count < OwnTraining.maxExercises {
                list.append(item.key)
            } else {
                Haptics.warning()
                return
            }
            Haptics.select()
        } label: {
            HStack {
                ExerciseLine(item: item)
                Spacer(minLength: 8)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(on ? Theme.ink : Theme.navIdle)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Vežba se samo sklanja iz izbora: raniji zapisi i drugi treninzi i dalje znaju kako se zove.
    private func hide(_ item: OwnTraining.Item) {
        var own = TrainingBook.shared.own
        guard let index = own.exercises.firstIndex(where: { $0.key == item.key }) else { return }
        own.exercises[index].hidden = true
        TrainingBook.shared.save(own)
        list.removeAll { $0 == item.key }
    }
}

/// Sopstvena vežba: naziv, oprema, serije i polazna kilaža.
private struct ExerciseForm: View {
    @State var item: OwnTraining.Item
    var onSave: (OwnTraining.Item) -> Void

    @Environment(\.dismiss) private var dismiss

    private var name: String { String(item.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }
    private var step: Double { item.exercise.kgStep }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Naziv")) {
                    TextField(L("Na primer: Zgibovi"), text: $item.name)
                        .font(.system(size: 17, weight: .bold))
                }
                Section {
                    Picker(L("Oprema"), selection: $item.gear) {
                        ForEach(OwnTraining.Gear.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    Picker(L("Broji se"), selection: $item.count) {
                        ForEach(OwnTraining.Count.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    Stepper(L("Serije: \(item.sets)"), value: $item.sets, in: 1...OwnTraining.maxSets)
                    Stepper("\(item.count.name): \(item.amount)", value: $item.amount, in: 1...300, step: item.count == .reps ? 1 : 5)
                    if item.gear != .body {
                        Stepper(
                            L("Polazna kilaža: \(item.exercise.loadLabel(item.kg))"),
                            onIncrement: { item.kg = min(500, item.kg + step) },
                            onDecrement: { item.kg = max(0, item.kg - step) }
                        )
                    }
                }
            }
            .monospacedDigit()
            .scrollContentBackground(.hidden)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle(L("Moja vežba"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Otkaži")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Sačuvaj")) {
                        item.name = name
                        onSave(item)
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(name.isEmpty)
                }
            }
        }
        .tint(Theme.ink)
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
    }
}
