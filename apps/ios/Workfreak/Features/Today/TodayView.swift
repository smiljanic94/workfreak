import SwiftData
import SwiftUI

/// Šta na ekranu Danas može da poraste u karticu sa detaljima.
enum HomeDetail: Hashable {
    case intake
    case metric(Metric)
    case habit(UUID)
    case suggestion

    /// Redosled za prelazak prevlačenjem: gornja kartica, pa kockice. Potrošnja i koraci su deo gornje kartice,
    /// a predloga nema u nizu: na njemu prevlačenje menja predlog.
    static let order: [HomeDetail] = [.intake, .metric(.weight), .metric(.restingHR), .metric(.sleep), .metric(.walk)]

    var tint: Color {
        switch self {
        case .intake: return Theme.peach
        case .metric(let metric): return metric.tint
        case .habit: return Theme.card
        case .suggestion: return Theme.ink
        }
    }
}

/// Zatamnjenje pozadine dok je otvorena kartica sa detaljima. Crta se iz dva dela (stranica ovde, vrh ekrana u ljusci),
/// pa oba uzimaju istu jačinu i isti prelaz, da se između njih ne vidi šav.
enum DetailDim {
    /// Neutralno crna, kao senka: teget bi celu stranicu obojio u plavo.
    static let level = 0.4
    static let color = Color.black.opacity(level)
    /// Isto zatamnjenje za delove koji se ne pokrivaju nego menjaju sami (donja traka i podloga ispod nje).
    static let shade = Color(white: 1 - level)
    static let fade = Animation.easeOut(duration: 0.28)
    /// Podloga stranice kad je zatamnjena.
    static let ground = Theme.groundDimmed
}

/// Ekran Danas: gornja kartica, kockice i predlog. Sve što se dodirne poraste u karticu sa detaljima, iznad stranice.
/// Potrošnja i telo stižu iz Apple Health-a, a unos sa stranice Obrok.
struct TodayView: View {
    let health: HealthStore
    let calendar: CalendarStore
    @Query(filter: Meal.recent, sort: \Meal.date, order: .reverse) private var meals: [Meal]
    @Query(filter: ExerciseLog.recent) private var logs: [ExerciseLog]
    @Environment(\.modelContext) private var context
    @State private var suggestions = SuggestionStore()
    /// Šta je otvoreno. Ljuska ga zatvara kad se promeni stranica ili otvori asistent.
    @Binding var detail: HomeDetail?
    @Environment(SwipeLock.self) private var swipeLock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Ono što se crta u kartici; ostaje dok se kartica ne vrati tamo odakle je izrasla.
    @State private var shown: HomeDetail?
    @State private var open = false
    @State private var showInfo = false
    @State private var frames: [HomeDetail: CGRect] = [:]
    @State private var cardHeight: CGFloat = 310
    @GestureState private var pull: CGFloat = 0
    /// Vodoravan potez preko predloga pripada predlogu, ne stranici. Vraća se sam i kad se potez prekine.
    @GestureState private var suggestionDragging = false
    // Čitaju se da se ekran osveži kad se plan promeni u Nalogu.
    @AppStorage("plan.kcal") private var planKcal = Plan.Defaults.kcal
    @AppStorage("plan.protein") private var planProtein = Plan.Defaults.protein
    @AppStorage(DayPlan.wakeKey) private var wake = 0
    @AppStorage(DayPlan.trainingKey) private var trainingTime = ""
    @AppStorage("today.showBurn") private var showBurn = true
    @AppStorage(WeightSync.weightKey) private var profileWeight = Plan.Defaults.weight
    @AppStorage(WeightSync.dateKey) private var weightSetAt = 0.0
    /// Menja se kad se asistent poveže ili odveže, pa se predlog napravi iznova.
    @AppStorage(KeychainStore.changeKey) private var linkVersion = 0
    @Environment(\.scenePhase) private var scenePhase
    /// Izbor navika; `habitFocus` je ona koja se odmah otvara za izmenu.
    /// Drži ga ljuska, da dodir na vidžet može da skloni otvoren list.
    @Binding var showHabits: Bool
    @State private var habitFocus: UUID?
    /// Nedelja čiji je pregled već otvoren.
    @AppStorage(WeekReview.seenKey) private var seenWeek = 0.0
    /// Dan za koji je dogovor sklonjen sa početne.
    @AppStorage("deal.hidden") private var dealHidden = 0.0
    /// Otvara razgovor sa pregledom nedelje.
    var openWeek: () -> Void

    private var kcalGoal: Double { Double(planKcal) }
    private var proteinGoal: Double { Double(planProtein) }
    private let stepGoal: Double = 7000
    private let tileMetrics: [Metric] = [.weight, .restingHR, .sleep, .walk]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.cards) {
                    statusBanner
                    hero
                    tiles
                    habitTiles
                    if let review = readyWeek {
                        weekNotice(review)
                    } else if let deal = dealNow {
                        dealCard(deal)
                    } else {
                        suggestionCard
                    }
                }
                .padding(.horizontal, Space.page)
                .padding(.top, 4)
                .padding(.bottom, 16)
                // Brojevi stižu naknadno; menjaju se na mestu, bez skoka.
                .animation(.snappy(duration: 0.35), value: health.status)
                .animation(.snappy(duration: 0.35), value: eaten)
                .animation(.snappy(duration: 0.3), value: suggestions.current == nil)
                .animation(.snappy(duration: 0.3), value: HabitStore.shared.habits.count)
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(shown != nil)
            .underFloatingHeader()
            .refreshable { await health.load() }

            DetailDim.color.opacity(detail == nil ? 0 : 1)
                .ignoresSafeArea()
                .animation(DetailDim.fade, value: detail == nil)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if shown != nil {
                // Prima dodir i dok se kartica vraća, da se ispod nje ne otvori druga.
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { detail = nil }
                    .accessibilityLabel(L("Zatvori detalje"))
                    .accessibilityAddTraits(.isButton)
            }

            detailLayer
        }
        .coordinateSpace(name: "today")
        .onPreferenceChange(SourceFramesKey.self) { frames = $0 }
        .onPreferenceChange(CardHeightKey.self) { height in
            if height > 0 { cardHeight = height }
        }
        .onChange(of: detail) { _, item in present(item) }
        .sheet(isPresented: $showHabits) {
            NavigationStack {
                ScrollView {
                    HabitsPanel(focus: habitFocus)
                        .padding(.horizontal, Space.page)
                        .padding(.vertical, 12)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .background(Theme.ground.ignoresSafeArea())
                .navigationTitle(L("Navike"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("Gotovo")) { showHabits = false }
                    }
                }
            }
            .tint(Theme.ink)
            .preferredColorScheme(.light)
        }
        .task(id: suggestionKey) { await loadSuggestion() }
        // Trening upisan u aplikaciji računa se kao i onaj sa sata.
        .onChange(of: Set(logs.filter { $0.setsDone > 0 }.map(\.day)), initial: true) { _, days in HabitStore.shared.adopt(logged: days) }
        // Loš san ili sinoćnje „Težak“ biraju lakši trening unapred, ali samo dok nijedna serija nije upisana.
        .onChange(of: health.today(.sleep), initial: true) { _, sleep in
            let today = Calendar.current.startOfDay(for: .now)
            // Dok san ne stigne, ne zna se ništa: raniji zaključak ostaje.
            guard sleep != nil || MinimalDay.declared || ReminderMemory.hardYesterday, !logs.contains(where: { $0.day == today && $0.setsDone > 0 }) else { return }
            TrainingBook.shared.suggest(tired: MinimalDay.reason(sleep: sleep, busyMinutes: nil) != nil || ReminderMemory.hardYesterday)
        }
        .onChange(of: Evening.slotsEnd) { _, _ in calendar.eveningChanged() }
        // Šetnja je tek izabrana kao navika: broj ne čeka sledeći dolazak u aplikaciju.
        .onChange(of: HabitStore.shared.habits.contains { $0.kind == .walk }) { _, on in
            if on { Task { await health.loadWalks() } }
        }
        // Povratak u aplikaciju: ako predlog ranije nije stigao, pokušava ponovo.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await loadSuggestion() }
            }
        }
        .onChange(of: suggestionDragging) { _, dragging in
            if dragging {
                swipeLock.active = true
                swipeLock.swiped = true
            } else {
                swipeLock.release()
            }
        }
    }

    // MARK: Kartica sa detaljima

    /// Otvaranje: kartica se prvo nacrta tačno preko izvora, pa poraste. Zatvaranje ide istim putem nazad.
    private func present(_ item: HomeDetail?) {
        if let item {
            if shown == nil {
                shown = item
                open = false
                swipeLock.modal = true
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(20))
                    withAnimation(.spring(duration: 0.5, bounce: 0.24)) { open = true }
                }
            } else {
                withAnimation(.snappy(duration: 0.3)) { shown = item }
            }
        } else if shown != nil {
            withAnimation(.spring(duration: 0.42, bounce: 0.1), completionCriteria: .logicallyComplete) {
                open = false
            } completion: {
                if detail == nil {
                    shown = nil
                    showInfo = false
                    swipeLock.modal = false
                }
            }
        }
    }

    /// Gde kartica staje kad poraste: svaka ostaje na svom mestu i razvija se nadole.
    /// Ako dole nema mesta, cela se pomeri naviše koliko treba.
    private func targetTop(_ item: HomeDetail, source: CGRect, screen: CGFloat) -> CGFloat {
        let wanted: CGFloat
        switch item {
        case .intake: wanted = source.minY
        case .metric: wanted = frames[.metric(.weight)]?.minY ?? source.minY
        case .habit, .suggestion: wanted = source.minY
        }
        return max(8, min(wanted, screen - cardHeight - 12))
    }

    /// Lice izvora, nacrtano preko kartice dok ne poraste. Dugmad u njemu ne rade i ne mere se.
    @ViewBuilder
    private func face(_ item: HomeDetail) -> some View {
        switch item {
        case .intake:
            // Unos nema posebno lice: ista kartica se razvija, pa se ništa ne pretapa.
            EmptyView()
        case .metric(let metric):
            if tileMetrics.contains(metric) {
                tileFace(metric)
            }
        case .habit(let id):
            if let habit = HabitStore.shared.find(id) {
                HabitFace(habit: habit)
            }
        case .suggestion:
            // Ni predlog nema posebno lice: razvija se ista kartica.
            EmptyView()
        }
    }

    /// Kockica čiji se detalji razvijaju oko nje same.
    private func isTile(_ item: HomeDetail) -> Bool {
        if case .metric(let metric) = item {
            return tileMetrics.contains(metric)
        }
        if case .habit = item { return true }
        return false
    }

    private func hasFace(_ item: HomeDetail) -> Bool {
        if case .metric(let metric) = item {
            return tileMetrics.contains(metric)
        }
        return true
    }

    /// `tile` je mesto kockice unutar kartice, uvek u levom uglu; kad postoji, kartica ostavlja taj prostor kockici.
    @ViewBuilder
    private func card(_ item: HomeDetail, tile: CGRect?) -> some View {
        switch item {
        case .intake:
            heroBody(expanded: open, inCard: true)
        case .metric(let metric):
            MetricCard(metric: metric, health: health, current: tileValue(metric), day: tileDay(metric), tile: tile, showInfo: $showInfo) { detail = nil }
        case .habit(let id):
            if let habit = HabitStore.shared.find(id) {
                HabitCard(habit: habit, tile: tile ?? .zero) {
                    detail = nil
                    habitFocus = id
                    showHabits = true
                } onClose: {
                    detail = nil
                }
            }
        case .suggestion:
            if let suggestion = suggestions.current {
                suggestionContent(suggestion, expanded: open, inCard: true)
                    .animation(.snappy(duration: 0.3), value: suggestion)
            }
        }
    }

    @ViewBuilder
    private var detailLayer: some View {
        if let item = shown {
            GeometryReader { geo in
                let width = geo.size.width - 2 * Space.page
                let source = frames[item] ?? CGRect(x: Space.page, y: geo.size.height / 2, width: width, height: 74)
                let top = targetTop(item, source: source, screen: geo.size.height)
                let target = CGRect(x: Space.page, y: top, width: width, height: cardHeight)
                let rect = open ? target : source
                let faced = hasFace(item)
                let tile = isTile(item)
                // Kartica koja je ista kao izvor (unos, predlog) se ne pretapa, samo se razvija.
                let same = item == .intake || item == .suggestion
                let sourceRadius: CGFloat = item == .intake || item == .suggestion ? Radius.hero : Radius.tile
                let radius: CGFloat = open ? Radius.open : sourceRadius

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(item.tint)
                    face(item)
                        // U sredini, kao u samoj kockici: inače ikona pri otvaranju i zatvaranju skoči u ugao.
                        .frame(width: source.width, height: source.height)
                        // Ista ikona i broj kao na kockici. Stoje u levom uglu kartice, pa pri otvaranju pređu ulevo
                        // zajedno sa karticom koja raste: na svakoj kartici je ikona levo, a zatvaranje skroz desno.
                        .opacity(open && !tile ? 0 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transformPreference(SourceFramesKey.self) { $0 = [:] }
                    card(item, tile: tile ? CGRect(x: 0, y: 0, width: source.width, height: source.height) : nil)
                        // Redovi iz gornje kartice se ovde ne mere kao izvori.
                        .transformPreference(SourceFramesKey.self) { $0 = [:] }
                        .frame(width: width)
                        .fixedSize(horizontal: false, vertical: true)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(key: CardHeightKey.self, value: proxy.size.height)
                            }
                        }
                        .scaleEffect(open || tile || same ? 1 : source.width / width, anchor: .topLeading)
                        .opacity(open || same ? 1 : 0)
                }
                .frame(width: rect.width, height: rect.height, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .shadow(color: Theme.ink.opacity(open ? 0.22 : 0), radius: 28, y: 14)
                .opacity(faced || open ? 1 : 0)
                .modifier(LiftTilt(progress: reduceMotion ? 0 : (open ? 1 : 0)))
                .offset(y: pull)
                .animation(.spring(duration: 0.35, bounce: 0.2), value: pull)
                .position(x: rect.midX, y: rect.midY)
                // Kad se promeni predlog, kartica mirno pređe na novu visinu.
                .animation(.snappy(duration: 0.25), value: cardHeight)
                .gesture(cardDrag(item))
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { detail = nil }
            }
        }
    }

    /// Nadole zatvara (kartica pri tome ide za prstom). Levo i desno menjaju podatak, a na predlogu sam predlog.
    private func cardDrag(_ item: HomeDetail) -> some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .updating($pull) { value, state, _ in
                if abs(value.translation.height) > abs(value.translation.width) {
                    state = max(0, value.translation.height) * 0.7
                }
            }
            .onEnded { value in
                let move = value.translation
                if abs(move.height) > abs(move.width) {
                    if move.height > 50 || value.predictedEndTranslation.height > 160 {
                        detail = nil
                    }
                } else if abs(move.width) > 40, abs(move.width) > abs(move.height) * 1.5 {
                    if item == .suggestion {
                        if move.width < 0 {
                            nextSuggestion()
                        } else {
                            suggestions.previous()
                        }
                        return
                    }
                    let all = HomeDetail.order
                    guard let index = all.firstIndex(of: item) else { return }
                    let next = index + (move.width < 0 ? 1 : -1)
                    if all.indices.contains(next) {
                        detail = all[next]
                    }
                }
            }
    }

    @ViewBuilder
    private var statusBanner: some View {
        switch health.status {
        case .unavailable:
            banner(L("Apple Health nije dostupan na ovom uređaju. Pokreni aplikaciju na iPhone-u, ne u simulatoru."))
        case .failed(let message):
            banner(L("Čitanje iz Apple Health-a nije uspelo: \(message)"))
        // Dok se čita, nema poruke: brojevi su crtice i popune se na mestu, pa stranica ne skače.
        default:
            EmptyView()
        }
    }

    private func banner(_ text: String) -> some View {
        Text(text)
            .font(.app(.note))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Gornja kartica

    private var eaten: Int { meals.eatenToday.totalKcal }

    private var intakeLine: String {
        if meals.eatenToday.isEmpty { return L("Još ništa nije uneto danas.") }
        let left = Int(kcalGoal) - eaten
        return left >= 0 ? L("Ostaje ") + Fmt.number(left) + " kcal" : L("Preko cilja za ") + Fmt.number(-left) + " kcal"
    }

    /// Dodir bilo gde na kartici je razvija; potrošnja i koraci su njen deo.
    private var hero: some View {
        heroContent
            .background(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).fill(Theme.peach).shadow(color: Theme.peachShadow, radius: 13, y: 10))
            .contentShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
            .onTapGesture { toggle(.intake) }
            .sourceFrame(.intake)
            // Dok je kartica otvorena, ona je ta gornja kartica.
            .opacity(shown == .intake ? 0 : 1)
    }

    private var heroContent: some View { heroBody() }

    /// Sadržaj gornje kartice. Na početnoj je sklopljena; u detaljima je to ista kartica, a ispod svakog reda
    /// se razvije ono što ga objašnjava: obroci i sedam dana ispod unosa, razlaganje ispod potrošnje,
    /// ostali makrosi i koraci ispod proteina i koraka. Redovi koji se već vide ostaju isti.
    private func heroBody(expanded: Bool = false, inCard: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                if inCard {
                    IntakeHead(eaten: eaten, goal: Int(kcalGoal), line: intakeLine)
                        .overlay(alignment: .topTrailing) {
                            HStack(spacing: DetailCorner.gap) {
                                DetailRoundButton(symbol: "info", label: L("Šta je ovaj podatak"), active: showInfo, fill: Self.heroBox) {
                                    withAnimation(.snappy(duration: 0.25)) { showInfo.toggle() }
                                }
                                DetailRoundButton(symbol: "xmark", label: L("Zatvori"), fill: Self.heroBox) { detail = nil }
                            }
                            // Sadržaj kartice je uvučen 16 sa strane i 14 odozgo; dugmad staju u isti ugao kao na ostalim karticama.
                            .offset(x: 16 - DetailCorner.trailing, y: DetailCorner.top - 14)
                            .opacity(expanded ? 1 : 0)
                        }
                    Unfold(open: expanded) {
                        intakeMore.padding(.top, 10)
                    }
                } else {
                    IntakeHead(eaten: eaten, goal: Int(kcalGoal), line: intakeLine)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(L("Uneto \(eaten) od \(Fmt.number(kcalGoal)) kcal. Prikaži detalje."))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { toggle(.intake) }
                }
            }

            if showBurn {
                VStack(alignment: .leading, spacing: 0) {
                    burnRow
                        .allowsHitTesting(!inCard)
                    if inCard {
                        Unfold(open: expanded) {
                            burnMore.padding(.top, 8)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Space.row) {
                    pill(symbol: "drop", value: Fmt.number(meals.eatenToday.totalProtein), goal: Fmt.number(proteinGoal) + " g", label: L("Proteini"), metric: nil)
                    pill(symbol: Metric.steps.symbol, value: Metric.steps.text(health.today(.steps)), goal: Fmt.number(stepGoal), label: L("Koraci"), metric: .steps)
                }
                .allowsHitTesting(!inCard)
                if inCard {
                    Unfold(open: expanded) {
                        pillsMore.padding(.top, 8)
                    }
                }
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.ink)
    }

    private static let heroBox = Color.white.opacity(0.6)

    /// Sedam dana unosa, od najstarijeg do današnjeg. Dan bez upisanog obroka nema vrednost.
    private var intakeWeek: [DayValue] {
        let calendar = Calendar.current
        let today = FoodDay.start(of: .now)
        return (0..<7).reversed().compactMap { back -> DayValue? in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let total = meals.eaten(on: day).totalKcal
            return DayValue(date: day, value: total > 0 ? Double(total) : nil)
        }
    }

    /// Ispod unosa: od čega se današnji broj sastoji i kako stoji prema prethodnim danima.
    @ViewBuilder
    private var intakeMore: some View {
        let today = meals.eatenToday
        let shownMeals = Array(today.suffix(4))
        let earlier = today.dropLast(shownMeals.count)
        let days = intakeWeek
        let values = days.compactMap(\.value)

        VStack(alignment: .leading, spacing: 10) {
            if showInfo {
                Text(L("Unos je zbir obroka sa stranice Obrok, a cilj je iz plana u Nalogu. Potrošnja i koraci stižu iz Apple Health-a."))
                    .font(.app(.body))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }

            if !today.isEmpty {
                VStack(spacing: 0) {
                    if !earlier.isEmpty {
                        mealLine(time: "+\(earlier.count)", name: L("ranije danas"), kcal: Array(earlier).totalKcal)
                    }
                    ForEach(shownMeals) { meal in
                        mealLine(time: Fmt.time(meal.date), name: meal.name, kcal: meal.kcal)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.peachSoft))
            }

            if !values.isEmpty {
                WeekBars(week: days, title: L("Unos u kcal"), barColor: Color.white.opacity(0.75))
            }
        }
    }

    private func mealLine(time: String, name: String, kcal: Int) -> some View {
        HStack(spacing: Space.row) {
            Text(time)
                .font(.app(.captionStrong))
                .monospacedDigit()
                .foregroundStyle(Theme.peachInk)
                .frame(width: 40, alignment: .leading)
            Text(name)
                .font(.app(.action))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(Fmt.number(kcal))
                .font(.app(.action))
                .monospacedDigit()
        }
        .frame(minHeight: 30)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(kcal) kcal")
    }

    /// Ispod potrošnje: od čega se sastoji i koliki je prosek.
    private var burnMore: some View {
        let total = health.today(.burn)
        let workout = health.workoutEnergyToday ?? 0
        let movement = total.map { max(0, $0 - workout) }
        let values = health.week(.burn).compactMap(\.value)
        let average = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        return DetailStats(
            items: [
                DetailStat(label: L("Kretanje"), value: Metric.burn.text(movement)),
                DetailStat(label: L("Trening"), value: Fmt.number(workout)),
                DetailStat(label: L("Prosek 7 dana"), value: Metric.burn.text(average)),
            ],
            boxFill: Self.heroBox,
            labelColor: Theme.peachInk
        )
    }

    /// Ispod proteina i koraka: ostali makrosi i koraci kroz nedelju.
    private var pillsMore: some View {
        let today = meals.eatenToday
        let proteinLeft = max(0, Int(proteinGoal) - today.totalProtein)
        let steps = health.week(.steps).compactMap(\.value)
        let stepAverage = steps.isEmpty ? nil : steps.reduce(0, +) / Double(steps.count)
        let stepsLeft = health.today(.steps).map { max(0, stepGoal - $0) }
        return VStack(spacing: 8) {
            DetailStats(
                items: [
                    DetailStat(label: L("Proteina još"), value: Fmt.number(proteinLeft) + " g"),
                    DetailStat(label: L("Ugljeni h."), value: Fmt.number(today.totalCarbs) + " g"),
                    DetailStat(label: L("Masti"), value: Fmt.number(today.totalFat) + " g"),
                ],
                boxFill: Self.heroBox,
                labelColor: Theme.peachInk
            )
            DetailStats(
                items: [
                    DetailStat(label: L("Koraka još"), value: Metric.steps.text(stepsLeft)),
                    DetailStat(label: L("Prosek 7 dana"), value: Metric.steps.text(stepAverage)),
                    DetailStat(label: L("Najviše"), value: Metric.steps.text(steps.max())),
                ],
                boxFill: Self.heroBox,
                labelColor: Theme.peachInk
            )
        }
    }

    /// Potrošeno danas, razloženo na kretanje i trening.
    private var burnRow: some View {
        let total = health.today(.burn)
        let workout = health.workoutEnergyToday ?? 0
        let movement = total.map { max(0, $0 - workout) }
        return Button {
            toggle(.intake)
        } label: {
            HStack(spacing: Space.row) {
                Image(systemName: Metric.burn.symbol)
                    .font(.symbol(16))
                Text(Metric.burn.text(total))
                    .font(.app(.card))
                    .contentTransition(.numericText())
                Text(L("potrošeno"))
                    .font(.app(.label))
                    .foregroundStyle(Theme.peachInk)
                Spacer(minLength: 0)
                Label(Metric.burn.text(movement), systemImage: "shoeprints.fill")
                    .font(.app(.action))
                Label(Fmt.number(workout), systemImage: "dumbbell")
                    .font(.app(.action))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.peachSoft))
        }
        .buttonStyle(.plain)
        .sourceFrame(.metric(.burn))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Potrošeno \(Metric.burn.text(total)) kcal: kretanje \(Metric.burn.text(movement)), trening \(Fmt.number(workout)). Prikaži detalje."))
    }

    private func pill(symbol: String, value: String, goal: String, label: String, metric: Metric?) -> some View {
        Button {
            if metric != nil { toggle(.intake) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: symbol)
                    .font(.symbol(15))
                Text(value)
                    .font(.app(.card))
                    .contentTransition(.numericText())
                Text("/ " + goal)
                    .font(.app(.label))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.card))
        }
        .buttonStyle(.plain)
        .allowsHitTesting(metric != nil)
        .background {
            if let metric {
                Color.clear.sourceFrame(.metric(metric))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("\(label): \(value) od \(goal)"))
    }

    // MARK: Kockice

    private var tiles: some View {
        HStack(spacing: 6) {
            ForEach(tileMetrics) { metric in
                Button {
                    toggle(.metric(metric))
                } label: {
                    tileFace(metric)
                        .frame(maxWidth: .infinity, minHeight: 74)
                        .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(metric.tint).shadow(color: Theme.shadow, radius: 8, y: 5))
                }
                .buttonStyle(.plain)
                .sourceFrame(.metric(metric))
                // Dok je kartica otvorena, ona je ta kockica.
                .opacity(shown == .metric(metric) ? 0 : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("\(metric.title): \(metric.textWithUnit(tileValue(metric))). \(spokenMeaning(metric)). Prikaži detalje."))
            }
        }
    }

    /// Za VoiceOver: vrsta broja i dan zajedno, jer se kockica čita kao jedna celina.
    private func spokenMeaning(_ metric: Metric) -> String {
        let day = tileDay(metric)
        return [metric.meaning(day), metric.when(day)].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func tileFace(_ metric: Metric) -> some View {
        let value = tileValue(metric)
        return VStack(spacing: 3) {
            Image(systemName: metric.symbol)
                .font(.symbol(17))
                .frame(height: 20)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(metric.text(value))
                    .font(.app(.value))
                    .contentTransition(.numericText())
                if value != nil {
                    Text(metric.shortUnit)
                        .font(.app(.micro))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            // Broj bez ovoga ne kaže da li je sadašnji, dnevni ili od sinoć.
            Text(metric.when(tileDay(metric)))
                .font(.app(.micro))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 14)
        }
    }

    // MARK: Navike

    /// Do tri pločice. Prazno mesto je dugme za dodavanje; bez ijedne navike to je jedan nizak red.
    private var habitTiles: some View {
        let habits = HabitStore.shared.habits
        return HStack(spacing: Space.row) {
            ForEach(habits) { habit in
                Button {
                    toggle(.habit(habit.id))
                } label: {
                    HabitFace(habit: habit)
                        .frame(maxWidth: .infinity, minHeight: 98)
                        .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 8, y: 5))
                }
                .buttonStyle(.plain)
                .sourceFrame(.habit(habit.id))
                .opacity(shown == .habit(habit.id) ? 0 : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HabitFace.spoken(habit))
            }
            if habits.count < HabitStore.limit {
                Button {
                    Haptics.tap()
                    habitFocus = nil
                    showHabits = true
                } label: {
                    HStack(spacing: Space.row) {
                        Image(systemName: "plus")
                            .font(.symbol(15, .bold))
                        if habits.isEmpty {
                            Text(L("Dodaj naviku"))
                                .font(.app(.action))
                        }
                    }
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: habits.isEmpty ? .infinity : 56, minHeight: habits.isEmpty ? 48 : 98)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                            .strokeBorder(Theme.navIdle.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                    .contentShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Dodaj naviku"))
            }
        }
    }

    // MARK: Nedelja

    /// Pregled koji je spreman, a još nije otvoren.
    private var readyWeek: WeekReview? {
        guard let start = WeekReview.ready(), seenWeek != start.timeIntervalSince1970 else { return nil }
        return WeekReview.make(start: start, health: health, meals: meals, logs: logs)
    }

    /// Na mestu predloga, dok se pregled ne otvori. Dodir vodi u razgovor, gde stoji ceo pregled.
    private func weekNotice(_ review: WeekReview) -> some View {
        NoticeCard(
            label: review.range,
            name: L("Tvoja nedelja") + (review.headline.map { ": " + $0 } ?? ""),
            why: review.finding?.title ?? L("Ništa nije kočilo. Ponovi istu nedelju."),
            symbol: "chevron.up",
            symbolLabel: L("Otvori pregled nedelje"),
            hint: L("Otvori pregled nedelje"),
            marks: {},
            onSymbol: openWeek,
            onOpen: openWeek
        )
    }

    /// Dogovor koji danas nešto traži. Dugme u uglu ga skloni do sutra i vrati predlog.
    private var dealNow: DealNow? {
        guard dealHidden != FoodDay.start(of: .now).timeIntervalSince1970 else { return nil }
        return DealNow.current(health: health, meals: meals, logs: logs)
    }

    private func dealCard(_ deal: DealNow) -> some View {
        NoticeCard(
            label: L("Dogovor"),
            name: deal.name,
            why: deal.why,
            symbol: "arrow.triangle.2.circlepath",
            symbolLabel: L("Prikaži predlog"),
            hint: L("Otvori pregled nedelje"),
            marks: { DealMarks(marks: deal.marks) },
            onSymbol: {
                Haptics.tap()
                withAnimation(.snappy(duration: 0.3)) { dealHidden = FoodDay.start(of: .now).timeIntervalSince1970 }
            },
            onOpen: openWeek
        )
    }

    // MARK: Predlog asistenta

    /// Da li je danas loš dan, po snu, zauzetim terminima ili po tome što je korisnik rekao.
    private var minimalReason: MinimalDay.Reason? {
        MinimalDay.reason(sleep: health.today(.sleep), busyMinutes: calendar.busyMinutes)
    }

    private var moment: Moment {
        Moment.current(mealsToday: meals.eatenToday.count, minimal: minimalReason != nil)
    }

    /// Predlog se pravi iznova kad se promeni dan, trenutak dana, broj unetih obroka ili se doda ključ.
    private var suggestionKey: String {
        let day = Calendar.current.startOfDay(for: Date.now).timeIntervalSince1970
        // Nova beleška ili započet trening menjaju ono što asistent ima da kaže, pa traže nov predlog.
        let today = Calendar.current.startOfDay(for: Date.now)
        // I svaka promena cilja ili dogovora oko navika: predlog mora da važi za ono što korisnik sada hoće.
        let goal = "\(Plan.maintains)/\(wake)/\(trainingTime)/\(Plan.targetWeight)/\(Plan.weeks)/\(PlanProgress.began?.timeIntervalSince1970 ?? 0)"
        let trained = !health.workoutsToday.isEmpty || logs.contains { $0.day == today && $0.setsDone > 0 }
        return "\(Int(day))|\(moment.rawValue)|\(meals.eatenToday.count)|\(AssistantLink.isReady)|\(linkVersion)|\(AssistantMemory.shared.notes.count)|\(trained)|\((HabitStore.shared.atRisk() ?? HabitStore.shared.due())?.id.uuidString ?? "")|\(minimalReason != nil)|\(AppLanguage.shared.current.rawValue)|\(HabitStore.shared.fingerprint)|\(WeekPacts.shared.pact(for: HabitStore.weekStart(.now))?.change.text ?? "")|\(goal)"
    }

    private var snapshot: String {
        AssistantContext.snapshot(health: health, meals: meals, logs: logs, context: context, busy: calendar.busyLine, minimal: MinimalDay.line(minimalReason))
    }

    /// Opšta pravila za ovaj trenutak, sastavljena na telefonu. Prvo se vidi dok Claudeov predlog ne stigne.
    private var generalRules: [Suggestion] {
        let today = meals.eatenToday
        return SuggestionStore.generalRules(
            moment: moment,
            eatenKcal: today.totalKcal,
            eatenProtein: today.totalProtein,
            mealsToday: today.count,
            progress: PlanProgress.now(health: health.weightLatest, measuredAt: health.weightLatestDate)
        )
    }

    private func loadSuggestion() async {
        guard let fallback = generalRules.first else { return }
        await suggestions.load(
            key: suggestionKey,
            moment: moment,
            fallback: fallback,
            ready: { health.status != .idle && health.status != .loading },
            snapshot: { snapshot }
        )
    }

    /// Sledeći savet: od Claudea kad je asistent povezan, inače sledeće opšte pravilo.
    private func nextSuggestion() {
        Haptics.tap()
        let rules = generalRules
        Task { await suggestions.another(moment: moment, snapshot: snapshot, rules: rules) }
    }

    /// Brojevi na koje se predlog oslanja, za karticu sa detaljima.
    private var suggestionFacts: [DetailStat] {
        let today = meals.eatenToday
        let left = Int(kcalGoal) - today.totalKcal
        let leftText = left >= 0 ? Fmt.number(left) + " kcal" : "+" + Fmt.number(-left) + " kcal"
        switch moment {
        case .morning:
            return [
                DetailStat(label: L("Unos"), value: Fmt.number(kcalGoal) + " kcal"),
                DetailStat(label: L("Proteini"), value: Fmt.number(proteinGoal) + " g"),
                DetailStat(label: L("Koraci"), value: Fmt.number(stepGoal)),
            ]
        case .meal:
            return [
                DetailStat(label: left >= 0 ? L("Ostaje") : L("Preko cilja"), value: leftText),
                DetailStat(label: L("Proteina još"), value: Fmt.number(max(0, Int(proteinGoal) - today.totalProtein)) + " g"),
                DetailStat(label: L("Obroka danas"), value: Fmt.number(today.count)),
            ]
        case .habit:
            guard let habit = HabitStore.shared.atRisk() else { return [] }
            return [
                DetailStat(label: L("Ove nedelje"), value: habit.limit == 0 ? "\(HabitStore.shared.used(habit))×" : "\(HabitStore.shared.used(habit)) / \(habit.limit)"),
                DetailStat(label: L("Niz"), value: L("\(HabitStore.shared.streak(habit)) d.")),
                DetailStat(label: left >= 0 ? L("Ostaje") : L("Preko cilja"), value: leftText),
            ]
        case .keep:
            guard let habit = HabitStore.shared.due() else { return [] }
            return HabitStore.shared.weekStats(habit)
        case .minimal:
            return [
                DetailStat(label: L("Zašto"), value: minimalReason.map(MinimalDay.text) ?? "–"),
                DetailStat(label: L("Proteina još"), value: Fmt.number(max(0, Int(proteinGoal) - today.totalProtein)) + " g"),
                DetailStat(label: L("Koraci"), value: Metric.steps.text(health.today(.steps))),
            ]
        case .evening:
            // Vremena su već u samom predlogu; ovde su brojevi iz kojih se vidi koliko san trenutno drži.
            let nights = health.week(.sleep).compactMap(\.value)
            let average = nights.isEmpty ? nil : nights.reduce(0, +) / Double(nights.count)
            return [
                DetailStat(label: L("San sinoć"), value: Metric.sleep.textWithUnit(health.today(.sleep))),
                DetailStat(label: L("Prosek 7 dana"), value: Metric.sleep.textWithUnit(average)),
                DetailStat(label: L("Koraci danas"), value: Metric.steps.text(health.today(.steps))),
            ]
        }
    }

    /// Savet, bez dugmeta za upis. Dodir otvara detalje; prevlačenje ulevo traži drugi predlog, udesno vraća prethodni.
    @ViewBuilder
    private var suggestionCard: some View {
        if let item = suggestions.current {
            suggestionContent(item)
                .background(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).fill(Theme.ink).shadow(color: Theme.ink.opacity(0.3), radius: 15, y: 12))
                .contentShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
                .onTapGesture {
                    swipeLock.tap { toggle(.suggestion) }
                }
                .animation(.snappy(duration: 0.3), value: item)
                .simultaneousGesture(suggestionSwipe)
                .sourceFrame(.suggestion)
                // Dok je kartica otvorena, ona je taj predlog.
                .opacity(shown == .suggestion ? 0 : 1)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L("Predlog asistenta"))
                .accessibilityAction(named: L("Prikaži detalje")) { toggle(.suggestion) }
        }
    }

    /// Sadržaj kartice predloga. U detaljima je to ista kartica: gore desno se pojavi zatvaranje, kao na ostalim
    /// karticama, a ispod saveta se razviju brojevi na koje se oslanja i prethodni savet.
    private func suggestionContent(_ item: Suggestion, expanded: Bool = false, inCard: Bool = false) -> some View {
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Space.row) {
                Image(systemName: "sparkles")
                    .font(.symbol(15, .bold))
                    .foregroundStyle(Theme.accent)
                Text(item.label)
                    .font(.app(.label))
                    .foregroundStyle(Theme.suggestionMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    // Dugme ostaje na mestu i dok se savet sprema; tada ikona pulsira.
                    Button {
                        nextSuggestion()
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.symbol(14, .bold))
                            .symbolEffect(.pulse, options: .repeating, isActive: suggestions.isLoading)
                            .foregroundStyle(Theme.ground)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Theme.darkTile))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(suggestions.isLoading)
                    .accessibilityLabel(suggestions.isLoading ? L("Asistent sprema savet") : L("Sledeći savet"))

                    if inCard {
                        // Zatvaranje je skroz desno, iste veličine i na istom mestu kao na ostalim karticama; sledeći savet mu se pomeri u stranu.
                        DetailRoundButton(symbol: "xmark", label: L("Zatvori"), fill: Theme.darkTile, ink: Theme.ground) { detail = nil }
                        .padding(.leading, DetailCorner.gap)
                        .frame(width: expanded ? 44 + DetailCorner.gap : 0, alignment: .leading)
                        .clipped()
                        .opacity(expanded ? 1 : 0)
                        .allowsHitTesting(expanded)
                        .accessibilityHidden(!expanded)
                        .accessibilityLabel(L("Zatvori"))
                    }
                }
            }
            Text(item.name)
                .font(.app(.card))
                .foregroundStyle(Color.white)
            if !item.meta.isEmpty {
                Text(item.meta)
                    .font(.app(.label))
                    .foregroundStyle(Theme.suggestionMuted)
            }
            if !item.why.isEmpty {
                Text(item.why)
                    .font(.app(.body))
                    .foregroundStyle(Theme.suggestionBody)
                    .padding(.top, 4)
                    .padding(.trailing, 6)
            }
        }
        if inCard {
            Unfold(open: expanded) {
                suggestionMore
                    .padding(.top, 12)
                    .padding(.trailing, 6)
            }
        }
      }
        .padding(.top, DetailCorner.top)
        .padding(.leading, 16)
        .padding(.trailing, DetailCorner.trailing)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var suggestionMore: some View {
        // Broj koga nema (na primer san bez sata) se ne prikazuje kao crtica.
        let facts = suggestionFacts.filter { $0.value != "–" }
        return VStack(alignment: .leading, spacing: 10) {
            if !facts.isEmpty {
                DetailStats(items: facts, boxFill: Theme.darkTile, labelColor: Theme.suggestionMuted)
                    .foregroundStyle(Color.white)
            }
            if suggestions.hasPrevious {
                DetailRoundButton(symbol: "arrow.uturn.backward", label: L("Prethodni savet"), fill: Theme.darkTile, ink: Theme.ground) {
                    suggestions.previous()
                }
            }
        }
    }

    private var suggestionSwipe: some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($suggestionDragging) { value, state, _ in
                if abs(value.translation.width) > abs(value.translation.height) * 1.4 {
                    state = true
                }
            }
            .onEnded { value in
                let move = value.translation
                guard abs(move.width) > abs(move.height) * 1.4 else { return }
                if move.width < -50 {
                    nextSuggestion()
                } else if move.width > 50 {
                    suggestions.previous()
                }
            }
    }

    /// Dodir na ono što je već otvoreno ga zatvara.
    private func toggle(_ item: HomeDetail) {
        Haptics.tap()
        detail = detail == item ? nil : item
    }

    /// Jedna težina svuda: važi novije od merenja iz Health-a i unosa u aplikaciji.
    private var currentWeight: Double {
        WeightSync.current(profile: profileWeight, setAt: weightSetAt, health: health.weightLatest, measuredAt: health.weightLatestDate)
    }

    private func tileValue(_ metric: Metric) -> Double? {
        switch metric {
        case .weight: return currentWeight
        case .restingHR: return health.recent(metric)?.value
        default: return health.today(metric)
        }
    }

    /// Dan kome pripada broj sa kockice; `nil` kad težina nije ni izmerena ni upisana.
    private func tileDay(_ metric: Metric) -> Date? {
        switch metric {
        case .weight:
            if let measured = health.weightLatestDate, measured.timeIntervalSince1970 >= weightSetAt { return measured }
            return weightSetAt > 0 ? Date(timeIntervalSince1970: weightSetAt) : nil
        case .restingHR: return health.recent(metric)?.date
        default: return Calendar.current.startOfDay(for: .now)
        }
    }
}

/// Sadržaj kartice sa detaljima jednog broja, u boji njegove kockice.
struct MetricCard: View {
    let metric: Metric
    let health: HealthStore
    /// Vrednost sa kockice i dan kome pripada.
    var current: Double?
    var day: Date?
    /// Mesto kockice unutar kartice, u levom uglu. Kad postoji, ikonu i broj crta sama kockica,
    /// a kartica desno dodaje dugmad i ispod nje detalje.
    var tile: CGRect?
    @Binding var showInfo: Bool
    var onClose: () -> Void

    /// Bela kockica (puls) daje belu karticu, pa unutrašnja polja moraju da budu u boji podloge.
    private var isPlain: Bool { metric == .restingHR }
    private var boxFill: Color { isPlain ? Theme.ground : Color.white.opacity(0.6) }
    private var barFill: Color { isPlain ? Theme.peach : Color.white.opacity(0.75) }

    var body: some View {
        let week = health.week(metric)
        let values = week.compactMap(\.value)
        let todayValue = current
        let average = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)

        VStack(alignment: .leading, spacing: 0) {
            if let tile {
                // Red kockice: ikona i broj su levo, dugmad desno, zatvaranje poslednje.
                HStack(spacing: 0) {
                    Color.clear.frame(width: tile.maxX + 4)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(metric.title)
                            .font(.app(.strong))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        Text(metric.meaning(day))
                            .font(.app(.label))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: DetailCorner.trailing + 2 * 44 + DetailCorner.gap)
                }
                    .frame(height: tile.height)
                    .overlay(alignment: .topTrailing) {
                        HStack(spacing: DetailCorner.gap) {
                            DetailRoundButton(symbol: "info", label: L("Šta je ovaj podatak"), active: showInfo, fill: boxFill) {
                                withAnimation(.snappy(duration: 0.25)) { showInfo.toggle() }
                            }
                            DetailRoundButton(symbol: "xmark", label: L("Zatvori"), fill: boxFill, action: onClose)
                        }
                        .padding(.top, DetailCorner.top)
                        .padding(.trailing, DetailCorner.trailing)
                    }
            }

            VStack(alignment: .leading, spacing: 10) {
                if tile == nil {
                    DetailHeader(symbol: metric.symbol, title: metric.title, info: metric.source, boxFill: boxFill, showInfo: $showInfo, onClose: onClose)

                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(metric.textWithUnit(todayValue))
                            .font(.app(.number))
                            .contentTransition(.numericText())
                        if let average {
                            Label(metric.text(average), systemImage: "chart.bar.fill")
                                .font(.app(.label))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(boxFill))
                                .accessibilityLabel(L("Prosek sedam dana \(metric.text(average))"))
                        }
                    }
                } else if showInfo {
                    Text(metric.source)
                        .font(.app(.body))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                }

                if values.isEmpty {
                    if health.status == .notAsked {
                        ConnectHealth(health: health)
                    } else {
                        Label(L("Nema podataka za sedam dana"), systemImage: "chart.bar.xaxis")
                            .font(.app(.label))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                    }
                } else {
                    WeekBars(week: week, metric: metric, barColor: barFill)
                }

                DetailStats(items: stats(values: values, average: average), boxFill: boxFill)

                // Mirovanje je iznad, a ovo je sve od ponoći: san, posao i trening.
                if metric == .restingHR, let pulse = health.pulseToday {
                    PulseStats(title: L("Puls danas"), pulse: pulse, period: L("ceo dan"), boxFill: boxFill)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, tile == nil ? 14 : 2)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(metric.title): \(metric.textWithUnit(todayValue))")
    }

    private func stats(values: [Double], average: Double?) -> [DetailStat] {
        if metric == .restingHR {
            return [
                DetailStat(label: L("Prosek 7 dana"), value: metric.text(average)),
                DetailStat(label: "HRV", value: health.hrvLatest.map { Fmt.number($0) + " ms" } ?? "–"),
                DetailStat(label: L("Kondicija"), value: health.vo2MaxLatest.map { Fmt.number($0, digits: 1) } ?? "–"),
            ]
        }
        return [
            DetailStat(label: L("Prosek 7 dana"), value: metric.textWithUnit(average)),
            DetailStat(label: L("Najviše"), value: metric.textWithUnit(values.max())),
            DetailStat(label: L("Najmanje"), value: metric.textWithUnit(values.min())),
        ]
    }
}

/// Jedno polje sa brojem u kartici sa detaljima.
struct DetailStat {
    let label: String
    let value: String
    /// Kad je izmereno ili na šta se odnosi, ispod broja.
    var note: String?
}

/// Najniži, prosečan i najviši puls, sa vremenom ispod broja. Isti je za dan i za trening.
struct PulseStats: View {
    let title: String
    let pulse: PulseRange
    /// Na šta se odnosi prosek: ceo dan ili ceo trening.
    let period: String
    let boxFill: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.app(.label))
                .foregroundStyle(Theme.muted)
            DetailStats(items: [
                DetailStat(label: L("Najmanje"), value: Fmt.number(pulse.low), note: Fmt.time(pulse.lowAt)),
                DetailStat(label: L("Prosek"), value: Fmt.number(pulse.average), note: period),
                DetailStat(label: L("Najviše"), value: Fmt.number(pulse.high), note: Fmt.time(pulse.highAt)),
            ], boxFill: boxFill)
        }
    }
}

/// Red polja sa brojevima, isti u svim karticama sa detaljima.
struct DetailStats: View {
    let items: [DetailStat]
    let boxFill: Color
    var labelColor = Theme.muted

    var body: some View {
        HStack(spacing: Space.row) {
            ForEach(items, id: \.label) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.label)
                        .font(.app(.caption))
                        .foregroundStyle(labelColor)
                    Text(item.value)
                        .font(.app(.strong))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    // Kad ga ima bar jedno polje, ostala čuvaju isto mesto, da budu iste visine.
                    if items.contains(where: { $0.note != nil }) {
                        Text(item.note ?? " ")
                            .font(.app(.micro))
                            .foregroundStyle(labelColor)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .background(RoundedRectangle(cornerRadius: Radius.box, style: .continuous).fill(boxFill))
            }
        }
    }
}

/// Okruglo dugme sa ikonom u kartici sa detaljima; polje dodira je 44 tačke.
/// Gde na otvorenoj kartici stoje dugmad: isti ugao na svakoj, sa zatvaranjem skroz desno.
/// Mere su za polje dodira od 44 tačke; krug u njemu je 36.
enum DetailCorner {
    static let top: CGFloat = 10
    static let trailing: CGFloat = 12
    static let gap: CGFloat = 8
}

struct DetailRoundButton: View {
    let symbol: String
    let label: String
    var active = false
    var fill: Color
    var ink = Theme.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.symbol(14, .bold))
                .foregroundStyle(active ? Theme.ground : ink)
                .frame(width: 36, height: 36)
                .background(Circle().fill(active ? Theme.ink : fill))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Vrh kartice sa detaljima: ikona, naziv, objašnjenje iza „i" i zatvaranje.
struct DetailHeader: View {
    let symbol: String
    let title: String
    let info: String
    let boxFill: Color
    @Binding var showInfo: Bool
    var onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.symbol(16))
                .frame(width: 36, height: 36)
                .background(Circle().fill(boxFill))
            Text(title)
                .font(.app(.card))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            DetailRoundButton(symbol: "info", label: L("Šta je ovaj podatak"), active: showInfo, fill: boxFill) {
                withAnimation(.snappy(duration: 0.25)) { showInfo.toggle() }
            }
            DetailRoundButton(symbol: "xmark", label: L("Zatvori"), fill: boxFill, action: onClose)
        }

        if showInfo {
            Text(info)
                .font(.app(.body))
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
        }
    }
}

/// Naslovni red unosa: plamen, uneto prema cilju i red ispod. Isti je na gornjoj kartici i u njenim detaljima,
/// pa pri otvaranju ostaje na mestu, u istoj veličini.
struct IntakeHead: View {
    let eaten: Int
    let goal: Int
    let line: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline, spacing: Space.row) {
                Image(systemName: "flame")
                    .font(.symbol(26))
                Text(Fmt.number(eaten))
                    .font(.app(.hero))
                    .contentTransition(.numericText())
                Text("/ " + Fmt.number(goal))
                    .font(.app(.medium))
                    .foregroundStyle(Theme.peachInk)
                Spacer(minLength: 0)
            }
            Text(line)
                .font(.app(.note))
                .foregroundStyle(Theme.peachInk)
        }
    }
}

/// Deo kartice koji se razvija ispod reda kome pripada. Sklopljen nema visinu, pa redovi stoje kao na početnoj.
struct Unfold<Content: View>: View {
    let open: Bool
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: open ? nil : 0, alignment: .top)
            .clipped()
            .opacity(open ? 1 : 0)
            .allowsHitTesting(open)
            .accessibilityHidden(!open)
    }
}

/// Kartica se u letu blago nagne i priđe, pa se smiri: na početku i na kraju je ravna.
struct LiftTilt: ViewModifier, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let wave = sin(progress * .pi)
        content
            .rotation3DEffect(.degrees(wave * 14), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.6)
            .scaleEffect(1 + wave * 0.04)
    }
}

/// Gde na stranici stoji element iz kog kartica izrasta.
struct SourceFramesKey: PreferenceKey {
    static var defaultValue: [HomeDetail: CGRect] = [:]

    static func reduce(value: inout [HomeDetail: CGRect], nextValue: () -> [HomeDetail: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

struct CardHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

extension View {
    func sourceFrame(_ item: HomeDetail) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: SourceFramesKey.self, value: [item: proxy.frame(in: .named("today"))])
            }
        }
    }
}

/// Sedam stubića, po jedan za dan. Današnji je taman.
struct WeekBars: View {
    let week: [DayValue]
    let title: String
    let startsAtZero: Bool
    let barColor: Color
    /// Kratak zapis iznad stubića i pun zapis za čitač ekrana.
    let short: (Double) -> String
    let full: (Double?) -> String

    private let barArea: CGFloat = 64

    init(week: [DayValue], metric: Metric, barColor: Color? = nil) {
        self.week = week
        title = metric.title
        startsAtZero = metric.startsAtZero
        self.barColor = barColor ?? metric.barTint
        full = { metric.text($0) }
        switch metric {
        case .steps: short = Self.compact
        default: short = { metric.text($0) }
        }
    }

    /// Zbir bez svog broja u Health-u, na primer unos u kcal.
    init(week: [DayValue], title: String, barColor: Color) {
        self.week = week
        self.title = title
        startsAtZero = true
        self.barColor = barColor
        short = Self.compact
        full = { value in value.map { Fmt.number($0) } ?? "–" }
    }

    /// Hiljade se skraćuju na jednu decimalu, da stanu iznad stubića: 6,4 umesto 6.420.
    private static func compact(_ value: Double) -> String {
        value >= 1000 ? Fmt.number(value / 1000, digits: 1) : Fmt.number(value)
    }

    var body: some View {
        let values = week.compactMap(\.value)
        let top = values.max() ?? 0
        let low = values.min() ?? 0
        let base = startsAtZero ? 0 : max(0, low - max((top - low) * 0.5, 1))
        let span = max(top - base, 0.0001)

        HStack(alignment: .bottom, spacing: Space.row) {
            ForEach(week) { day in
                let isToday = day.id == week.last?.id
                VStack(spacing: 4) {
                    Text(day.value.map { short($0) } ?? " ")
                        .font(.app(.micro))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    RoundedRectangle(cornerRadius: Radius.bar, style: .continuous)
                        .fill(isToday ? Theme.ink : barColor)
                        .frame(height: barHeight(day.value, base: base, span: span))
                    Text(Fmt.dayLetter(day.date))
                        .font(.app(.captionStrong))
                        .foregroundStyle(isToday ? Theme.ink : Theme.muted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: barArea + 40, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private func barHeight(_ value: Double?, base: Double, span: Double) -> CGFloat {
        guard let value else { return 0 }
        let fraction = min(1, max(0, (value - base) / span))
        return max(6, barArea * CGFloat(fraction))
    }

    private var summary: String {
        let parts = week.map { Fmt.dayLetter($0.date) + " " + full($0.value) }
        return title + L(", poslednjih sedam dana: ") + parts.joined(separator: ", ")
    }
}
