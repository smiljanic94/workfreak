import SwiftData
import SwiftUI

/// Stranica Trening: izabereš šta radiš danas, vidiš vežbe sa animacijom,
/// beležiš serije i menjaš vežbu ako je sprava zauzeta. Isto važi i za sedam ranijih dana.
struct TrainingView: View {
    let health: HealthStore
    /// Brza radnja sa donje trake: upiši sledeću seriju.
    var quick: QuickRequest?
    /// Otvorena je kartica „Napredak“. Drži ga ljuska, da se zatamne i naslov i donja traka.
    @Binding var showProgress: Bool

    @Environment(\.modelContext) private var context
    /// Zapisi dana koji se menjaju; ranije kilaže čuva `LiftBook`.
    @Query(filter: ExerciseLog.editable, sort: \ExerciseLog.day, order: .reverse) private var logs: [ExerciseLog]
    @AppStorage("training.type") private var typeKey = "donji"

    /// Raniji dan koji se gleda i menja; `nil` je današnji.
    @State private var pastDay: Date?
    /// Trening izabran za raniji dan. Današnji izbor pri tome ostaje, jer ga prate sat i vidžet.
    @State private var pastType: String?
    /// Otvorena je prva vežba, a koja je to zavisi od energije.
    @State private var open: Int? = TrainingPlan.type(UserDefaults.standard.string(forKey: "training.type") ?? "donji").order.first
    @State private var draft: WorkoutDraft?
    @State private var swapping = false
    /// U polju figure se vidi napredak umesto animacije.
    @State private var graph = false
    /// Urađena serija koja se ispravlja na minus i plus.
    @State private var picked: Int?
    /// Kilaža i ponavljanja koje je korisnik namestio, a još nije upisao seriju. Ključ je vežba.
    @State private var drafts: [String: Draft] = [:]
    /// Računa se kad se kartica otvori.
    @State private var progress: TrainingProgress?
    @State private var progressSource = CGRect.zero
    @Environment(SwipeLock.self) private var swipeLock
    @Namespace private var space

    private var type: TrainingType {
        guard !isToday else { return TrainingPlan.type(typeKey) }
        // Energija važi samo danas, pa se raniji dan vidi po običnom planu. Upisane vežbe ostaju one koje su rađene.
        let past = TrainingPlan.type(pastType ?? typeKey)
        return past.isOwn ? past : TrainingPlan.builtIn(.normal).first { $0.key == past.key } ?? past
    }

    private var today: Date {
        Calendar.current.startOfDay(for: Date.now)
    }

    /// Dan čije se serije vide i menjaju.
    private var day: Date { PastDays.day(pastDay, today: today) }
    private var isToday: Bool { day == today }

    /// Trening sa najviše serija tog dana, ako još postoji.
    private func logged(on day: Date) -> String? {
        let known = Set(TrainingPlan.types.map(\.key))
        let sets = logs.filter { $0.day == day && $0.setsDone > 0 && known.contains($0.type) }
            .reduce(into: [String: Int]()) { $0[$1.type, default: 0] += $1.setsDone }
        return sets.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    private func log(_ slot: Int) -> ExerciseLog? {
        logs.first { $0.day == day && $0.type == type.key && $0.slot == slot }
    }

    /// Vežba iz treninga na tom mestu. Kad se izabere kraći trening, red koji upravo nestaje još pita za mesto kog više nema.
    private func planned(_ slot: Int) -> String {
        type.list.indices.contains(slot) ? type.list[slot] : type.list.last ?? ""
    }

    private func exercise(_ slot: Int) -> Exercise {
        TrainingPlan.exercise(log(slot)?.exercise ?? planned(slot))
    }

    private func done(_ slot: Int) -> Int {
        min(log(slot)?.setsDone ?? 0, exercise(slot).setCount)
    }

    /// Prelazak na drugi dan menja broj serija, ali nije upis.
    private struct Tally: Equatable {
        let day: Date
        let sets: Int
    }

    private struct Draft {
        var kg: Double?
        var reps: Int?
    }

    /// Poslednji raniji dan u kom je vežba rađena.
    private func lastSession(_ item: Exercise) -> LiftSession? {
        LiftBook.shared.sessions(item.key, before: day, in: context).last
    }

    /// Šta će upisati sledeća serija: ono što je namešteno, inače kao malopre, inače kao prošli put.
    private func next(_ slot: Int) -> SetEntry {
        let item = exercise(slot)
        let draft = drafts[item.key]
        let last = lastSession(item)
        return .next(item, done: Array((log(slot)?.entries ?? []).prefix(item.setCount)), last: last?.sets ?? [], start: Lifts.startKg(item, last: last), kg: draft?.kg, reps: draft?.reps)
    }

    private var totalSets: Int {
        type.list.indices.reduce(0) { $0 + exercise($1).setCount }
    }

    private var totalDone: Int {
        type.list.indices.reduce(0) { $0 + done($1) }
    }

    /// Serije vežbi koje rade ceo sistem (zahtevnost 3).
    private var heavySets: Int {
        type.list.indices.reduce(0) { total, slot in
            let item = exercise(slot)
            return total + (item.demand == 3 ? item.setCount : 0)
        }
    }

    /// Zahtevnost celog treninga: prosek po seriji, zaokružen na 1, 2 ili 3.
    private var workoutDemand: Int {
        guard totalSets > 0 else { return 1 }
        let weighted = type.list.indices.reduce(0) { total, slot in
            let item = exercise(slot)
            return total + item.demand * item.setCount
        }
        let average = Double(weighted) / Double(totalSets)
        return average >= 2.3 ? 3 : (average >= 1.7 ? 2 : 1)
    }

    private var demandLine: String {
        let name = workoutDemand == 3 ? L("visoka") : (workoutDemand == 2 ? L("srednja") : L("niska"))
        return L("Zahtevnost: \(name) · \(heavySets) od \(totalSets) serija radi ceo sistem")
    }

    /// Kad je ovaj tip poslednji put rađen pre dana koji se gleda.
    private var lastDoneLine: String {
        guard let earlier = LiftBook.shared.lastDay(of: type.key, before: day, in: context) else { return L("Ovaj trening još nije zabeležen.") }
        let days = Calendar.current.dateComponents([.day], from: earlier, to: today).day ?? 0
        return days == 1 ? L("Poslednji put: juče.") : L("Poslednji put: pre \(days) dana.")
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            list
            ProgressLayer(isPresented: $showProgress, source: progressSource, progress: progress)
        }
        .coordinateSpace(name: "training")
    }

    private var list: some View {
        ScrollViewReader { scroll in
            page
                .onChange(of: quick) { _, request in
                    guard let action = request?.action else { return }
                    // Brza radnja sa trake i vidžeta uvek važi za današnji dan.
                    guard !isToday else { return run(action, scroll) }
                    pastDay = nil
                    Task {
                        // Stranica se prvo vrati na danas i zatvori vežbu ranijeg dana.
                        try? await Task.sleep(for: .milliseconds(50))
                        run(action, scroll)
                    }
                }
        }
    }

    private func run(_ action: QuickAction, _ scroll: ScrollViewProxy) {
        switch action {
        case .trainingSet: quickSet()
        case .trainingNext:
            // Ista vežba koju vidžet pokazuje, i kad je otvorena neka druga.
            guard let slot = firstUnfinished else { return }
            show(slot)
            withAnimation(.snappy(duration: 0.3)) {
                // Uz prvu vežbu ostaje vidljiv i izbor treninga.
                if slot == type.order.first { scroll.scrollTo("vrh", anchor: .top) } else { scroll.scrollTo(slot, anchor: .top) }
            }
        default: break
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.cards) {
                DayStrip(today: today, picked: $pastDay, filled: Set(logs.lazy.filter { $0.setsDone > 0 }.map(\.day)))
                    .id("vrh")
                picker
                VStack(spacing: 0) {
                    ForEach(type.order, id: \.self) { slot in
                        if slot != type.order.first {
                            Rectangle()
                                .fill(Theme.ground)
                                .frame(height: 1)
                                .padding(.horizontal, 14)
                        }
                        row(slot)
                    }
                }
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
                // Ispod vežbi, da stranica ne skoči kad trening stigne sa sata.
                let sessions = health.gymSessions.filter { Calendar.current.isDate($0.start, inSameDayAs: day) }
                // Serije se pamte po danu, ne po treningu. Zato zbir i rekordi stoje samo uz najduži.
                let main = sessions.max { $0.minutes < $1.minutes }?.id
                ForEach(sessions) { session in
                    let isMain = session.id == main
                    SessionCard(
                        session: session,
                        total: isMain ? Lifts.total(logs.filter { $0.day == day }) : (sets: 0, lifted: 0),
                        last: isMain ? lastTotal : nil,
                        records: isMain ? records : []
                    )
                        .transition(.opacity)
                }
            }
            .animation(.snappy(duration: 0.3), value: health.gymSessions)
            .padding(.horizontal, Space.page)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .underFloatingHeader()
        // Energiju mogu da promene i asistent i san: otvorena je uvek vežba koja je na redu, a skupljen spisak ostaje skupljen.
        .onChange(of: TrainingBook.shared.energy) { _, _ in
            guard isToday, !type.isOwn else { return }
            withAnimation(.snappy(duration: 0.3)) {
                if open != nil { open = firstUnfinished }
                swapping = false
                graph = false
                picked = nil
            }
        }
        .backToToday($pastDay)
        .onChange(of: day) { _, _ in
            // Bira se jednom, pri otvaranju dana: brisanje poslednje serije ne sme da prebaci na drugi trening.
            pastType = isToday ? nil : logged(on: day)
            open = type.order.first
            swapping = false
            graph = false
            picked = nil
            drafts = [:]
            // Promena ranijeg dana menja kilaže od kojih sat kreće.
            if isToday { WatchLink.shared.push() }
        }
        .sensoryFeedback(.impact, trigger: Tally(day: day, sets: totalDone)) { $0.day == $1.day }
        .sheet(item: $draft) { draft in
            WorkoutEditor(draft: draft) { key in
                // Obrisan trening ne ostaje izabran za danas ni kad se obriše sa ranijeg dana.
                if key == nil, typeKey == draft.key { typeKey = TrainingPlan.builtIn[0].key }
                choose(key ?? TrainingPlan.builtIn[0].key)
            }
        }
    }

    /// Vežba na kojoj se nastavlja: otvorena ako nije gotova, inače prva nezavršena.
    private var unfinished: Int? {
        open.flatMap { type.list.indices.contains($0) && isUnfinished($0) ? $0 : nil } ?? firstUnfinished
    }

    private var firstUnfinished: Int? { type.order.first(where: isUnfinished) }

    private func isUnfinished(_ slot: Int) -> Bool { done(slot) < exercise(slot).setCount }

    private func show(_ slot: Int) {
        withAnimation(.snappy(duration: 0.25)) {
            if open != slot { graph = false }
            open = slot
            swapping = false
            picked = nil
        }
    }

    /// Upisuje sledeću seriju: na otvorenoj vežbi ako nije gotova, inače na prvoj nezavršenoj.
    private func quickSet() {
        guard let slot = unfinished else {
            Haptics.warning()
            return
        }
        show(slot)
        let count = done(slot)
        mark(slot, index: count, done: count)
    }

    // MARK: Izbor treninga

    private var picker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Menu {
                    let types = TrainingPlan.types
                    let own = types.filter(\.isOwn)
                    if !own.isEmpty {
                        Section(L("Moji treninzi")) { choices(own) }
                    }
                    Section { choices(types.filter { !$0.isOwn }) }
                    Section {
                        if type.isOwn {
                            Button(L("Izmeni „\(type.name)“"), systemImage: "pencil") { draft = WorkoutDraft(type) }
                        }
                        if own.count < OwnTraining.maxWorkouts {
                            if !type.isOwn {
                                Button(L("Prilagodi „\(type.name)“"), systemImage: "slider.horizontal.3") { draft = WorkoutDraft(type) }
                            }
                            Button(L("Nov trening"), systemImage: "plus") { draft = .blank }
                        }
                    }
                } label: {
                    HStack(spacing: Space.row) {
                        Text(type.name)
                            .font(.app(.button))
                        Image(systemName: "chevron.down")
                            .font(.symbol(13, .bold))
                    }
                    .foregroundStyle(Theme.ground)
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                    .background(Capsule().fill(Theme.darkTile))
                }
                .accessibilityLabel(isToday ? L("Šta radiš danas: \(type.name). Promeni.") : L("Trening za \(PastDays.name(day)): \(type.name). Promeni."))

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(totalDone) / \(totalSets)")
                        .font(.app(.heading))
                    Text(L("serija"))
                        .font(.app(.captionStrong))
                        .foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Urađeno \(totalDone) od \(totalSets) serija"))

                Button {
                    Haptics.tap()
                    openProgress()
                } label: {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.symbol(16))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.card))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Napredak"))
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("training")) } action: { progressSource = $0 }
            }
            // Sopstveni trening ima svoje vežbe, pa energija nema šta da menja.
            if isToday, !type.isOwn { energy }
            HStack(spacing: Space.row) {
                DemandBars(level: workoutDemand)
                Text(demandLine)
                    .font(.app(.label))
            }
            .padding(.leading, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(demandLine)
            Text(lastDoneLine)
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
                .padding(.leading, 4)
        }
    }

    /// Koliko danas mogu. Menja vežbe i redosled u karticama ispod; urađeno ostaje.
    private var energy: some View {
        let current = TrainingBook.shared.energy
        return HStack(spacing: 4) {
            ForEach(DayEnergy.allCases, id: \.self) { level in
                Button {
                    guard level != current else { return }
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.3)) {
                        TrainingBook.shared.choose(level)
                        ExerciseLog.clearEmpty(in: context)
                    }
                } label: {
                    Image(systemName: level == .low ? "battery.25percent" : (level == .normal ? "battery.50percent" : "battery.100percent"))
                        .font(.symbol(21))
                        .foregroundStyle(level == current ? Theme.ground : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if level == current {
                                Capsule().fill(Theme.darkTile).matchedGeometryEffect(id: "energija", in: space)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Energija danas") + ": " + level.name)
                .accessibilityAddTraits(level == current ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.card))
    }

    private func choices(_ types: [TrainingType]) -> some View {
        ForEach(types) { item in
            Button {
                choose(item.key)
            } label: {
                if item.key == type.key {
                    Label(item.name, systemImage: "checkmark")
                } else {
                    Text(item.name)
                }
            }
        }
    }

    private func choose(_ key: String) {
        withAnimation(.snappy(duration: 0.25)) {
            if isToday { typeKey = key } else { pastType = key }
            open = type.order.first
            swapping = false
            graph = false
            picked = nil
        }
    }

    private func openProgress() {
        let start = TrainingProgress.start(today)
        let rows = (try? context.fetch(FetchDescriptor<ExerciseLog>(predicate: #Predicate { $0.day >= start && $0.setsDone > 0 }))) ?? []
        // Ko je trening izabrao kao naviku, ima svoj dogovor; ostali četiri nedeljno, kao u nedeljnom pregledu.
        let goal = HabitStore.shared.habits.first { $0.kind == .training }?.limit ?? 4
        progress = .make(logs: rows, weights: health.weightHistory, today: today, goal: min(7, max(1, goal)))
        showProgress = true
    }

    /// Vežbe koje su tog dana nadmašile sve ranije. Prva dva puta se ne slave: tada je svaka serija najjača.
    private var records: [(item: Exercise, best: SetEntry)] {
        let mine = logs.filter { $0.day == day && $0.setsDone > 0 }
        return Set(mine.map(\.exercise)).compactMap { key -> (item: Exercise, best: SetEntry)? in
            let item = TrainingPlan.exercise(key)
            let earlier = LiftBook.shared.sessions(key, before: day, in: context)
            guard earlier.count > 1, let best = Lifts.sessions(key, logs: mine).first?.best else { return nil }
            let top = earlier.map { Lifts.strength($0.best, item) }.max() ?? 0
            return Lifts.strength(best, item) > top + 0.01 ? (item, best) : nil
        }
        .sorted { ($0.item.demand, $1.item.key) > ($1.item.demand, $0.item.key) }
    }

    /// Prošli trening istog tipa, za poređenje. Dan sa više tipova se ne poredi ni sa čim.
    private var lastTotal: (sets: Int, lifted: Double)? {
        let types = Set(logs.filter { $0.day == day && $0.setsDone > 0 }.map(\.type))
        guard types.count == 1, let type = types.first else { return nil }
        return LiftBook.shared.lastTotal(of: type, before: day, in: context)
    }

    // MARK: Vežba

    @ViewBuilder
    private func row(_ slot: Int) -> some View {
        let item = exercise(slot)
        let count = done(slot)
        let finished = count >= item.setCount
        let isOpen = open == slot

        VStack(alignment: .leading, spacing: 0) {
          SwipeRow(
            leading: SwipeAction(symbol: "checkmark", label: L("Sve serije odrađene"), tint: Theme.sage) { completeAll(slot) },
            trailing: nextSwap(slot).map { key in
                SwipeAction(symbol: "arrow.triangle.2.circlepath", label: L("Zameni sledećom zamenom"), tint: Theme.sky) { swap(slot, to: key) }
            },
            cornerRadius: Radius.row
          ) {
            HStack(spacing: 12) {
                Button {
                    swipeLock.tap { toggle(slot) }
                } label: {
                    HStack(spacing: 12) {
                        FigureView(key: item.figure, animated: !isOpen)
                            .frame(width: 60, height: 51)
                            .background(RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous).fill(finished ? Theme.sage : Theme.ground))
                            // Gotova vežba: zelena sličica sa kvačicom.
                            .overlay(alignment: .bottomTrailing) {
                                if finished {
                                    Image(systemName: "checkmark")
                                        .font(.symbol(11, .heavy))
                                        .foregroundStyle(Color.white)
                                        .frame(width: 22, height: 22)
                                        .background(Circle().fill(Theme.ink))
                                        .overlay(Circle().stroke(Theme.card, lineWidth: 2))
                                        .offset(x: 6, y: 6)
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }
                            .animation(.snappy(duration: 0.25), value: finished)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name)
                                .font(.app(.strong))
                                .foregroundStyle(finished ? Theme.muted : Theme.ink)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            HStack(spacing: 6) {
                                DemandBars(level: item.demand)
                                Text(meta(item, load: item.loadLabel(next(slot).kg), done: count))
                                    .font(.app(.note))
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("\(item.name), \(item.prescription), \(item.loadLabel(next(slot).kg)), zahtevnost \(item.demandName). Prikaži animaciju i serije."))

                Button {
                    swipeLock.tap { toggleSwap(slot) }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.symbol(15))
                        .foregroundStyle(isOpen && swapping ? Theme.ground : Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(isOpen && swapping ? Theme.ink : Theme.ground))
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Zameni vežbu \(item.name)"))
                // Sopstvena vežba nema predložene zamene.
                .opacity(nextSwap(slot) == nil ? 0 : 1)
                .disabled(nextSwap(slot) == nil)
                .accessibilityHidden(nextSwap(slot) == nil)
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .padding(.vertical, 10)
          }

            if isOpen {
                Group {
                    if swapping {
                        alternatives(slot)
                    } else {
                        sets(slot, item: item, done: count)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
                .transition(.opacity)
            }
        }
        // Dok red raste, sadržaj se otkriva sa njim i ne prelazi preko redova ispod.
        .clipped()
    }

    private func meta(_ item: Exercise, load: String, done count: Int) -> String {
        var text = item.prescription + " · " + load
        if count >= item.setCount {
            text += L(" · odrađeno")
        } else if count > 0 {
            text += L(" · \(count) od \(item.setCount)")
        }
        return text
    }

    private func sets(_ slot: Int, item: Exercise, done count: Int) -> some View {
        let past = LiftBook.shared.sessions(item.key, before: day, in: context)
        let history = past + Lifts.sessions(item.key, logs: logs).filter { $0.day >= day }
        let last = past.last
        let entries = log(slot)?.entries ?? []
        let chosen = picked.flatMap { $0 < count ? $0 : nil }
        let value = chosen.flatMap { $0 < entries.count ? entries[$0] : nil } ?? next(slot)

        return VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topTrailing) {
                FigureView(key: item.figure, animated: !graph)
                    // Natpis „Prošli put“ je iznad figure, a predlog kilaže levo od nje.
                    .padding(.top, last == nil ? 0 : 40)
                    .padding(.leading, last == nil ? 0 : 40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(graph ? 0 : 1)
                if graph {
                    LiftGraph(sessions: history, item: item)
                        .transition(.opacity)
                }
                // Napredak se vidi tek kad ima bar dva dana za poređenje.
                if history.count > 1 {
                    Button {
                        Haptics.select()
                        withAnimation(.easeInOut(duration: 0.2)) { graph.toggle() }
                    } label: {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.symbol(15))
                            .foregroundStyle(graph ? Theme.card : Theme.ink)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(graph ? Theme.ink : Theme.card))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .accessibilityLabel(graph ? L("Prikaži animaciju") : L("Prikaži napredak"))
                }
            }
            .frame(height: 170)
            .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(Theme.ground))
            .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            // U praznom uglu, da red serija bude na istom mestu i kad istorije ima i kad je nema. Grafikon ima svoj natpis.
            .overlay(alignment: .topLeading) {
                if let last, !graph {
                    lastTime(item, last: last, current: next(slot).kg, finished: count >= item.setCount)
                        .transition(.opacity)
                }
            }

            HStack(spacing: Space.row) {
                StepTile(
                    label: L("Kilaža"),
                    value: (item.isBodyweight && value.kg > 0 ? "+" : "") + Fmt.kilos(value.kg),
                    unit: item.isPair ? "2 × kg" : "kg",
                    less: { change(slot, chosen, value) { $0.kg = max(0, $0.kg - item.kgStep) } },
                    more: { change(slot, chosen, value) { $0.kg = min(500, $0.kg + item.kgStep) } }
                )
                StepTile(
                    label: item.repUnit.isEmpty ? L("Ponavljanja") : L("Dužina serije"),
                    value: "\(value.reps)",
                    unit: item.repUnit.isEmpty ? L("pon.") : item.repUnit,
                    less: { change(slot, chosen, value) { $0.reps = max(1, $0.reps - (item.repUnit.isEmpty ? 1 : 5)) } },
                    more: { change(slot, chosen, value) { $0.reps = min(300, $0.reps + (item.repUnit.isEmpty ? 1 : 5)) } }
                )
                // Ponavljanja su kratak broj; ostatak širine pripada kilaži.
                .frame(width: 144)
            }
            // Kad su sve serije gotove, ovi brojevi menjaju samo izabranu.
            .opacity(count >= item.setCount && chosen == nil ? 0.35 : 1)
            .disabled(count >= item.setCount && chosen == nil)

            HStack(spacing: item.setCount > 4 ? 4 : Space.row) {
                ForEach(0..<item.setCount, id: \.self) { index in
                    setButton(slot, item: item, index: index, count: count, entry: index < entries.count ? entries[index] : nil)
                }
                if count >= item.setCount { Spacer(minLength: 0) }
            }
        }
    }

    /// Prošli put i, kad je zaslužen, sledeći korak.
    private func lastTime(_ item: Exercise, last: LiftSession, current: Double, finished: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L("Prošli put"))
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
            Text(Lifts.line(last, item))
                .font(.app(.value))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let raise = Lifts.raise(item, last: last), current < raise, !finished {
                Button {
                    Haptics.tap()
                    withAnimation(.snappy(duration: 0.2)) {
                        picked = nil
                        drafts[item.key] = Draft(kg: raise, reps: item.repRange.lowerBound)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up")
                            .font(.symbol(12, .heavy))
                        Text(Fmt.kilos(raise))
                            .font(.app(.action))
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .overlay(Capsule().strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    .frame(minHeight: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .transition(.opacity)
                .accessibilityLabel(L("Predlog: dodaj, \(item.loadLabel(raise))"))
            }
        }
        .padding(.top, 12)
        .padding(.leading, 16)
        // Desno stoji dugme za grafikon.
        .padding(.trailing, 60)
    }

    /// Sledeća serija je široko dugme koje piše šta radi. Urađena nosi ponavljanja i kilažu, a kasnija svoj broj.
    /// Urađena se prvo izabere za ispravku i tada pokaže kantu: sledeći dodir je briše.
    private func setButton(_ slot: Int, item: Exercise, index: Int, count: Int, entry: SetEntry?) -> some View {
        let ready = index < count
        let upNext = index == count
        let chosen = ready && picked == index
        return Button {
            tapSet(slot, index: index, done: count)
        } label: {
            VStack(spacing: 0) {
                if upNext {
                    Text(L("Upiši seriju \(index + 1)"))
                        .font(.app(.value))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                } else if chosen {
                    Image(systemName: "trash")
                        .font(.symbol(16, .bold))
                } else if ready, entry == nil {
                    // Serija bez poznate kilaže: sa sata ili od ranije.
                    Image(systemName: "checkmark")
                        .font(.symbol(16, .heavy))
                } else {
                    Text("\(entry?.reps ?? index + 1)")
                        .font(.app(.card))
                    if let entry, !(item.isBodyweight && entry.kg == 0) {
                        Text(Fmt.kilos(entry.kg))
                            .font(.app(.micro))
                    }
                }
            }
            .monospacedDigit()
            .foregroundStyle(upNext ? Theme.ground : (ready ? Theme.ink : Theme.muted))
            .frame(maxWidth: upNext ? .infinity : (item.setCount > 4 ? 44 : 50))
            .frame(height: 50)
            .background(Capsule().fill(upNext ? Theme.ink : (chosen ? Theme.accent : (ready ? Theme.sage : Theme.ground))))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(upNext ? L("Upiši seriju \(index + 1)") : setLabel(item, index: index, ready: ready, entry: entry))
        .accessibilityHint(chosen ? L("Dodir briše seriju.") : (ready ? L("Dodir je bira za ispravku.") : ""))
    }

    private func setLabel(_ item: Exercise, index: Int, ready: Bool, entry: SetEntry?) -> String {
        var text = L("Serija \(index + 1)")
        if ready { text += L(", urađena") }
        if let entry { text += ", \(item.loadLabel(entry.kg)), \(entry.reps) \(item.repUnit)" }
        return text
    }

    private func alternatives(_ slot: Int) -> some View {
        let base = TrainingPlan.exercise(planned(slot))
        let current = exercise(slot)
        var keys: [String] = []
        for key in TrainingPlan.swaps(base) + [base.key] where key != current.key && !keys.contains(key) {
            keys.append(key)
        }

        return VStack(alignment: .leading, spacing: 8) {
            // Šta zamena treba da pogodi: isti mišići, druga sprava.
            Text(L("Angažuje: ") + current.muscles + " · " + current.equipment)
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            if current.key == base.key, let why = base.why {
                Text(why)
                    .font(.app(.note))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 4)
            }
            ForEach(keys, id: \.self) { key in
                let option = TrainingPlan.exercise(key)
                Button {
                    swap(slot, to: key)
                } label: {
                    HStack(spacing: 10) {
                        FigureView(key: option.figure, animated: false)
                            .frame(width: 48, height: 41)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(option.name)
                                    .font(.app(.value))
                                    .lineLimit(1)
                                if key == base.key {
                                    Text(L("iz plana"))
                                        .font(.app(.micro))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Theme.sky))
                                }
                            }
                            HStack(spacing: 6) {
                                DemandBars(level: option.demand)
                                Text(option.prescription + " · " + usualLoad(option) + " · " + option.equipment)
                                    .font(.app(.caption))
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.ground))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Zameni sa: \(option.name), \(option.prescription), \(usualLoad(option)), zahtevnost \(option.demandName)"))
            }
        }
    }

    // MARK: Radnje

    private func toggle(_ slot: Int) {
        Haptics.select()
        withAnimation(.snappy(duration: 0.25)) {
            graph = false
            picked = nil
            if open == slot && !swapping {
                open = nil
            } else {
                open = slot
                swapping = false
            }
        }
    }

    private func toggleSwap(_ slot: Int) {
        Haptics.select()
        withAnimation(.snappy(duration: 0.25)) {
            graph = false
            picked = nil
            if open == slot && swapping {
                open = nil
                swapping = false
            } else {
                open = slot
                swapping = true
            }
        }
    }

    /// Prva ponuđena zamena za vežbu na tom mestu, ili vežba iz plana ako je već zamenjena.
    private func nextSwap(_ slot: Int) -> String? {
        let base = TrainingPlan.exercise(planned(slot))
        let current = exercise(slot)
        return (TrainingPlan.swaps(base) + [base.key]).first { $0 != current.key }
    }

    /// Kilaža sa kojom se vežba radi: poslednja upisana ili polazna.
    private func usualLoad(_ item: Exercise) -> String {
        item.loadLabel(Lifts.startKg(item, last: lastSession(item)))
    }

    private func save() {
        try? context.save()
        // Raniji dan je već ušao u „prošli put“.
        LiftBook.shared.changed(on: day)
    }

    private func completeAll(_ slot: Int) {
        let fill = next(slot)
        withAnimation(.snappy(duration: 0.25)) {
            entry(slot).setDone(exercise(slot).setCount, fill: fill)
            picked = nil
        }
        save()
        Haptics.success()
    }

    private func entry(_ slot: Int) -> ExerciseLog {
        if let existing = log(slot) { return existing }
        let created = ExerciseLog(day: day, type: type.key, slot: slot, exercise: planned(slot), setsDone: 0)
        context.insert(created)
        return created
    }

    /// Neurađena serija se upisuje. Urađena se prvo izabere za ispravku, a drugi dodir je briše.
    private func tapSet(_ slot: Int, index: Int, done count: Int) {
        guard index < count else {
            withAnimation(.snappy(duration: 0.2)) { picked = nil }
            mark(slot, index: index, done: count)
            return
        }
        withAnimation(.snappy(duration: 0.2)) {
            if picked == index {
                var list = entry(slot).entries
                list.remove(at: index)
                entry(slot).write(list)
                picked = nil
                Haptics.warning()
            } else {
                picked = index
                Haptics.select()
            }
        }
        save()
    }

    /// Upisuje serije do dodirnute, sa nameštenom kilažom i ponavljanjima.
    private func mark(_ slot: Int, index: Int, done count: Int) {
        let target = index + 1
        let fill = next(slot)
        let item = exercise(slot)
        withAnimation(.snappy(duration: 0.2)) {
            entry(slot).setDone(target, fill: fill)
            // Kilaža važi i za sledeću seriju, a ponavljanja se vraćaju na plan.
            drafts[item.key] = nil
        }
        save()
        // Poslednja serija zatvara vežbu.
        if target >= item.setCount {
            Haptics.success()
        }
    }

    /// Minus i plus: menjaju izabranu urađenu seriju, a bez izbora ono što će upisati sledeća.
    private func change(_ slot: Int, _ chosen: Int?, _ value: SetEntry, _ edit: (inout SetEntry) -> Void) {
        var changed = value
        edit(&changed)
        guard changed != value else { return }
        if let chosen {
            let record = entry(slot)
            var list = record.entries
            guard list.indices.contains(chosen) else { return }
            list[chosen] = changed
            record.write(list)
            save()
            return
        }
        let key = exercise(slot).key
        var draft = drafts[key] ?? Draft()
        if changed.kg != value.kg { draft.kg = changed.kg }
        if changed.reps != value.reps { draft.reps = changed.reps }
        drafts[key] = draft
    }

    private func swap(_ slot: Int, to key: String) {
        Haptics.tap()
        let record = entry(slot)
        withAnimation(.snappy(duration: 0.25)) {
            record.exercise = key
            record.write([])
            swapping = false
            graph = false
            picked = nil
        }
        save()
    }
}

/// Odrađen trening sa sata: trajanje, puls sa grafikonom, serije, podignuti kilogrami i kalorije.
struct SessionCard: View {
    let session: GymSession
    /// Serije i kilogrami upisani tog dana, i isto za prošli trening tog tipa.
    let total: (sets: Int, lifted: Double)
    let last: (sets: Int, lifted: Double)?
    /// Vežbe koje su tog dana bile najjače do sada.
    let records: [(item: Exercise, best: SetEntry)]

    /// Samo ono što se zna. Ispod broja je razlika od prošlog puta.
    private var work: [DetailStat] {
        var items: [DetailStat] = []
        if total.sets > 0 {
            items.append(DetailStat(label: L("Serije"), value: Fmt.number(total.sets), note: last.map { difference(Double(total.sets - $0.sets)) }))
        }
        if total.lifted > 0 {
            items.append(DetailStat(label: L("Podignuto"), value: Fmt.number(total.lifted) + " kg", note: last.map { difference(total.lifted - $0.lifted, unit: " kg") }))
        }
        if let energy = session.energy, energy >= 1 { items.append(DetailStat(label: L("Kalorije"), value: Fmt.number(energy))) }
        return items
    }

    private func difference(_ value: Double, unit: String = "") -> String {
        abs(value) < 0.5 ? L("isto") : TrainingProgress.signed(value) + unit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "stopwatch")
                    .font(.symbol(16))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.sky))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Trening \(session.minutes) min"))
                        .font(.app(.card))
                    Text(Fmt.time(session.start) + "–" + Fmt.time(session.end))
                        .font(.app(.note))
                        .foregroundStyle(Theme.muted)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            if let record = records.first {
                HStack(spacing: 10) {
                    Image(systemName: "trophy")
                        .font(.symbol(16))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(record.item.name + " " + record.best.label(record.item))
                            .font(.app(.value))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(records.count > 1 ? L("Najjača serija do sada · i još \(records.count - 1)") : L("Najjača serija do sada"))
                            .font(.app(.caption))
                            .foregroundStyle(Theme.peachInk)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.sage))
                .accessibilityElement(children: .combine)
            }
            if let pulse = session.pulse {
                PulseStats(title: L("Puls na treningu"), pulse: pulse, period: L("ceo trening"), boxFill: Theme.ground)
                if session.line.count > 4 { PulseGraph(session: session, pulse: pulse) }
            }
            if !work.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if last != nil, total.sets > 0 {
                        Text(L("U odnosu na prošli put"))
                            .font(.app(.label))
                            .foregroundStyle(Theme.muted)
                    }
                    DetailStats(items: work, boxFill: Theme.ground)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }
}

/// Puls kroz trening, minut po minut. Tačka je najviši.
struct PulseGraph: View {
    let session: GymSession
    let pulse: PulseRange

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { box in
                let dots = session.line.map { point($0.date, $0.value ?? pulse.low, in: box.size) }
                if let first = dots.first, let last = dots.last {
                    Path { path in
                        path.move(to: CGPoint(x: first.x, y: box.size.height))
                        dots.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: last.x, y: box.size.height))
                    }
                    .fill(Theme.peach.opacity(0.7))
                    Path { $0.addLines(dots) }
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    // Isti minut kao u polju „Najviše“ iznad.
                    if let top = zip(session.line, dots).min(by: { abs($0.0.date.timeIntervalSince(pulse.highAt)) < abs($1.0.date.timeIntervalSince(pulse.highAt)) })?.1 {
                        Circle()
                            .fill(Theme.accent)
                            .overlay(Circle().stroke(Theme.card, lineWidth: 2.5))
                            .frame(width: 13, height: 13)
                            .position(top)
                    }
                }
            }
            .frame(height: 84)
            HStack {
                Text(Fmt.time(session.start))
                Spacer()
                Text(Fmt.time(session.end))
            }
            .font(.app(.micro))
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
        }
        .accessibilityHidden(true)
    }

    /// Vodoravno je vreme, uspravno puls. Mesto za tačku ostaje na vrhu, a najniži puls ne dodiruje dno.
    private func point(_ date: Date, _ value: Double, in size: CGSize) -> CGPoint {
        let length = max(60, session.end.timeIntervalSince(session.start))
        let x = min(1, max(0, date.timeIntervalSince(session.start) / length))
        let y = min(1, max(0, (value - pulse.low) / max(10, pulse.high - pulse.low)))
        return CGPoint(x: size.width * x, y: 8 + (size.height - 20) * (1 - y))
    }
}

/// Tri stubića kao jačina signala: koliko vežba opterećuje ceo sistem.
struct DemandBars: View {
    let level: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...3, id: \.self) { step in
                Capsule()
                    .fill(step <= level ? Theme.ink : Theme.navIdle.opacity(0.4))
                    .frame(width: 4, height: CGFloat(4 + step * 3))
            }
        }
        .frame(height: 13, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
