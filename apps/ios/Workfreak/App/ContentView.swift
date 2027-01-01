import SwiftData
import SwiftUI

/// Četiri glavne stranice. Redosled je isti kao redosled ikonica u traci.
enum Page: Int, CaseIterable, Identifiable {
    case today
    case schedule
    case meal
    case training

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .today: return L("Danas")
        case .schedule: return L("Raspored")
        case .meal: return L("Obrok")
        case .training: return L("Trening")
        }
    }

    var symbol: String {
        switch self {
        case .today: return "house"
        case .schedule: return "calendar"
        case .meal: return "fork.knife"
        case .training: return "dumbbell"
        }
    }
}

/// Ljuska aplikacije: svetla stranica leži preko tamne podloge,
/// a traka sa ikonicama i narandžastim dugmetom je na podlozi ispod nje.
/// Naslov lebdi iznad sadržaja; stranice se pomeraju ispod njega.
/// Narandžasto dugme ili potez nagore po traci gura stranicu nagore i otkriva razgovor sa asistentom koji leži ispod nje.
struct ContentView: View {
    @State private var health = HealthStore()
    @State private var calendar = CalendarStore()
    @AppStorage("onboarding.v2.done") private var onboardingDone = false
    /// Korisnik je u Nalogu upravo obrisao sve podatke.
    @State private var erased = false
    @State private var page: Page = .today
    @State private var assistant = AssistantStore()
    @State private var assistantOpen = false
    @State private var detail: HomeDetail?
    /// Otvorena je kartica „Napredak“ na stranici Trening.
    @State private var showProgress = false
    @State private var assistantStart: AssistantStart = .voice
    @State private var swipeLock = SwipeLock()
    @State private var sheetHeight: CGFloat = 0
    @State private var showAccount = false
    /// Podaci se upravo brišu: Nalog mora da ostane otvoren.
    @State private var erasing = false
    @State private var showHabits = false
    /// Brza radnja sa donje trake koju stranica treba da otvori.
    @State private var quick: QuickRequest?
    /// Mesto na koje vodi dodir na vidžet. Čeka da se uvodni ekran skloni.
    @State private var link: AppLink?
    /// Raste kad vidžet odvede sa obroka, da se otvorena kamera skloni.
    @State private var leftMeal = 0
    /// Koliko je pogurana stranica povučena nadole prstom dok je asistent otvoren.
    @State private var closePull: CGFloat = 0
    /// Prst je na poguranoj stranici. Sam se vraća na `false` i kad telefon prekine potez.
    @GestureState private var closing = false
    /// Koliko je stranica podignuta prstom sa donje trake dok je asistent još zatvoren.
    @State private var openPull: CGFloat = 0
    @State private var showWeight = false
    /// Uvodni ekran sa znakom. Prvo pokretanje se podiže tek posle njega.
    @State private var splashDone = false
    @State private var splashHidden = false
    /// Donja zona samog telefona (crtica), bez tastature. Po njoj se ravnaju obe trake.
    @State private var homeInset: CGFloat?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @AppStorage(KeychainStore.changeKey) private var linkVersion = 0

    private var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            cornerRadii: RectangleCornerRadii(topLeading: 0, bottomLeading: Radius.page, bottomTrailing: Radius.page, topTrailing: 0),
            style: .continuous
        )
    }

    /// Koliko stranice viri pri vrhu dok je asistent otvoren. Stranica se ne smanjuje, već se cela pogura nagore.
    /// Uz tastaturu stranica viri manje, da u razgovoru ostane mesta za poslednje poruke.
    private var liftedHeight: CGFloat { keyboardUp ? 96 : 170 }
    @State private var keyboardUp = false

    /// Koliko je stranica podignuta: 1 kad je asistent otvoren, između dok je prst vuče nagore.
    private var lift: Double {
        assistantOpen ? 1 : Double(min(1, openPull / 60))
    }

    /// Traka se spušta u donju sigurnu zonu, da tamni deo ne bude viši nego što mora.
    /// Na telefonu sa crticom na dnu dugmad staju 22 tačke iznad ivice ekrana.
    private func barBottomPadding(safeBottom: CGFloat) -> CGFloat {
        (safeBottom > 0 ? min(max(safeBottom - 12, 8), 30) : 8) + PadWindow.bottom
    }

    /// Tri znaka u zaglavlju početne: Apple Health, sat i asistent.
    private var links: [LinkItem] {
        // Čita se da se znak asistenta osveži kad se on poveže, odveže ili dobije pristanak.
        let _ = linkVersion
        return Links.marks(health: health)
    }

    /// Otvorena je kartica sa detaljima, pa se sve iza nje zatamni.
    private var dimmed: Bool { detail != nil || showProgress }
    private var ground: Color { dimmed ? DetailDim.ground : Theme.ground }

    /// Dok prvo pokretanje nije završeno, ništa se ne traži samo od sebe.
    private func refresh() async {
        guard onboardingDone else { return }
        // Pre čitanja Health-a: ono čeka dok korisnik ne odgovori na upit za dozvolu.
        Plan.upgrade(done: false)
        Lifts.adoptLevel(context)
        await health.load()
        WeightSync.adopt(health: health.weightLatest, measuredAt: health.weightLatestDate)
        Plan.upgrade(done: true)
        // Ko je plan postavio pre nego što se početak čuvao, kreće od danas.
        if PlanProgress.began == nil { PlanProgress.markStart() }
        await calendar.load(askIfNeeded: false)
        // Poslednje, jer na slaboj vezi može da potraje.
        await AgentSync.shared.sync()
    }

    /// Uvod je odigran: skloni ga i pokaži stranicu ili prvo pokretanje.
    private func leaveSplash() async {
        if onboardingDone {
            withAnimation(.easeOut(duration: SplashView.exit)) { splashDone = true }
            try? await Task.sleep(for: .seconds(SplashView.exit))
            splashHidden = true
        } else {
            // Prvo pokretanje se podigne preko znaka, pa se znak skloni ispod njega.
            splashDone = true
            try? await Task.sleep(for: .milliseconds(700))
            splashHidden = true
        }
    }

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
                .colorMultiply(dimmed ? DetailDim.shade : .white)
                .animation(DetailDim.fade, value: dimmed)
            GeometryReader { geo in
                let home = homeInset ?? geo.safeAreaInsets.bottom
                let barBottom = barBottomPadding(safeBottom: home)
                ZStack(alignment: .top) {
                    // Razgovor leži na podlozi, ispod stranice. Stranica ga otkriva kad se pogura nagore.
                    if assistantOpen {
                        AssistantView(
                            store: assistant,
                            health: health,
                            calendar: calendar,
                            start: assistantStart,
                            // Razgovor leži unutar sigurne zone, a donja traka ide do ivice ekrana; razlika ih poravnava.
                            barInset: barBottom - home,
                            openAccount: { showAccount = true },
                            navigate: { page = $0 }
                        ) {
                            assistantOpen = false
                        }
                        .padding(.top, liftedHeight)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        // Dok se stranica vuče nadole, razgovor bledi pod njom.
                        .opacity(1 - 0.7 * Double(min(1, closePull / max(1, sheetHeight - liftedHeight))))
                        // Pri zatvaranju razgovor brzo izbledi i krene nadole, kuda idu i tastatura i stranica. Inače bi traka
                        // za kucanje ostala da visi nasred ekrana dok tastatura odlazi svojim tempom, a stranica pada preko nje.
                        .transition(.asymmetric(
                            insertion: .opacity,
                            removal: .opacity.combined(with: .offset(y: 70)).animation(.easeIn(duration: 0.14))
                        ))
                    }

                    VStack(spacing: 0) {
                        ZStack(alignment: .top) {
                            Pager(page: $page) { item in
                                switch item {
                                case .today: TodayView(health: health, calendar: calendar, detail: $detail, showHabits: $showHabits, openAccount: { showAccount = true }) {
                                    assistantStart = .week
                                    assistantOpen = true
                                }
                                case .schedule: ScheduleView(calendar: calendar)
                                case .meal: MealView(quick: quick, left: leftMeal)
                                case .training: TrainingView(health: health, quick: quick, showProgress: $showProgress)
                                }
                            }

                            TopFade(ground: ground)
                                .animation(DetailDim.fade, value: dimmed)
                            // Naslov potamni sa stranicom; dodir na njega tada zatvara karticu.
                            PageHeader(page: page, dimmed: dimmed, links: page == .today ? links : []) {
                                Haptics.tap()
                                detail = .links
                            } onAvatar: {
                                showAccount = true
                            }
                                .allowsHitTesting(!dimmed)
                                .accessibilityHidden(dimmed)

                            // Hvataljka na donjoj ivici: pokazuje da se podignuta stranica vuče nadole.
                            // Sadržaj pod njom izbledi, da crtica ne stoji preko teksta.
                            ZStack(alignment: .bottom) {
                                LinearGradient(
                                    colors: [ground.opacity(0), ground],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: 36)
                                Capsule()
                                    .fill(Theme.ink.opacity(0.22))
                                    .frame(width: 36, height: 5)
                                    .padding(.bottom, 9)
                            }
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .opacity(lift)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                        .clipShape(sheetShape)
                        .background(sheetShape.fill(Theme.ground).shadow(color: Color.black.opacity(0.4), radius: 18, y: 12).ignoresSafeArea(edges: .top))
                        .background {
                            GeometryReader { proxy in
                                Color.clear
                                    .onAppear { sheetHeight = proxy.size.height }
                                    .onChange(of: proxy.size.height) { _, height in sheetHeight = height }
                            }
                        }
                        .overlay {
                            if assistantOpen {
                                // Deo stranice koji viri: dodir je vraća dole, a može i da se povuče prstom.
                                Color.clear
                                    .contentShape(Rectangle())
                                    .onTapGesture { assistantOpen = false }
                                    .gesture(closeDrag)
                                    .accessibilityLabel(L("Zatvori asistenta"))
                                    .accessibilityAddTraits(.isButton)
                            }
                        }
                        .offset(y: assistantOpen ? -max(0, sheetHeight - liftedHeight) + closePull : -openPull)

                        BottomBar(page: $page, assistantOpen: assistantOpen, onPull: { distance in
                            // Stranica ide za prstom; puštena prenisko vraća se oprugom.
                            if distance > 0 {
                                openPull = min(max(0, sheetHeight - liftedHeight), distance)
                            } else if openPull > 0 {
                                withAnimation(.spring(duration: 0.4, bounce: 0.12)) { openPull = 0 }
                            }
                        }) { start in
                            detail = nil
                            showProgress = false
                            assistantStart = start
                            assistantOpen = true
                            // Stranica nastavlja nagore od mesta gde je prst pustio.
                            openPull = 0
                        } onQuick: { action in
                            runQuick(action)
                        }
                            .padding(.bottom, barBottom)
                            .colorMultiply(dimmed ? DetailDim.shade : .white)
                            .animation(DetailDim.fade, value: dimmed)
                            .allowsHitTesting(!assistantOpen)
                            .accessibilityHidden(assistantOpen)
                    }
                    // Stranice se ne pomeraju zbog tastature: kuca se samo u razgovoru i u listovima.
                    .ignoresSafeArea(.all, edges: .bottom)

                    // Vrh ekrana iza sata i baterije: isto zatamnjenje kao na stranici ispod.
                    Color.clear
                        .frame(height: 0)
                        .background(DetailDim.color.opacity(dimmed ? 1 : 0), ignoresSafeAreaEdges: .top)
                        .animation(DetailDim.fade, value: dimmed)
                        .allowsHitTesting(false)

                    // Sadržaj pogurane stranice ne sme da uđe pod sat i bateriju.
                    Group {
                        LinearGradient(
                            stops: [
                                .init(color: ground, location: 0),
                                .init(color: ground, location: 0.7),
                                .init(color: ground.opacity(0), location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea(edges: .top)
                        .frame(height: 30)
                        .allowsHitTesting(false)
                    }
                    .opacity(lift)
                }
                // Otvaranje ima blag odskok. Zatvaranje nema: stranica sleće jednom, zajedno sa tastaturom koja odlazi.
                .animation(assistantOpen ? .spring(duration: 0.5, bounce: 0.14) : .spring(duration: 0.4, bounce: 0), value: assistantOpen)
                .onChange(of: geo.safeAreaInsets.bottom, initial: true) { _, inset in
                    // Tastatura povećava donju zonu; pamti se samo zona samog telefona.
                    withAnimation(.spring(duration: 0.4, bounce: 0)) { keyboardUp = assistantOpen && inset > 120 }
                    if inset < 60 {
                        homeInset = inset
                    }
                }
            }

            if !splashHidden {
                SplashView(named: !onboardingDone, leaving: splashDone && onboardingDone) {
                    Task { await leaveSplash() }
                }
                .zIndex(10)
            }
        }
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
        .environment(swipeLock)
        .task {
            // Današnji razgovor se učita odmah, da asistent pri otvaranju već stoji na njegovom kraju.
            assistant.prepare()
            AgentSync.shared.start(container: context.container, health: health)
            await refresh()
        }
        .onOpenURL { url in
            if let target = AppLink(url) { arrive(at: target) }
        }
        .onChange(of: LinkInbox.shared.target, initial: true) { _, target in
            guard let target else { return }
            LinkInbox.shared.target = nil
            arrive(at: target)
        }
        .onChange(of: splashHidden) { _, hidden in
            guard hidden, let target = link else { return }
            link = nil
            follow(target)
        }
        .onChange(of: page) { _, _ in
            detail = nil
            showProgress = false
            // Stranica nameštena ispod uvodnog ekrana nije dodir.
            if splashHidden { Haptics.select() }
        }
        .onChange(of: assistantOpen) { _, open in
            Haptics.press()
            // Tastatura kreće dole istog trena kad i stranica, i kad se asistent zatvori dodirom na stranicu ili potezom,
            // a ne svojim dugmetom. Inače ostane preko donje trake dok razgovor ne nestane.
            if !open {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
        }
        .onChange(of: closing) { _, touching in
            guard !touching else { return }
            Task {
                // Običan kraj poteza sam vrati stranicu; ovo hvata samo prekinut potez (poziv, obaveštenje).
                try? await Task.sleep(for: .milliseconds(60))
                if !closing, closePull > 0 {
                    withAnimation(.spring(duration: 0.4, bounce: 0.12)) { closePull = 0 }
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                // Prekinut potez ne sme da ostavi stranicu napola podignutu.
                openPull = 0
            }
            if phase == .active {
                // Ako je u međuvremenu počeo novi dan, kreće novi razgovor.
                assistant.prepare()
                Task { await refresh() }
            }
        }
        .onChange(of: onboardingDone) { _, done in
            if done {
                Task { await refresh() }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { splashDone && !onboardingDone }, set: { _ in })) {
            OnboardingView(health: health, calendar: calendar) {
                onboardingDone = true
            }
        }
        .sheet(isPresented: $showAccount, onDismiss: {
            erasing = false
            // Posle brisanja svih podataka aplikacija kreće od početka.
            guard erased else { return }
            erased = false
            onboardingDone = false
        }) {
            AccountView(health: health, onErase: {
                assistant.forget()
                erased = true
            }, busy: $erasing)
        }
        .sheet(isPresented: $showWeight) {
            WeightQuickSheet(current: WeightSync.current(health: health.weightLatest, measuredAt: health.weightLatestDate))
        }
    }

    /// Stranica ide za prstom. Puštena dovoljno nisko ili u zamahu nadole pada na svoje mesto i zatvara asistenta;
    /// inače se vraća gore. Oba kraja idu istom oprugom, od mesta gde je prst pustio.
    private var closeDrag: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($closing) { _, state, _ in state = true }
            .onChanged { value in
                let travel = max(0, sheetHeight - liftedHeight)
                closePull = min(travel, max(0, value.translation.height))
            }
            .onEnded { value in
                let close = value.translation.height > 90 || value.predictedEndTranslation.height > 260
                withAnimation(.spring(duration: 0.45, bounce: 0.12)) {
                    closePull = 0
                    if close {
                        assistantOpen = false
                    }
                }
            }
    }

    /// Dodir na vidžet ili obaveštenje. Dok prvo pokretanje traje, samo otvara aplikaciju.
    private func arrive(at target: AppLink) {
        guard onboardingDone, !erasing else { return }
        if splashHidden {
            follow(target)
        } else {
            // Stranica se namesti ispod znaka, pa se aplikacija otvori pravo na njoj.
            link = target
            if let place = target.page { page = place }
        }
    }

    /// Dodir na vidžet: skloni ono što je bilo otvoreno, pa ide na traženo mesto.
    private func follow(_ target: AppLink) {
        // Otvoren list navika ostaje samo kad se ide baš na početnu.
        let habits = showHabits && target != .today
        let covered = showAccount || showWeight || habits || (assistantOpen && [.camera, .meal, .week, .write].contains(target))
        if habits { showHabits = false }
        if target != .assistant { assistantOpen = false }
        showAccount = false
        showWeight = false
        detail = nil
        showProgress = false
        if target != .camera, target != .meal { leftMeal += 1 }
        Task {
            // List mora prvo da se spusti, inače kamera ne može da se otvori.
            if covered { try? await Task.sleep(for: .milliseconds(600)) }
            switch target {
            case .assistant:
                guard !assistantOpen else { return }
                assistantStart = .idle
                assistantOpen = true
            case .week:
                assistantStart = .week
                assistantOpen = true
            case .write:
                assistantStart = .typing
                assistantOpen = true
            case .camera: runQuick(.mealCamera)
            case .meal: runQuick(.mealManual)
            case .training: runQuick(.trainingNext)
            case .today: withAnimation(.snappy(duration: 0.3)) { page = .today }
            }
        }
    }

    /// Brza radnja sa donje trake: prelazi na njenu stranicu i odmah otvara unos.
    private func runQuick(_ action: QuickAction) {
        detail = nil
        showProgress = false
        withAnimation(.snappy(duration: 0.3)) { page = action.page }
        if action == .weight {
            showWeight = true
        } else {
            quick = QuickRequest(action: action)
        }
    }
}

extension AppLink {
    /// Stranica na koju veza vodi; asistent se otvara preko one koja je već tu.
    var page: Page? {
        switch self {
        case .camera, .meal: return .meal
        case .training: return .training
        case .today: return .today
        case .assistant, .week, .write: return nil
        }
    }
}

/// Kako se asistent otvara: samo razgovor (potez nagore), glasom, kucanjem, kamerom ili slikom iz galerije.
enum AssistantStart {
    case idle, voice, typing, camera, gallery
    /// Otvara razgovor sa pregledom nedelje.
    case week
}

/// Naslov bez trake: dva staklena komada lebde iznad sadržaja.
/// Levo kapsula sa ikonicom i imenom stranice, desno avatar.
/// Sadržaj pri pomeranju prolazi ispod stakla, pa dubina dolazi od njega, ne od senke.
struct PageHeader: View {
    /// Visina prostora koji naslov zauzima; stranice toliko odmiču svoj sadržaj.
    static let height: CGFloat = 56 + PadWindow.top

    /// Širina tri znaka veza; iz nje početna zna odakle kartica „Veze“ izrasta.
    static let linksWidth: CGFloat = 3 * 24 + 2 * 10 + 2 * 12

    let page: Page
    var dimmed = false
    /// Veze koje se vide u zaglavlju. Prazno na stranicama koje ih ne pokazuju.
    var links: [LinkItem] = []
    var onLinks: () -> Void = {}
    var onAvatar: () -> Void

    var body: some View {
        HStack(spacing: Space.row) {
            // Ikona i ime se pretapaju na mestu, a kapsula mirno menja širinu; ništa se ne preklapa.
            HStack(spacing: Space.row) {
                Image(systemName: page.symbol)
                    .font(.symbol(16, .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 22)
                Text(page.title)
                    .font(.app(.heading))
                    .tracking(-0.3)
                    .contentTransition(.interpolate)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .floatingGlass(in: Capsule())
            .overlay { shade(Capsule()) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            if !links.isEmpty {
                // Uvek se vidi šta je povezano: tačka je povezano, značka traži pažnju, precrtano je bez veze.
                Button(action: onLinks) {
                    HStack(spacing: 10) {
                        ForEach(links) { item in
                            LinkMark(item: item)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .floatingGlass(in: Capsule(), interactive: true)
                .overlay { shade(Capsule()) }
                .accessibilityLabel(Links.spoken(links))
                .accessibilityHint(L("Prikaži veze"))
                .transition(.opacity)
            }

            Button(action: onAvatar) {
                Image(systemName: "person.fill")
                    .font(.symbol(16))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .floatingGlass(in: Circle(), tint: Theme.lilac, interactive: true)
            .overlay { shade(Circle()) }
            .accessibilityLabel(L("Nalog"))
        }
        .animation(.snappy(duration: 0.25), value: page)
        .padding(.horizontal, 14)
        .padding(.top, 4 + PadWindow.top)
        .frame(height: Self.height, alignment: .top)
    }

    /// Staklo se zatamni istim slojem kao stranica; množenje boja mu ostavlja tamnu ivicu.
    private func shade(_ shape: some Shape) -> some View {
        shape
            .fill(DetailDim.color)
            .opacity(dimmed ? 1 : 0)
            .animation(DetailDim.fade, value: dimmed)
            .allowsHitTesting(false)
    }
}

/// Sadržaj se pri vrhu stapa sa podlogom, da ne ulazi oštro pod sat i bateriju.
struct TopFade: View {
    var ground = Theme.ground

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: ground, location: 0),
                .init(color: ground.opacity(0.85), location: 0.3),
                .init(color: ground.opacity(0), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: PageHeader.height + 6)
        .allowsHitTesting(false)
    }
}

extension View {
    /// Ostavlja mesto za lebdeći naslov; sadržaj se i dalje pomera ispod njega.
    func underFloatingHeader() -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: PageHeader.height)
        }
    }

    /// Staklo iz iOS-a 26 gde postoji, a na starijim sistemima zamućena podloga.
    @ViewBuilder
    func floatingGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint { shape.fill(tint.opacity(0.55)) }
                    shape.stroke(Color.white.opacity(0.6), lineWidth: 1)
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
