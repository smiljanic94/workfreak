import SwiftUI

/// Brza radnja stranice: nudi se kad se ikonica stranice u donjoj traci zadrži.
enum QuickAction: String, Identifiable {
    case weight
    case mealCamera
    case mealGallery
    case mealManual
    case trainingSet
    /// Samo sa vidžeta: otvara prvu vežbu koja nije gotova i ništa ne upisuje.
    case trainingNext

    var id: String { rawValue }

    var page: Page {
        switch self {
        case .weight: return .today
        case .mealCamera, .mealGallery, .mealManual: return .meal
        case .trainingSet, .trainingNext: return .training
        }
    }

    var symbol: String {
        switch self {
        case .weight: return "scalemass"
        case .mealCamera: return "camera.fill"
        case .mealGallery: return "photo"
        case .mealManual: return "pencil"
        case .trainingSet: return "checkmark"
        case .trainingNext: return "dumbbell"
        }
    }

    var title: String {
        switch self {
        case .weight: return L("Težina")
        case .mealCamera: return L("Slikaj")
        case .mealGallery: return L("Galerija")
        case .mealManual: return L("Ručno")
        case .trainingSet: return L("Serija")
        case .trainingNext: return L("Trening")
        }
    }
}

extension Page {
    /// Od najčešće ka ređim. Raspored nema brz unos: kalendar se samo čita.
    var quickActions: [QuickAction] {
        switch self {
        case .today: return [.weight]
        case .schedule: return []
        // Procena sa slike radi samo uz asistenta.
        case .meal: return AssistantLink.isReady ? [.mealCamera, .mealGallery, .mealManual] : [.mealManual]
        case .training: return [.trainingSet]
        }
    }
}

/// Zahtev stranici da odmah otvori unos. Svaki zahtev je nov, pa ista radnja može i dvaput zaredom.
struct QuickRequest: Equatable {
    let id = UUID()
    let action: QuickAction
}

/// Traka na dnu: četiri stranice levo, narandžasto AI dugme uvek desno.
///
/// - Dodir na ikonicu otvara stranicu. Držanje iznad nje razvija brze radnje te stranice, samo kao ikonice:
///   prst klizne do radnje i pusti se, ili se pusti pa se radnja dodirne.
/// - Dodir na AI dugme razvija načine za asistenta, zdesna ulevo. Držanje ih razvija pod prstom, sa označenim glasom:
///   prst klizne do drugog načina i pusti se, kao kod brzih radnji. Pušten na mestu otvara glas.
/// - Potez nagore bilo gde na traci otvara razgovor: stranica iznad ide za prstom, pa se vidi šta je ispod nje.
struct BottomBar: View {
    static let space = "bottomBar"

    @Binding var page: Page
    /// Dok je asistent otvoren, stranice u traci nestaju. Narandžasto dugme ostaje na mestu
    /// dok ga isto takvo dugme razgovora ne preuzme, pa se pri otvaranju ne vidi nikakav skok.
    var assistantOpen = false
    /// Koliko je prst povukao traku nagore. Stranica iznad se za toliko podigne; nula je vraća.
    var onPull: (CGFloat) -> Void = { _ in }
    var onAssistant: (AssistantStart) -> Void
    var onQuick: (QuickAction) -> Void

    @State private var options = false
    @State private var handedOver = false
    /// Sa kojim načinom je asistent poslednji put otvoren; po tome dugme zna u šta da se pretopi.
    @State private var lastStart: AssistantStart = .idle
    /// Stranica čije su brze radnje razvijene.
    @State private var menu: Page?
    /// Stavka iznad koje je prst: brza radnja stranice ili način asistenta.
    @State private var hover: String?
    /// AI dugme se drži, pa prst bira način klizanjem.
    @State private var holding = false
    /// Prst je na AI dugmetu; dugme se za to vreme malo skupi.
    @State private var pressed = false
    @State private var frames: [String: CGRect] = [:]
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 4) {
            if options {
                Spacer(minLength: 0)
                option("photo", L("Pošalji sliku asistentu"), .gallery)
                option("camera.fill", L("Slikaj za asistenta"), .camera)
                option("keyboard", L("Kucaj asistentu"), .typing)
                option("mic.fill", L("Govori asistentu"), .voice)
            } else {
                ForEach(Page.allCases) { item in
                    navIcon(item)
                }
                Spacer(minLength: 0)
            }
            aiButton
        }
        .padding(.horizontal, Space.page)
        .padding(.top, 6)
        // Prazan deo trake: potez nagore otvara razgovor.
        .background {
            Color.clear
                .contentShape(Rectangle())
                .modifier(BarPress(onTap: { closeMenu() }, onPull: { onPull($0) }, onPullEnd: { endPull($0) }))
        }
        // Dodir bilo gde iznad trake zatvara brze radnje. Sidro bez veličine stoji na gornjoj ivici trake,
        // a ono što se na njega okači donjom ivicom raste nagore, preko stranice.
        .overlay(alignment: .top) {
            Color.clear
                .frame(width: 0, height: 0)
                .overlay(alignment: .bottom) {
                    if menu != nil {
                        Color.black.opacity(0.001)
                            .frame(width: 3000, height: 3000)
                            .onTapGesture { closeMenu() }
                            .accessibilityLabel(L("Zatvori brze radnje"))
                            .accessibilityAddTraits(.isButton)
                    }
                }
        }
        .overlay(alignment: .topLeading) {
            Color.clear
                .frame(width: 0, height: 0)
                .overlay(alignment: .bottomLeading) {
                    if let item = menu {
                        // Meni stoji iznad trake, poravnat sa ikonicom iz koje je izrastao.
                        quickMenu(item)
                            .fixedSize()
                            .offset(x: 16 + CGFloat(Page.allCases.firstIndex(of: item) ?? 0) * 48, y: -12)
                    }
                }
        }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(QuickFramesKey.self) { frames = $0 }
        .animation(.snappy(duration: 0.25), value: options)
        .animation(.snappy(duration: 0.3), value: page)
        .animation(.spring(duration: 0.3, bounce: 0.25), value: menu)
        .animation(.snappy(duration: 0.15), value: hover)
        .animation(.snappy(duration: 0.15), value: pressed)
        .onChange(of: page) { _, _ in closeMenu() }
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

    // MARK: Stranice

    private func navIcon(_ item: Page) -> some View {
        Image(systemName: item.symbol)
            .font(.symbol(18))
            .frame(width: 44, height: 44)
            .foregroundStyle(page == item ? Theme.ink : (menu == item ? Theme.ground : Theme.navIdle))
            .background {
                // Jedan krug klizi sa stranice na stranicu.
                if page == item {
                    Circle()
                        .fill(Theme.ground)
                        .matchedGeometryEffect(id: "selected", in: selection)
                } else if menu == item {
                    Circle().fill(Theme.darkTile)
                }
            }
            // Ikonica se podigne dok su njene radnje razvijene.
            .scaleEffect(menu == item ? 1.14 : 1)
            .contentShape(Circle())
            .modifier(
                BarPress(
                    onTap: {
                        closeMenu()
                        go(item)
                    },
                    onHold: { openMenu(item) },
                    onMove: { location in track(location, on: item) },
                    onRelease: { release(on: item) },
                    onPull: { onPull($0) }, onPullEnd: { endPull($0) }
                )
            )
            .opacity(assistantOpen ? 0 : 1)
            .accessibilityElement()
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(page == item ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { go(item) }
            .accessibilityActions {
                ForEach(item.quickActions) { action in
                    Button(action.title) { onQuick(action) }
                }
            }
    }

    private func go(_ item: Page) {
        withAnimation(.snappy(duration: 0.3)) { page = item }
    }

    // MARK: Brze radnje

    private struct Entry: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let action: QuickAction?
    }

    /// Odozgo nadole: prvo sama stranica, pa radnje; najčešća je na dnu, najbliža prstu.
    private func entries(_ item: Page) -> [Entry] {
        [Entry(id: "page", symbol: item.symbol, title: item.title, action: nil)]
            + item.quickActions.reversed().map { Entry(id: $0.id, symbol: $0.symbol, title: $0.title, action: $0) }
    }

    private func quickMenu(_ item: Page) -> some View {
        VStack(spacing: 8) {
            ForEach(entries(item)) { entry in
                let active = hover == entry.id
                Button {
                    run(entry, on: item)
                } label: {
                    // Samo ikonica; ime stavke čita VoiceOver.
                    Image(systemName: entry.symbol)
                        .font(.symbol(18))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(active ? Theme.accent : Theme.card))
                        .scaleEffect(active ? 1.16 : 1)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.title)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: QuickFramesKey.self, value: [entry.id: proxy.frame(in: .named(Self.space))])
                    }
                }
            }
        }
        .shadow(color: Color.black.opacity(0.28), radius: 16, y: 8)
        .transition(.scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
        .accessibilityAddTraits(.isModal)
    }

    private func openMenu(_ item: Page) {
        options = false
        hover = nil
        menu = item
        Haptics.press()
    }

    private func closeMenu() {
        guard menu != nil else { return }
        menu = nil
        hover = nil
    }

    /// Prst klizi posle držanja: označava se stavka iznad koje je.
    private func track(_ point: CGPoint, on item: Page) {
        guard menu == item else { return }
        let found = entries(item).first { entry in
            guard let frame = frames[entry.id] else { return false }
            return frame.insetBy(dx: -40, dy: -4).contains(point)
        }?.id
        if found != hover {
            hover = found
            if found != nil { Haptics.select() }
        }
    }

    /// Prst je pušten: iznad stavke je izvršava, inače meni ostaje otvoren za dodir.
    private func release(on item: Page) {
        guard menu == item, let id = hover, let entry = entries(item).first(where: { $0.id == id }) else { return }
        run(entry, on: item)
    }

    private func run(_ entry: Entry, on item: Page) {
        closeMenu()
        if let action = entry.action {
            onQuick(action)
        } else {
            go(item)
        }
    }

    // MARK: AI dugme

    private var aiSymbol: String {
        if assistantOpen {
            // Pretapa se u ono što dugme razgovora pokazuje u trenutku kad ga preuzme.
            return lastStart == .voice ? "stop.fill" : "mic.fill"
        }
        return options ? "xmark" : "sparkles"
    }

    private var aiButton: some View {
        Image(systemName: aiSymbol)
            .font(.symbol(21))
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(Theme.ink)
            .frame(width: 52, height: 52)
            .background(Circle().fill(Theme.accent))
            // Dugme odgovara čim ga prst dodirne, pre nego što se išta otvori.
            .scaleEffect(pressed ? 0.9 : 1)
            .opacity(handedOver ? 0 : 1)
            .contentShape(Circle())
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: QuickFramesKey.self, value: [Self.buttonID: proxy.frame(in: .named(Self.space))])
                }
            }
            .modifier(
                BarPress(
                    onTap: {
                        closeMenu()
                        Haptics.tap()
                        options.toggle()
                    },
                    onHold: { holdModes() },
                    onMove: { trackMode($0) },
                    onRelease: { releaseMode() },
                    onTouch: { down in
                        pressed = down
                        // Prekinut potez (poziv, obaveštenje) ne sme da ostavi način označen.
                        if !down, holding {
                            holding = false
                            hover = nil
                        }
                    },
                    onPull: { onPull($0) }, onPullEnd: { endPull($0) }
                )
            )
            .accessibilityElement()
            .accessibilityLabel(options ? L("Zatvori načine") : L("Asistent"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { options.toggle() }
            .accessibilityAction(named: Text(L("Govori"))) { open(.voice) }
            .accessibilityAction(named: Text(L("Otvori razgovor"))) { open(.idle) }
    }

    /// Prst je pušten posle poteza nagore: dovoljno visoko ili u zamahu otvara razgovor, inače se stranica vraća.
    private func endPull(_ opens: Bool) {
        if opens {
            open(.idle)
        } else {
            onPull(0)
        }
    }

    // MARK: Načini pod prstom

    private static let modes: [AssistantStart] = [.voice, .typing, .camera, .gallery]
    private static let buttonID = "mode.button"

    private static func modeID(_ start: AssistantStart) -> String { "mode.\(start)" }

    /// Dugme se drži: načini se razviju, a glas je označen, jer je najbliži prstu i to je držanje do sada otvaralo.
    private func holdModes() {
        closeMenu()
        holding = true
        options = true
        hover = Self.modeID(.voice)
        Haptics.press()
    }

    /// Prst klizi posle držanja: označava se način najbliži prstu, bez praznog hoda između dva kruga.
    /// Daleko iznad ili ispod trake, ili levo od poslednjeg načina, ništa nije označeno, pa puštanje ništa ne otvara.
    private func trackMode(_ point: CGPoint) {
        guard holding, let button = frames[Self.buttonID] else { return }
        var found: String?
        if abs(point.y - button.midY) < 70 {
            if point.x >= button.minX - 4 {
                // Prst je još na samom dugmetu.
                found = Self.modeID(.voice)
            } else {
                let near = Self.modes
                    .compactMap { mode in frames[Self.modeID(mode)].map { (id: Self.modeID(mode), gap: abs($0.midX - point.x)) } }
                    .min { $0.gap < $1.gap }
                if let near, near.gap < 34 { found = near.id }
            }
        }
        if found != hover {
            hover = found
            if found != nil { Haptics.select() }
        }
    }

    /// Prst je pušten: iznad načina ga otvara, inače načini ostaju razvijeni za dodir.
    private func releaseMode() {
        guard holding else { return }
        holding = false
        guard let id = hover, let mode = Self.modes.first(where: { Self.modeID($0) == id }) else { return }
        open(mode)
    }

    private func open(_ start: AssistantStart) {
        closeMenu()
        holding = false
        hover = nil
        options = false
        lastStart = start
        onAssistant(start)
    }

    private func option(_ symbol: String, _ label: String, _ start: AssistantStart) -> some View {
        let id = Self.modeID(start)
        let active = hover == id
        return Button {
            open(start)
        } label: {
            Image(systemName: symbol)
                .font(.symbol(18))
                .foregroundStyle(Theme.ink)
                .frame(width: 48, height: 48)
                // Način iznad kog je prst je narandžast i veći, kao označena brza radnja.
                .background(Circle().fill(active ? Theme.accent : Theme.ground))
                .scaleEffect(active ? 1.16 : 1)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: QuickFramesKey.self, value: [id: proxy.frame(in: .named(Self.space))])
                    }
                }
                .padding(.trailing, 4)
        }
        .buttonStyle(.plain)
        .transition(.move(edge: .trailing).combined(with: .opacity))
        .accessibilityLabel(label)
    }
}

/// Gde su stavke brzih radnji, u prostoru trake; po tome se zna iznad koje je prst.
private struct QuickFramesKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Jedan potez za dugmad u traci, da se dodir, držanje i prevlačenje ne otimaju jedan drugom:
/// kratak dodir, držanje (posle 0,35 s), klizanje prsta posle držanja i potez nagore.
/// Potez nagore se javlja neprekidno, da stranica može da ide za prstom.
struct BarPress: ViewModifier {
    var onTap: () -> Void
    var onHold: (() -> Void)?
    /// Položaj prsta posle držanja, u prostoru trake.
    var onMove: ((CGPoint) -> Void)?
    /// Prst je pušten posle držanja.
    var onRelease: (() -> Void)?
    /// Prst je dodirnuo dugme (`true`) ili ga pustio.
    var onTouch: ((Bool) -> Void)?
    /// Koliko je prst otišao nagore otkad je potez prepoznat.
    var onPull: (CGFloat) -> Void
    /// Prst je pušten posle poteza nagore; `true` ako potez otvara razgovor.
    var onPullEnd: (Bool) -> Void

    /// Pomeraj do kog se dodir još računa kao dodir, a ne kao potez nagore.
    private static let slack: CGFloat = 10
    /// Koliko nagore prst mora da ode da bi puštanje otvorilo razgovor.
    private static let opens: CGFloat = 50

    @State private var began = false
    @State private var held = false
    @State private var moved = false
    @State private var pulling = false
    /// Potez nagore je prešao granicu posle koje puštanje otvara razgovor.
    @State private var armed = false
    @State private var timer: Task<Void, Never>?
    /// Prst je na dugmetu. Sam se vraća na `false` i kad telefon prekine potez, pa `onEnded` izostane.
    @GestureState private var touching = false

    func body(content: Content) -> some View {
        content.gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(BottomBar.space))
                .updating($touching) { _, state, _ in state = true }
                .onChanged { value in
                    if !began {
                        began = true
                        held = false
                        moved = false
                        pulling = false
                        armed = false
                        if onHold != nil {
                            timer = Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(350))
                                guard !Task.isCancelled, began, !moved, !pulling else { return }
                                held = true
                                onHold?()
                            }
                        }
                    }
                    if held {
                        onMove?(value.location)
                        return
                    }
                    let move = value.translation
                    if pulling {
                        let up = max(0, -move.height - Self.slack)
                        onPull(up)
                        // Prst oseti granicu: odavde puštanje otvara razgovor, a vraćanje ispod nje odustaje.
                        if (up > Self.opens) != armed {
                            armed = up > Self.opens
                            Haptics.select()
                        }
                        return
                    }
                    if move.height < -Self.slack, abs(move.height) > abs(move.width) * 1.2 {
                        // Potez nagore: od ovog mesta stranica ide za prstom, bez skoka na početku.
                        pulling = true
                        moved = true
                        timer?.cancel()
                        onPull(0)
                    } else if abs(move.width) > 12 || abs(move.height) > 12 {
                        // Prst se pomerio: više nije ni dodir ni držanje.
                        moved = true
                        timer?.cancel()
                    }
                }
                .onEnded { value in
                    timer?.cancel()
                    if held {
                        onRelease?()
                    } else if pulling {
                        // Otvara dovoljno dug potez ili kratak zamah nagore.
                        let up = -value.translation.height - Self.slack
                        let thrown = -value.predictedEndTranslation.height
                        onPullEnd(up > Self.opens || thrown > 140)
                    } else if !moved {
                        onTap()
                    }
                    began = false
                    held = false
                    pulling = false
                }
        )
        .onChange(of: touching) { _, now in
            onTouch?(now)
            guard !now else { return }
            Task { @MainActor in
                // Običan kraj poteza je do sada sve sredio; ovde ostaje samo prekinut potez.
                try? await Task.sleep(for: .milliseconds(60))
                guard !touching, began else { return }
                timer?.cancel()
                if pulling { onPullEnd(false) }
                began = false
                held = false
                pulling = false
            }
        }
    }
}
