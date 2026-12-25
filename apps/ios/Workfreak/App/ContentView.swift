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
        case .today: return "Danas"
        case .schedule: return "Raspored"
        case .meal: return "Obrok"
        case .training: return "Trening"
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
/// Narandžasto dugme gura stranicu nagore i otkriva razgovor sa asistentom koji leži ispod nje.
struct ContentView: View {
    @State private var health = HealthStore()
    @State private var calendar = CalendarStore()
    @AppStorage("onboarding.v2.done") private var onboardingDone = false
    @State private var page: Page = .today
    @State private var assistant = AssistantStore()
    @State private var assistantOpen = false
    @State private var detail: HomeDetail?
    @State private var assistantStart: AssistantStart = .voice
    @State private var swipeLock = SwipeLock()
    @State private var sheetHeight: CGFloat = 0
    @State private var showAccount = false
    /// Uvodni ekran sa znakom. Prvo pokretanje se podiže tek posle njega.
    @State private var splashDone = false
    @State private var splashHidden = false
    /// Donja zona samog telefona (crtica), bez tastature. Po njoj se ravnaju obe trake.
    @State private var homeInset: CGFloat?
    @Environment(\.scenePhase) private var scenePhase

    private var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            cornerRadii: RectangleCornerRadii(topLeading: 0, bottomLeading: 40, bottomTrailing: 40, topTrailing: 0),
            style: .continuous
        )
    }

    /// Koliko stranice viri pri vrhu dok je asistent otvoren. Stranica se ne smanjuje, već se cela pogura nagore.
    private static let liftedHeight: CGFloat = 170

    /// Traka se spušta u donju sigurnu zonu, da tamni deo ne bude viši nego što mora.
    /// Na telefonu sa crticom na dnu dugmad staju 22 tačke iznad ivice ekrana.
    private func barBottomPadding(safeBottom: CGFloat) -> CGFloat {
        safeBottom > 0 ? min(max(safeBottom - 12, 8), 30) : 8
    }

    /// Dok prvo pokretanje nije završeno, ništa se ne traži samo od sebe.
    private func refresh() async {
        guard onboardingDone else { return }
        await health.load()
        WeightSync.adopt(health: health.weightLatest, measuredAt: health.weightLatestDate)
        await calendar.load(askIfNeeded: false)
    }

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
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
                            navigate: { page = $0 }
                        ) {
                            assistantOpen = false
                        }
                        .padding(.top, Self.liftedHeight)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .transition(.opacity)
                    }

                    VStack(spacing: 0) {
                        ZStack(alignment: .top) {
                            Pager(page: $page) { item in
                                switch item {
                                case .today: TodayView(health: health, calendar: calendar, detail: $detail)
                                case .schedule: ScheduleView(calendar: calendar)
                                case .meal: MealView()
                                case .training: TrainingView()
                                }
                            }

                            TopFade()
                            PageHeader(page: page) { showAccount = true }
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
                                // Dodir na deo stranice koji viri vraća je dole.
                                Color.clear
                                    .contentShape(Rectangle())
                                    .onTapGesture { assistantOpen = false }
                                    .accessibilityLabel("Zatvori asistenta")
                                    .accessibilityAddTraits(.isButton)
                            }
                        }
                        .offset(y: assistantOpen ? -max(0, sheetHeight - Self.liftedHeight) : 0)

                        BottomBar(page: $page, assistantOpen: assistantOpen) { start in
                            detail = nil
                            assistantStart = start
                            assistantOpen = true
                        }
                            .padding(.bottom, barBottom)
                            .allowsHitTesting(!assistantOpen)
                            .accessibilityHidden(assistantOpen)
                    }
                    // Stranice se ne pomeraju zbog tastature: kuca se samo u razgovoru i u listovima.
                    .ignoresSafeArea(.all, edges: .bottom)

                    if assistantOpen {
                        // Sadržaj pogurane stranice ne sme da uđe pod sat i bateriju.
                        LinearGradient(
                            stops: [
                                .init(color: Theme.ground, location: 0),
                                .init(color: Theme.ground, location: 0.7),
                                .init(color: Theme.ground.opacity(0), location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea(edges: .top)
                        .frame(height: 30)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                    }
                }
                .animation(.spring(duration: 0.5, bounce: 0.14), value: assistantOpen)
                .onChange(of: geo.safeAreaInsets.bottom, initial: true) { _, inset in
                    // Tastatura povećava donju zonu; pamti se samo zona samog telefona.
                    if inset < 60 {
                        homeInset = inset
                    }
                }
            }

            if !splashHidden {
                SplashView()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
        .environment(swipeLock)
        .task { await refresh() }
        .task {
            try? await Task.sleep(for: .milliseconds(1400))
            if onboardingDone {
                splashDone = true
                withAnimation(.easeInOut(duration: 0.35)) { splashHidden = true }
            } else {
                // Prvo pokretanje se podigne preko znaka, pa se znak skloni ispod njega.
                splashDone = true
                try? await Task.sleep(for: .milliseconds(700))
                splashHidden = true
            }
        }
        .onChange(of: page) { _, _ in
            detail = nil
            Haptics.select()
        }
        .onChange(of: assistantOpen) { _, _ in Haptics.press() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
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
        .sheet(isPresented: $showAccount) {
            AccountView()
        }
    }
}

/// Kako se asistent otvara: glasom, kucanjem, kamerom ili slikom iz galerije.
enum AssistantStart {
    case voice, typing, camera, gallery
}

/// Traka na dnu: četiri stranice levo, narandžasto dugme uvek desno.
/// Dodir na narandžasto dugme otvara asistenta glasom; dugo držanje razvija ostale načine, zdesna ulevo.
struct BottomBar: View {
    @Binding var page: Page
    /// Dok je asistent otvoren, stranice u traci nestaju. Narandžasto dugme ostaje na mestu
    /// dok ga isto takvo dugme razgovora ne preuzme, pa se pri otvaranju ne vidi nikakav skok.
    var assistantOpen = false
    var onAssistant: (AssistantStart) -> Void

    @State private var options = false
    @State private var handedOver = false
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 4) {
            if options {
                Spacer(minLength: 0)
                option("keyboard", "Kucaj asistentu", .typing)
                option("camera.fill", "Slikaj za asistenta", .camera)
                option("photo", "Pošalji sliku asistentu", .gallery)
            } else {
                ForEach(Page.allCases) { item in
                    Button {
                        withAnimation(.snappy(duration: 0.3)) { page = item }
                    } label: {
                        Image(systemName: item.symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .foregroundStyle(page == item ? Theme.ink : Theme.navIdle)
                            .background {
                                // Jedan krug klizi sa stranice na stranicu.
                                if page == item {
                                    Circle()
                                        .fill(Theme.ground)
                                        .matchedGeometryEffect(id: "selected", in: selection)
                                }
                            }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .opacity(assistantOpen ? 0 : 1)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(page == item ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }

            Image(systemName: options ? "xmark" : "mic.fill")
                .font(.system(size: 21, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(Theme.ink)
                .frame(width: 52, height: 52)
                .background(Circle().fill(Theme.accent))
                .opacity(handedOver ? 0 : 1)
                .contentShape(Circle())
                .onTapGesture {
                    if options {
                        options = false
                    } else {
                        onAssistant(.voice)
                    }
                }
                .onLongPressGesture(minimumDuration: 0.35) {
                    options = true
                }
                .accessibilityElement()
                .accessibilityLabel(options ? "Zatvori opcije" : "Asistent")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    if options {
                        options = false
                    } else {
                        onAssistant(.voice)
                    }
                }
                .accessibilityAction(named: Text("Više načina")) {
                    options = true
                }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .animation(.snappy(duration: 0.25), value: options)
        .animation(.snappy(duration: 0.3), value: page)
        .sensoryFeedback(.impact, trigger: options)
        .task(id: assistantOpen) {
            var instant = Transaction()
            instant.disablesAnimations = true
            if assistantOpen {
                // Dugme razgovora se za to vreme pojavi ispod ovog, na istom mestu.
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                withTransaction(instant) { handedOver = true }
            } else {
                withTransaction(instant) { handedOver = false }
            }
        }
    }

    private func option(_ symbol: String, _ label: String, _ start: AssistantStart) -> some View {
        Button {
            options = false
            onAssistant(start)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.ground))
                .padding(.trailing, 4)
        }
        .buttonStyle(.plain)
        .transition(.move(edge: .trailing).combined(with: .opacity))
        .accessibilityLabel(label)
    }
}

/// Naslov bez trake: dva staklena komada lebde iznad sadržaja.
/// Levo kapsula sa ikonicom i imenom stranice, desno avatar.
/// Sadržaj pri pomeranju prolazi ispod stakla, pa dubina dolazi od njega, ne od senke.
struct PageHeader: View {
    /// Visina prostora koji naslov zauzima; stranice toliko odmiču svoj sadržaj.
    static let height: CGFloat = 56

    let page: Page
    var onAvatar: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Ikona i ime se pretapaju na mestu, a kapsula mirno menja širinu; ništa se ne preklapa.
            HStack(spacing: 8) {
                Image(systemName: page.symbol)
                    .font(.system(size: 16, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 22)
                Text(page.title)
                    .font(.system(size: 19, weight: .heavy))
                    .tracking(-0.3)
                    .contentTransition(.interpolate)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .floatingGlass(in: Capsule())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            Button(action: onAvatar) {
                Image(systemName: "person.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .floatingGlass(in: Circle(), tint: Theme.lilac, interactive: true)
            .accessibilityLabel("Nalog")
        }
        .animation(.snappy(duration: 0.25), value: page)
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .frame(height: Self.height, alignment: .top)
    }
}

/// Sadržaj se pri vrhu stapa sa podlogom, da ne ulazi oštro pod sat i bateriju.
struct TopFade: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.ground, location: 0),
                .init(color: Theme.ground.opacity(0.85), location: 0.3),
                .init(color: Theme.ground.opacity(0), location: 1),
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
