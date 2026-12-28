import SwiftData
import SwiftUI

/// Stranica Trening: izabereš šta radiš danas, vidiš vežbe sa animacijom,
/// beležiš serije i menjaš vežbu ako je sprava zauzeta. Isto važi i za sedam ranijih dana.
struct TrainingView: View {
    /// Brza radnja sa donje trake: upiši sledeću seriju.
    var quick: QuickRequest?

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
        let count = done(slot)
        let kg = draft?.kg ?? log(slot)?.entries.compactMap { $0 }.last?.kg ?? Lifts.startKg(item, last: last)
        var reps = item.repRange.lowerBound
        if let last, last.sets.indices.contains(count), last.sets[count].kg == kg {
            reps = last.sets[count].reps
        }
        return SetEntry(kg: kg, reps: draft?.reps ?? reps)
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
            VStack(alignment: .leading, spacing: 12) {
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
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
            }
            .padding(.horizontal, 18)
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
                    HStack(spacing: 8) {
                        Text(type.name)
                            .font(.system(size: 17, weight: .bold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(Theme.ground)
                    .padding(.horizontal, 18)
                    .frame(height: 48)
                    .background(Capsule().fill(Theme.darkTile))
                }
                .accessibilityLabel(isToday ? L("Šta radiš danas: \(type.name). Promeni.") : L("Trening za \(PastDays.name(day)): \(type.name). Promeni."))

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(totalDone) / \(totalSets)")
                        .font(.system(size: 20, weight: .heavy))
                    Text(L("serija"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Urađeno \(totalDone) od \(totalSets) serija"))
            }
            // Sopstveni trening ima svoje vežbe, pa energija nema šta da menja.
            if isToday, !type.isOwn { energy }
            HStack(spacing: 8) {
                DemandBars(level: workoutDemand)
                Text(demandLine)
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding(.leading, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(demandLine)
            Text(lastDoneLine)
                .font(.system(size: 13))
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
                        .font(.system(size: 21, weight: .semibold))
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
            cornerRadius: 18
          ) {
            HStack(spacing: 12) {
                Button {
                    swipeLock.tap { toggle(slot) }
                } label: {
                    HStack(spacing: 12) {
                        FigureView(key: item.figure, animated: !isOpen)
                            .frame(width: 60, height: 51)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(finished ? Theme.sage : Theme.ground))
                            // Gotova vežba: zelena sličica sa kvačicom.
                            .overlay(alignment: .bottomTrailing) {
                                if finished {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .heavy))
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
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(finished ? Theme.muted : Theme.ink)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            HStack(spacing: 6) {
                                DemandBars(level: item.demand)
                                Text(meta(item, load: item.loadLabel(next(slot).kg), done: count))
                                    .font(.system(size: 13))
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
                        .font(.system(size: 15, weight: .semibold))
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
                            .font(.system(size: 15, weight: .semibold))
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
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.ground))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            lastLine(item, last: last, current: next(slot).kg, finished: count >= item.setCount)

            HStack(spacing: 8) {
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

            HStack(spacing: item.setCount > 5 ? 4 : 8) {
                ForEach(0..<item.setCount, id: \.self) { index in
                    setButton(slot, item: item, index: index, count: count, entry: index < entries.count ? entries[index] : nil)
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    DemandBars(level: item.demand)
                    Text(L("Zahtevnost \(item.demandName). ") + item.demandNote)
                        .font(.system(size: 13, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !item.isOwn {
                    Text(L("Angažuje: ") + item.muscles)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(L("Oprema: ") + item.equipment)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    /// Prošli put i, kad je zaslužen, sledeći korak. Visina je stalna i kad predloga nema.
    private func lastLine(_ item: Exercise, last: LiftSession?, current: Double, finished: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: last == nil ? "flag" : "clock.arrow.circlepath")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .accessibilityLabel(last == nil ? L("polazna kilaža") : L("Prošli put"))
            Text(last.map { Lifts.line($0, item) } ?? usualLoad(item))
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.peachInk)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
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
                            .font(.system(size: 12, weight: .heavy))
                        Text(Fmt.kilos(raise))
                            .font(.system(size: 14, weight: .heavy))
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
        .padding(.leading, 4)
        .frame(height: 44)
    }

    /// Neurađena serija nosi svoj broj, a urađena ponavljanja i kilažu.
    private func setButton(_ slot: Int, item: Exercise, index: Int, count: Int, entry: SetEntry?) -> some View {
        let ready = index < count
        let chosen = ready && picked == index
        return Button {
            tapSet(slot, index: index, done: count)
        } label: {
            VStack(spacing: 0) {
                if ready, entry == nil {
                    // Serija bez poznate kilaže: sa sata ili od ranije.
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .heavy))
                } else {
                    Text("\(entry?.reps ?? index + 1)")
                        .font(.system(size: 17, weight: .heavy))
                }
                if let entry, !(item.isBodyweight && entry.kg == 0) {
                    Text(Fmt.kilos(entry.kg))
                        .font(.system(size: 11, weight: .bold))
                }
            }
            .monospacedDigit()
            .foregroundStyle(chosen ? Theme.ink : (ready ? Theme.ground : Theme.ink))
            .frame(width: 50, height: 50)
            .background(Circle().fill(chosen ? Theme.accent : (ready ? Theme.ink : Theme.ground)))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(setLabel(item, index: index, ready: ready, entry: entry))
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
            if current.key == base.key, let why = base.why {
                Text(why)
                    .font(.system(size: 13))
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
                                    .font(.system(size: 15, weight: .bold))
                                    .lineLimit(1)
                                if key == base.key {
                                    Text(L("iz plana"))
                                        .font(.system(size: 11, weight: .bold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Theme.sky))
                                }
                            }
                            HStack(spacing: 6) {
                                DemandBars(level: option.demand)
                                Text(option.prescription + " · " + usualLoad(option) + " · " + option.equipment)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.ground))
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

/// Tri stubića kao jačina signala: koliko vežba opterećuje ceo sistem.
struct DemandBars: View {
    let level: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...3, id: \.self) { step in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(step <= level ? Theme.ink : Theme.navIdle.opacity(0.4))
                    .frame(width: 4, height: CGFloat(4 + step * 3))
            }
        }
        .frame(height: 13, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
